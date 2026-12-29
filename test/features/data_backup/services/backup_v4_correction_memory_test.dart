import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/adapters/sqflite_database_adapter.dart';
import 'package:food_tracker/core/database/daos/correction_memory_dao.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/features/data_backup/data_backup.controller.dart';
import 'package:food_tracker/features/data_backup/services/backup_normalizer.dart';
import 'package:food_tracker/features/data_backup/services/backup_snapshot_helper.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<Database> openV8Db() {
    return databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 8,
        singleInstance: false,
        onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON;'),
        onCreate: (d, _) => DatabaseSchema.createAllTables(d),
      ),
    );
  }

  Future<void> seedCaches(Database db) async {
    await db.insert('ai_cache', {
      'cache_key': 'secret-ai-key',
      'namespace': 'vision',
      'response_json': '{"kcal":500}',
      'model_id': 'gemini-test',
      'prompt_version': 'v1',
      'created_at': '2026-12-29T10:00:00.000Z',
      'expires_at': '2026-12-30T10:00:00.000Z',
    });
    await db.insert('barcode_cache', {
      'barcode': '7501055300001',
      'product_name': 'Cache Product',
      'calories': 100.0,
      'protein': 2.0,
      'carbs': 20.0,
      'fat': 1.0,
      'source': 'off',
      'cached_at': '2026-12-29T10:00:00.000Z',
      'expires_at': '2026-12-30T10:00:00.000Z',
    });
  }

  tearDown(() async {
    await DatabaseService.instance.closeForTesting();
  });

  group('Backup v4 Welford Correction Memory (Business Happy Path)', () {
    test('round-trips Welford state and verified density while replacing stale entries', () async {
      final tempDir = await Directory.systemTemp.createTemp('backup_v4_cm_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      final sourceDb = await openV8Db();
      DatabaseService.instance.setDatabaseForTesting(sourceDb);
      final sourceDao = CorrectionMemoryDao(() async => sourceDb);

      const pollo = FoodCorrectionRecord(
        normalizedKey: 'pechuga de pollo',
        displayName: 'Pechuga de Pollo',
        avgGrams: 162.75,
        m2: 1412.625,
        count: 4,
        kcalPer100g: 165.0,
        proteinPer100g: 31.0,
        carbsPer100g: 0.0,
        fatPer100g: 3.6,
        fiberPer100g: 0.0,
        sodiumPer100g: 74.0,
        sugarPer100g: 0.0,
        updatedAt: '2026-12-28T18:30:00.000Z',
      );
      const arroz = FoodCorrectionRecord(
        normalizedKey: 'arroz blanco',
        displayName: 'Arroz Blanco',
        avgGrams: 180.5,
        m2: 200.0,
        count: 2,
        updatedAt: '2026-12-27T12:00:00.000Z',
      );
      await sourceDao.upsert(pollo);
      await sourceDao.upsert(arroz);
      await seedCaches(sourceDb);

      final ctrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());
      final exportedFile = await ctrl.exportBackup(customDirectoryPath: tempDir.path);
      final rawJson = json.decode(await exportedFile.readAsString()) as Map<String, dynamic>;

      expect(rawJson['version'], equals('4.0.0'));
      expect(rawJson['schema_version'], equals(4));
      expect(rawJson['food_correction_memory_count'], equals(2));
      expect((rawJson['food_correction_memory'] as List), hasLength(2));
      expect(rawJson.containsKey('ai_cache'), isFalse);
      expect(rawJson.containsKey('barcode_cache'), isFalse);

      final meta = await ctrl.inspectBackupFile(exportedFile);
      expect(meta.correctionMemoryCount, equals(2));
      expect(meta.toMap()['food_correction_memory_count'], equals(2));

      await DatabaseService.instance.closeForTesting();

      final targetDb = await openV8Db();
      DatabaseService.instance.setDatabaseForTesting(targetDb);
      final targetDao = CorrectionMemoryDao(() async => targetDb);
      await targetDao.upsert(const FoodCorrectionRecord(
        normalizedKey: 'stale entry',
        displayName: 'Stale Entry',
        avgGrams: 99.0,
        m2: 5.0,
        count: 2,
        updatedAt: '2026-12-01T00:00:00.000Z',
      ));

      final restoreCtrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());
      final res = await restoreCtrl.restoreBackup(file: exportedFile);
      expect(res['imported_correction_memory'], equals(2));

      final all = await targetDao.getAll();
      expect(all.map((r) => r.normalizedKey), equals(['pechuga de pollo', 'arroz blanco']));

      final restoredPollo = await targetDao.getByKey('pechuga de pollo');
      expect(restoredPollo?.toSqliteMap(), equals(pollo.toSqliteMap()));
      expect(restoredPollo?.hasVerifiedDensity, isTrue);

      final restoredArroz = await targetDao.getByKey('arroz blanco');
      expect(restoredArroz?.toSqliteMap(), equals(arroz.toSqliteMap()));
      expect(restoredArroz?.kcalPer100g, isNull);
      expect(restoredArroz?.hasVerifiedDensity, isFalse);

      final res2 = await restoreCtrl.restoreBackup(file: exportedFile);
      expect(res2['imported_correction_memory'], equals(2));
      expect(await targetDao.getAll(), hasLength(2));
    });

    test('replaces existing rows with empty list on v4 snapshot with empty correction memory', () async {
      final db = await openV8Db();
      DatabaseService.instance.setDatabaseForTesting(db);
      final dao = CorrectionMemoryDao(() async => db);
      await dao.upsert(const FoodCorrectionRecord(
        normalizedKey: 'avena',
        displayName: 'Avena',
        avgGrams: 60.0,
        m2: 12.5,
        count: 2,
        updatedAt: '2026-12-20T08:00:00.000Z',
      ));

      final res = await DataBackupController(databasePort: SqfliteDatabaseAdapter()).restoreBackup(
        jsonContent: json.encode({'schema_version': 4, 'meals': [], 'food_correction_memory': []}),
      );
      expect(res['imported_correction_memory'], equals(0));
      expect(await dao.getAll(), isEmpty);
    });
  });

  group('Backup v4 Legacy Backwards Compatibility & Cache Exclusion (Invariants)', () {
    test('ignores rogue ai_cache and barcode_cache keys on both normalized and direct restore', () async {
      final db = await openV8Db();
      await seedCaches(db);
      DatabaseService.instance.setDatabaseForTesting(db);

      final roguePayload = {
        'schema_version': 4,
        'meals': [],
        'food_correction_memory': [],
        'ai_cache': [
          {
            'cache_key': 'injected-ai',
            'namespace': 'evil',
            'response_json': '{}',
            'model_id': 'x',
            'prompt_version': '1',
            'created_at': '2026-12-29T00:00:00.000Z',
            'expires_at': '2027-01-01T00:00:00.000Z',
          }
        ],
        'barcode_cache': [
          {
            'barcode': '9999999999999',
            'product_name': 'Injected',
            'source': 'evil',
            'cached_at': '2026-12-29T00:00:00.000Z',
            'expires_at': '2027-01-01T00:00:00.000Z',
          }
        ],
      };

      final normalized = BackupNormalizer.decodeAndNormalize(json.encode(roguePayload));
      expect(normalized.containsKey('ai_cache'), isFalse);
      expect(normalized.containsKey('barcode_cache'), isFalse);

      await DataBackupController(databasePort: SqfliteDatabaseAdapter())
          .restoreBackup(jsonContent: json.encode(roguePayload));
      await BackupSnapshotHelper.restoreSnapshot(db, roguePayload);

      final aiRows = await db.query('ai_cache');
      final barcodeRows = await db.query('barcode_cache');
      expect(aiRows.map((r) => r['cache_key']), equals(['secret-ai-key']));
      expect(barcodeRows.map((r) => r['barcode']), equals(['7501055300001']));
    });

    test('preserves existing food_correction_memory on v1, v2, v3, spoofed v3, and omitted v4 restores', () async {
      final db = await openV8Db();
      DatabaseService.instance.setDatabaseForTesting(db);
      final dao = CorrectionMemoryDao(() async => db);
      const preserved = FoodCorrectionRecord(
        normalizedKey: 'salmon',
        displayName: 'Salmón',
        avgGrams: 175.0,
        m2: 90.0,
        count: 3,
        kcalPer100g: 208.0,
        proteinPer100g: 20.0,
        carbsPer100g: 0.0,
        fatPer100g: 13.0,
        updatedAt: '2026-12-25T14:00:00.000Z',
      );
      await dao.upsert(preserved);
      final ctrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());

      final legacyPayloads = <String>[
        '[{"id":"m-v1","name":"V1 Meal","calories":100}]',
        json.encode({'version': '2.0.0', 'schema_version': 2, 'meals': []}),
        json.encode({'version': '3.0.0', 'schema_version': 3, 'meals': [], 'meal_images': []}),
        json.encode({
          'version': '3.0.0',
          'schema_version': 3,
          'meals': [],
          'food_correction_memory': [
            {'normalized_key': 'spoof', 'display_name': 'Spoof', 'avg_grams': 10, 'count': 1}
          ],
        }),
        json.encode({'version': '4.0.0', 'schema_version': 4, 'meals': []}),
      ];

      for (final payload in legacyPayloads) {
        final res = await ctrl.restoreBackup(jsonContent: payload);
        expect(res['imported_correction_memory'], equals(0));
        final rows = await dao.getAll();
        expect(rows, hasLength(1));
        expect(rows.first.toSqliteMap(), equals(preserved.toSqliteMap()));
      }
    });

    test('exports and restores safely on partial SQLite schema missing food_correction_memory', () async {
      final legacyDb = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 3,
          singleInstance: false,
          onCreate: (d, _) async {
            await d.execute('''CREATE TABLE meals (
              id TEXT PRIMARY KEY, name TEXT NOT NULL, meal_type TEXT NOT NULL,
              date TEXT NOT NULL, calories REAL NOT NULL, protein REAL NOT NULL,
              carbs REAL NOT NULL, fat REAL NOT NULL)''');
          },
        ),
      );
      DatabaseService.instance.setDatabaseForTesting(legacyDb);
      final ctrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());

      final exported = json.decode(await ctrl.exportToJsonString()) as Map<String, dynamic>;
      expect(exported['schema_version'], equals(4));
      expect(exported['food_correction_memory'], isEmpty);
      expect(exported['food_correction_memory_count'], equals(0));

      final res = await ctrl.restoreBackup(
        jsonContent: json.encode({
          'schema_version': 4,
          'food_correction_memory': [
            {'normalized_key': 'pan', 'display_name': 'Pan', 'avg_grams': 50.0, 'm2': 0.0, 'count': 1}
          ],
        }),
      );
      expect(res['imported_correction_memory'], equals(0));
    });
  });

  group('BackupNormalizer v4 Correction Memory Sanitizer (Boundaries)', () {
    test('sanitizes negative, NaN, out-of-range, malformed keys, control chars, and bad dates without leaking extra keys', () {
      final longName = 'A' * 120;
      final normalized = BackupNormalizer.decodeAndNormalize(json.encode({
        'food_correction_memory': [
          'not-a-map',
          {'normalized_key': '   ', 'display_name': 'Blank Key', 'avg_grams': 100},
          {'normalized_key': 123, 'display_name': 'Numeric Key', 'avg_grams': 100},
          {
            'normalized_key': '  Pollo\t\nAsado  ',
            'display_name': '\x00\x1F$longName',
            'avg_grams': -42.5,
            'm2': -10.0,
            'count': -3,
            'kcal_per_100g': -100.0,
            'protein_per_100g': 'NaN',
            'carbs_per_100g': 'Infinity',
            'fat_per_100g': 150.0,
            'fiber_per_100g': 12.5,
            'sodium_per_100g': 200000.0,
            'sugar_per_100g': -0.1,
            'updated_at': 'not-an-iso-date',
            'rogue_extra': 'must_not_leak',
            'avgGrams': 9999.0,
          },
          {
            'normalized_key': 'huevo',
            'display_name': '',
            'avg_grams': 'NaN',
            'm2': 'Infinity',
            'count': 'bad',
            'kcal_per_100g': 1200.0,
            'sodium_per_100g': 124.0,
            'updated_at': '2026-12-29T09:15:30.000Z',
          },
        ],
      }));

      expect(normalized['schema_version'], equals(4));
      expect(normalized['version'], equals('4.0.0'));
      final rows = (normalized['food_correction_memory'] as List).cast<Map<String, dynamic>>();
      expect(rows, hasLength(2));

      final pollo = rows[0];
      expect(pollo['normalized_key'], equals('pollo asado'));
      expect((pollo['display_name'] as String).length, equals(80));
      expect(pollo['display_name'], equals('A' * 80));
      expect(pollo['avg_grams'], equals(0.0));
      expect(pollo['m2'], equals(0.0));
      expect(pollo['count'], equals(0));
      expect(pollo['kcal_per_100g'], isNull);
      expect(pollo['protein_per_100g'], isNull);
      expect(pollo['carbs_per_100g'], isNull);
      expect(pollo['fat_per_100g'], isNull);
      expect(pollo['fiber_per_100g'], equals(12.5));
      expect(pollo['sodium_per_100g'], isNull);
      expect(pollo['sugar_per_100g'], isNull);
      expect(DateTime.tryParse(pollo['updated_at'] as String), isA<DateTime>());
      expect(pollo.containsKey('rogue_extra'), isFalse);
      expect(pollo.containsKey('avgGrams'), isFalse);
      expect(pollo.length, equals(13));

      final huevo = rows[1];
      expect(huevo['normalized_key'], equals('huevo'));
      expect(huevo['display_name'], equals('huevo'));
      expect(huevo['avg_grams'], equals(0.0));
      expect(huevo['m2'], equals(0.0));
      expect(huevo['count'], equals(0));
      expect(huevo['kcal_per_100g'], isNull);
      expect(huevo['sodium_per_100g'], equals(124.0));
      expect(huevo['updated_at'], equals('2026-12-29T09:15:30.000Z'));
    });

    test('clamps extreme finite numeric values and deduplicates keys on direct restoreSnapshot', () async {
      final db = await openV8Db();
      final res = await BackupSnapshotHelper.restoreSnapshot(db, {
        'schema_version': 4,
        'food_correction_memory': [
          {
            'normalized_key': 'banano',
            'display_name': 'Banano Viejo',
            'avg_grams': double.nan,
            'm2': double.infinity,
            'count': double.negativeInfinity,
            'updated_at': 'invalid',
          },
          {
            'normalized_key': 'Banano',
            'display_name': 'Banano Final',
            'avg_grams': 999999.0,
            'm2': 1e15,
            'count': 5000000,
            'kcal_per_100g': 89.0,
            'sodium_per_100g': 1.0,
            'updated_at': '2026-12-29T12:00:00.000Z',
          },
        ],
      });

      expect(res['imported_correction_memory'], equals(1));
      final rows = await db.query('food_correction_memory');
      expect(rows, hasLength(1));
      expect(rows.first['normalized_key'], equals('banano'));
      expect(rows.first['display_name'], equals('Banano Final'));
      expect(rows.first['avg_grams'], equals(100000.0));
      expect(rows.first['m2'], equals(1e12));
      expect(rows.first['count'], equals(1000000));
      expect(rows.first['kcal_per_100g'], equals(89.0));
      await db.close();
    });
  });
}
