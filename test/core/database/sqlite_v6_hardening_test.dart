import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_connection_factory.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/daos/dishware_dao.dart';
import 'package:food_tracker/core/database/daos/fasting_dao.dart';
import 'package:food_tracker/core/database/daos/meal_dao.dart';
import 'package:food_tracker/core/database/daos/pantry_dao.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/utils/text_normalizer.dart';
import 'package:food_tracker/features/fasting_tracker/models/fasting_log.dart';
import 'package:food_tracker/features/food_entry/models/calibrated_dishware.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

int? _firstInt(List<Map<String, Object?>> rows) =>
    rows.isEmpty || rows.first.values.isEmpty
        ? null
        : (rows.first.values.first as num?)?.toInt();

Future<Database> _openV6MemoryDb() async {
  return databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 6,
      singleInstance: false,
      onConfigure: DatabaseConnectionFactory.configurePragmas,
      onCreate: (db, _) => DatabaseSchema.createAllTables(db),
    ),
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('TextNormalizer', () {
    test('normalizes Spanish and Latin diacritics, casing, and whitespace', () {
      expect(TextNormalizer.normalize(null), isEmpty);
      expect(TextNormalizer.normalize('   '), isEmpty);
      expect(
        TextNormalizer.normalize('  ÁéÍòÜ  ñANDú  Açaí  Crème\tBrûlée  '),
        equals('aeiou nandu acai creme brulee'),
      );
      expect(TextNormalizer.normalize('Protei\u0301na'), equals('proteina'));
    });

    test('tokenizes alphanumeric terms with length >= 2', () {
      expect(TextNormalizer.tokenize(''), isEmpty);
      expect(
        TextNormalizer.tokenize('Atún y 100% proteína, a-b!'),
        equals({'atun', '100', 'proteina'}),
      );
    });

    test('buildPantrySearchText omits empty and null fields', () {
      expect(
        TextNormalizer.buildPantrySearchText(
          name: 'Proteína Whey',
          brand: '   ',
          matchKeywords: 'batido, músculo',
        ),
        equals('proteina whey batido, musculo'),
      );
    });
  });

  group('SQLite v6 Pragmas & Migration', () {
    test('configurePragmas sets busy_timeout = 5000 and foreign_keys = 1', () async {
      final db = await _openV6MemoryDb();
      final busyTimeout = await db.rawQuery('PRAGMA busy_timeout;');
      final foreignKeys = await db.rawQuery('PRAGMA foreign_keys;');
      expect(_firstInt(busyTimeout), equals(5000));
      expect(_firstInt(foreignKeys), equals(1));
      await db.close();
    });

    test('onUpgrade v5 -> v6 backfills search_text, deduplicates active/default rows, and enforces unique indices', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 5,
          singleInstance: false,
          onCreate: (d, _) async {
            await d.execute('''CREATE TABLE pantry_items (
              id TEXT PRIMARY KEY, name TEXT NOT NULL, brand TEXT, category TEXT,
              calories REAL NOT NULL, protein REAL NOT NULL, carbs REAL NOT NULL, fat REAL NOT NULL,
              serving_size REAL DEFAULT 100.0, serving_unit TEXT DEFAULT 'g',
              fiber REAL DEFAULT 0.0, sodium REAL DEFAULT 0.0, sugar REAL DEFAULT 0.0,
              match_keywords TEXT, is_verified_by_user INTEGER DEFAULT 0,
              is_favorite INTEGER NOT NULL DEFAULT 0)''');
            await DatabaseSchema.createFastingLogsTable(d);
            await DatabaseSchema.createDishwareTable(d);
            await d.insert('pantry_items', {
              'id': 'p-1',
              'name': 'Proteínaisolada',
              'brand': 'Óptima',
              'calories': 120.0,
              'protein': 24.0,
              'carbs': 2.0,
              'fat': 1.0,
              'match_keywords': 'atún, ñame',
            });
            await d.insert('fasting_logs', {
              'id': 'f-old',
              'start_time': '2026-10-01T08:00:00.000',
              'target_hours': 16.0,
              'is_active': 1,
            });
            await d.insert('fasting_logs', {
              'id': 'f-tie-a',
              'start_time': '2026-10-05T08:00:00.000',
              'target_hours': 16.0,
              'is_active': 1,
            });
            await d.insert('fasting_logs', {
              'id': 'f-tie-b',
              'start_time': '2026-10-05T08:00:00.000',
              'target_hours': 16.0,
              'is_active': 1,
            });
            await d.insert('calibrated_dishware', {
              'id': 'd-old',
              'name': 'Old',
              'diameter_cm': 24.0,
              'is_default': 1,
              'created_at': '2026-10-01T00:00:00.000',
            });
            await d.insert('calibrated_dishware', {
              'id': 'd-new',
              'name': 'New',
              'diameter_cm': 26.0,
              'is_default': 1,
              'created_at': '2026-10-06T00:00:00.000',
            });
          },
        ),
      );

      await DatabaseSchema.onUpgrade(db, 5, 6);
      await DatabaseSchema.onUpgrade(db, 5, 6);

      final pantryRow = (await db.query('pantry_items', where: 'id = ?', whereArgs: ['p-1'])).first;
      expect(pantryRow['search_text'], equals('proteinaisolada optima atun, name'));

      final activeFasts = await db.query('fasting_logs', where: 'is_active = 1');
      expect(activeFasts.map((r) => r['id']), equals(['f-tie-b']));

      final defaults = await db.query('calibrated_dishware', where: 'is_default = 1');
      expect(defaults.map((r) => r['id']), equals(['d-new']));

      await expectLater(
        () => db.insert('fasting_logs', {
          'id': 'f-dup',
          'start_time': '2026-10-07T08:00:00.000',
          'target_hours': 16.0,
          'is_active': 1,
        }),
        throwsA(isA<DatabaseException>()),
      );

      await expectLater(
        () => db.insert('calibrated_dishware', {
          'id': 'd-dup',
          'name': 'Dup',
          'diameter_cm': 20.0,
          'is_default': 1,
          'created_at': '2026-10-07T00:00:00.000',
        }),
        throwsA(isA<DatabaseException>()),
      );

      await db.close();
    });

    test('onUpgrade v5 -> v6 handles minimal pantry_items missing optional columns', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 5,
          singleInstance: false,
          onCreate: (d, _) async {
            await d.execute('CREATE TABLE pantry_items (id TEXT PRIMARY KEY, name TEXT NOT NULL);');
            await d.insert('pantry_items', {'id': 'min-1', 'name': 'Atún Rojo'});
          },
        ),
      );

      await DatabaseSchema.onUpgrade(db, 5, 6);
      final row = (await db.query('pantry_items', where: 'id = ?', whereArgs: ['min-1'])).first;
      expect(row['search_text'], equals('atun rojo'));
      await db.close();
    });
  });

  group('Partial Unique Index DAO Compliance', () {
    test('FastingDao and DishwareDao atomically keep single active/default row', () async {
      final db = await _openV6MemoryDb();
      final fastingDao = FastingDao(() async => db);
      final dishwareDao = DishwareDao(() async => db);

      final f1 = FastingLog(id: 'f1', startTime: DateTime(2026, 10, 1, 8), isActive: true);
      final f2 = FastingLog(id: 'f2', startTime: DateTime(2026, 10, 2, 8), isActive: true);
      await fastingDao.insertFastingLog(f1);
      await fastingDao.insertFastingLog(f2);
      expect((await fastingDao.getActiveFastingLog())?.id, equals('f2'));
      expect((await fastingDao.getFastingLogById('f1'))?.isActive, isFalse);

      await fastingDao.updateFastingLog(f1.copyWith(isActive: true));
      expect((await fastingDao.getActiveFastingLog())?.id, equals('f1'));
      expect((await fastingDao.getFastingLogById('f2'))?.isActive, isFalse);

      final missingFastUpdate = await fastingDao.updateFastingLog(
        FastingLog(id: 'missing-f', startTime: DateTime(2026, 10, 3, 8), isActive: true),
      );
      expect(missingFastUpdate, equals(0));
      expect((await fastingDao.getActiveFastingLog())?.id, equals('f1'));

      final d1 = CalibratedDishware(id: 'd1', name: 'Plato A', diameterCm: 24, isDefault: true);
      final d2 = CalibratedDishware(id: 'd2', name: 'Plato B', diameterCm: 28, isDefault: true);
      await dishwareDao.insertDishware(d1);
      await dishwareDao.insertDishware(d2);
      expect((await dishwareDao.getDefaultDishware())?.id, equals('d2'));
      expect((await dishwareDao.getDishwareById('d1'))?.isDefault, isFalse);

      await dishwareDao.updateDishware(d1.copyWith(isDefault: true));
      expect((await dishwareDao.getDefaultDishware())?.id, equals('d1'));
      expect((await dishwareDao.getDishwareById('d2'))?.isDefault, isFalse);

      final missingDishUpdate = await dishwareDao.updateDishware(
        CalibratedDishware(id: 'missing-d', name: 'Ghost', diameterCm: 22, isDefault: true),
      );
      expect(missingDishUpdate, equals(0));
      expect((await dishwareDao.getDefaultDishware())?.id, equals('d1'));

      await db.close();
    });
  });

  group('PantryDao Accent-Free Search & Pre-v6 Compatibility', () {
    test('matches accents, keywords, and escaped wildcards without matching combining-only query', () async {
      final db = await _openV6MemoryDb();
      final pantryDao = PantryDao(() async => db);

      await pantryDao.insertPantryItem(PantryItem(
        id: 'p1',
        name: 'Proteína Whey',
        brand: 'Nutrición',
        matchKeywords: 'atún seco',
        calories: 120,
      ));
      await pantryDao.insertPantryItem(PantryItem(
        id: 'p2',
        name: 'Proteina Simple',
        brand: 'Basica',
        calories: 110,
      ));
      await pantryDao.insertPantryItem(PantryItem(
        id: 'p3',
        name: 'Leche 100% Pura',
        calories: 60,
      ));
      await pantryDao.insertPantryItem(PantryItem(
        id: 'p4',
        name: 'Leche 1000',
        calories: 60,
      ));
      await pantryDao.insertPantryItem(PantryItem(
        id: 'p5',
        name: 'Avena_Plus',
        calories: 150,
      ));
      await pantryDao.insertPantryItem(PantryItem(
        id: 'p6',
        name: r'Salsa A\B',
        calories: 40,
      ));

      expect((await pantryDao.getPantryItems(query: 'proteina')).map((e) => e.id), containsAll(['p1', 'p2']));
      expect((await pantryDao.getPantryItems(query: 'Proteína')).map((e) => e.id), containsAll(['p1', 'p2']));
      expect((await pantryDao.getPantryItems(query: 'atun')).map((e) => e.id), equals(['p1']));
      expect((await pantryDao.getPantryItems(query: '100%')).map((e) => e.id), equals(['p3']));
      expect((await pantryDao.getPantryItems(query: 'Avena_Plus')).map((e) => e.id), equals(['p5']));
      expect((await pantryDao.getPantryItems(query: r'A\B')).map((e) => e.id), equals(['p6']));
      expect(await pantryDao.getPantryItems(query: '\u0301'), isEmpty);

      await db.close();
    });

    test('insert/update/search stay safe on pre-v6 table without search_text', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 5,
          singleInstance: false,
          onCreate: (d, _) async {
            await d.execute('''CREATE TABLE pantry_items (
              id TEXT PRIMARY KEY, name TEXT NOT NULL, brand TEXT, category TEXT,
              calories REAL NOT NULL, protein REAL NOT NULL, carbs REAL NOT NULL, fat REAL NOT NULL,
              serving_size REAL DEFAULT 100.0, serving_unit TEXT DEFAULT 'g',
              package_weight REAL, expiration_date TEXT, stock_quantity REAL,
              fiber REAL DEFAULT 0.0, sodium REAL DEFAULT 0.0, sugar REAL DEFAULT 0.0,
              barcode TEXT, nutrition_label_image_path TEXT, is_verified_by_user INTEGER DEFAULT 0,
              match_keywords TEXT, is_favorite INTEGER NOT NULL DEFAULT 0)''');
          },
        ),
      );
      final pantryDao = PantryDao(() async => db);
      final item = PantryItem(id: 'old-1', name: 'Atún', calories: 100);
      await pantryDao.insertPantryItem(item);
      await pantryDao.updatePantryItem(item.copyWith(brand: 'Marca'));
      final found = await pantryDao.getPantryItems(query: 'Atún');
      expect(found.map((e) => e.id), equals(['old-1']));
      await db.close();
    });
  });

  group('MealDao Orphan Pruning & SQL Daily Aggregates', () {
    test('getMealsOlderThanWithImages finds old meals with meal_images even when image_path is null', () async {
      final db = await _openV6MemoryDb();
      final mealDao = MealDao(() async => db);
      final oldDate = DateTime(2026, 8, 1, 12);
      final recentDate = DateTime(2026, 10, 15, 12);

      await mealDao.upsertMeal(Meal(id: 'orphan-old', name: 'Huérfana', date: oldDate, imagePath: null));
      await db.insert('meal_images', {
        'id': 'mi-orphan',
        'meal_id': 'orphan-old',
        'image_path': '/photos/orphan.jpg',
        'sort_order': 0,
        'created_at': oldDate.toIso8601String(),
      });
      await mealDao.upsertMeal(Meal(id: 'no-img-old', name: 'Sin foto', date: oldDate, imagePath: null));
      await mealDao.upsertMeal(Meal(id: 'recent-img', name: 'Reciente', date: recentDate, imagePath: '/p/r.jpg'));

      final toPrune = await mealDao.getMealsOlderThanWithImages(DateTime(2026, 9, 1));
      expect(toPrune.map((m) => m.id), equals(['orphan-old']));
      expect(toPrune.first.extraImagePaths, equals(['/photos/orphan.jpg']));
      await db.close();
    });

    test('getDailyMacroAggregates aggregates macros/micros without decoding broken ai_breakdown_json', () async {
      final db = await _openV6MemoryDb();
      final mealDao = MealDao(() async => db);

      await db.insert('meals', {
        'id': 'm1',
        'name': 'Desayuno',
        'meal_type': 'Desayuno',
        'date': '2026-10-01T08:00:00.000',
        'date_key': '',
        'calories': 400.0,
        'protein': 25.0,
        'carbs': 40.0,
        'fat': 12.0,
        'fiber': 5.0,
        'sodium': 300.0,
        'sugar': 8.0,
        'ai_breakdown_json': '{broken json',
      });
      await mealDao.upsertMeal(Meal(
        id: 'm2',
        name: 'Almuerzo',
        date: DateTime(2026, 10, 1, 13),
        calories: 600,
        protein: 40,
        carbs: 60,
        fat: 20,
        fiber: 7,
        sodium: 500,
        sugar: 4,
      ));
      await mealDao.upsertMeal(Meal(
        id: 'm3',
        name: 'Cena Día 3',
        date: DateTime(2026, 10, 3, 20),
        calories: 500,
        protein: 35,
        carbs: 30,
        fat: 18,
      ));
      await mealDao.upsertMeal(Meal(
        id: 'm4',
        name: 'Fuera de rango',
        date: DateTime(2026, 10, 4, 9),
        calories: 300,
      ));

      final aggregates = await mealDao.getDailyMacroAggregates(
        DateTime(2026, 10, 1),
        DateTime(2026, 10, 3),
      );
      expect(aggregates.length, equals(2));
      expect(aggregates[0].dateKey, equals('2026-10-01'));
      expect(aggregates[0].mealCount, equals(2));
      expect(aggregates[0].calories, equals(1000.0));
      expect(aggregates[0].protein, equals(65.0));
      expect(aggregates[0].fiber, equals(12.0));
      expect(aggregates[0].sodium, equals(800.0));
      expect(aggregates[0].sugar, equals(12.0));
      expect(aggregates[1].dateKey, equals('2026-10-03'));
      expect(aggregates[1].mealCount, equals(1));

      await db.close();
    });

    test('getDailyMacroAggregates stays safe on pre-v3/v5 meals table', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 2,
          singleInstance: false,
          onCreate: (d, _) async {
            await d.execute('''CREATE TABLE meals (
              id TEXT PRIMARY KEY, name TEXT NOT NULL, meal_type TEXT NOT NULL,
              date TEXT NOT NULL, calories REAL NOT NULL, protein REAL NOT NULL,
              carbs REAL NOT NULL, fat REAL NOT NULL)''');
            await d.insert('meals', {
              'id': 'legacy-agg', 'name': 'Vieja', 'meal_type': 'Almuerzo',
              'date': '2026-09-10T12:00:00.000', 'calories': 500.0,
              'protein': 30.0, 'carbs': 50.0, 'fat': 15.0,
            });
          },
        ),
      );
      final mealDao = MealDao(() async => db);
      final aggregates = await mealDao.getDailyMacroAggregates(
        DateTime(2026, 9, 10),
        DateTime(2026, 9, 10),
      );
      expect(aggregates.length, equals(1));
      expect(aggregates.first.dateKey, equals('2026-09-10'));
      expect(aggregates.first.fiber, equals(0.0));
      await db.close();
    });
  });

  group('WAL Maintenance, Quick Check & Health Stats', () {
    test('executeVacuum checkpoints WAL, runs optimize, and reports WAL size & quick_check_ok', () async {
      final tempDir = await Directory.systemTemp.createTemp('ft_v6_wal_test_');
      final dbPath = p.join(tempDir.path, 'test.db');
      final db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 6,
          singleInstance: false,
          onConfigure: DatabaseConnectionFactory.configurePragmas,
          onCreate: (d, _) => DatabaseSchema.createAllTables(d),
        ),
      );
      DatabaseService.instance.setDatabaseForTesting(db);

      try {
        await DatabaseService.instance.insertMeal(Meal(id: 'wal-1', name: 'Comida WAL', calories: 350));
        final beforeStats = await DatabaseService.instance.getDatabaseStats();
        expect(beforeStats.containsKey('quick_check_ok'), isFalse);
        expect(beforeStats['wal_size_bytes'], isA<int>());
        expect(beforeStats['file_size_bytes'], greaterThan(0));
        expect(beforeStats['wal_size_kb'], isA<String>());

        expect(await DatabaseService.instance.runQuickCheck(), isTrue);
        await DatabaseService.instance.executeVacuum();

        final afterStats = await DatabaseService.instance.getDatabaseStats();
        expect(afterStats['meals_count'], equals(1));
        expect(afterStats.containsKey('quick_check_ok'), isFalse);
        expect(
          afterStats['wal_size_bytes'] as int,
          lessThanOrEqualTo(beforeStats['wal_size_bytes'] as int),
        );
      } finally {
        await DatabaseService.instance.closeForTesting();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });
}
