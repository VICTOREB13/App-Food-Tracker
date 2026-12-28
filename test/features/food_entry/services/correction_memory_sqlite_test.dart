import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/services/correction_memory_service.dart';

class _StubDbService extends Fake implements IDatabaseService {
  final Database db;
  _StubDbService(this.db);
  @override
  Future<Database> get database async => db;
}

Future<Database> _openMemoryV8() async {
  sqfliteFfiInit();
  return databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 8,
      singleInstance: false,
      onCreate: (db, _) => DatabaseSchema.createAllTables(db),
    ),
  );
}

void main() {
  group('CorrectionMemoryService SQLite & Welford Tests', () {
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
    });

    test('computes Welford mean and variance across repeated SQLite corrections', () async {
      final db = await _openMemoryV8();
      addTearDown(db.close);
      var tick = 0;
      final base = DateTime.utc(2026, 12, 1, 10, 0);
      final service = CorrectionMemoryService(
        databaseService: _StubDbService(db),
        clock: () => base.add(Duration(minutes: tick++)),
      );

      expect(await service.recordCorrection('Arroz Blanco', 100, 140), isTrue);
      expect(await service.recordCorrection('arroz blánco', 100, 160), isTrue);
      expect(await service.recordCorrection('Arroz, blanco', 100, 180), isTrue);

      final entry = await service.lookupByName('ARROZ BLANCO');
      expect(entry, isNotNull);
      expect(entry!.count, equals(3));
      expect(entry.avgGrams, equals(160.0));
      // Values: 140, 160, 180 -> sample variance = 400 -> stdDev = 20
      expect(entry.m2, closeTo(800.0, 0.001));
      expect(entry.stdDev, closeTo(20.0, 0.001));
    });

    test('lazily migrates legacy SharedPreferences entries into SQLite once', () async {
      SharedPreferences.setMockInitialValues({
        CorrectionMemoryService.storageKey: json.encode([
          {
            'name': 'Pollo asado',
            'normalizedKey': 'pollo asado',
            'avgGrams': 175.0,
            'count': 4,
            'updatedAtIso': '2026-12-01T08:00:00Z',
          },
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final db = await _openMemoryV8();
      addTearDown(db.close);

      final service = CorrectionMemoryService(
        prefs: prefs,
        databaseService: _StubDbService(db),
      );

      final entries = await service.getEntries();
      expect(entries.length, equals(1));
      expect(entries.single.normalizedKey, equals('pollo asado'));
      expect(entries.single.avgGrams, equals(175.0));
      expect(prefs.getString(CorrectionMemoryService.storageKey), isNull);

      final rows = await db.query('food_correction_memory');
      expect(rows.length, equals(1));
    });

    test('stores and auto-applies verified per-100g density without changing estimatedGrams', () async {
      final db = await _openMemoryV8();
      addTearDown(db.close);
      final service = CorrectionMemoryService(databaseService: _StubDbService(db));

      final saved = await service.recordVerifiedDensity(
        name: 'Avena Quaker',
        kcalPer100g: 380,
        proteinPer100g: 13,
        carbsPer100g: 66,
        fatPer100g: 7,
        fiberPer100g: 10,
        sodiumPer100g: 5,
        sugarPer100g: 1,
        defaultGrams: 50,
      );
      expect(saved, isTrue);

      final rawItem = FoodItem(name: 'Avena Quaker', estimatedGrams: 60, calories: 100, protein: 2, carbs: 15, fat: 1);
      final applied = await service.applyVerifiedDensity(rawItem);

      expect(applied.estimatedGrams, equals(60.0));
      expect(applied.calories, closeTo(228.0, 0.001));
      expect(applied.protein, closeTo(7.8, 0.001));
      expect(applied.carbs, closeTo(39.6, 0.001));
      expect(applied.fat, closeTo(4.2, 0.001));
      expect(applied.fiber, closeTo(6.0, 0.001));
    });

    test('caps SQLite rows at maxEntries and clear() deletes everything', () async {
      final db = await _openMemoryV8();
      addTearDown(db.close);
      var tick = 0;
      final base = DateTime.utc(2026, 12, 1, 10, 0);
      final service = CorrectionMemoryService(
        databaseService: _StubDbService(db),
        clock: () => base.add(Duration(minutes: tick++)),
      );

      for (var i = 1; i <= 24; i++) {
        await service.recordCorrection('Plato $i', 100, 150);
      }
      final entries = await service.getEntries();
      expect(entries.length, equals(CorrectionMemoryService.maxEntries));
      expect(entries.any((e) => e.normalizedKey == 'plato 1'), isFalse);
      expect(entries.any((e) => e.normalizedKey == 'plato 24'), isTrue);

      await service.clear();
      expect(await service.getEntries(), isEmpty);
    });
  });
}
