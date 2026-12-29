import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/ai_cache_dao.dart';
import 'package:food_tracker/core/database/daos/barcode_cache_dao.dart';
import 'package:food_tracker/core/database/daos/correction_memory_dao.dart';
import 'package:food_tracker/core/database/daos/database_connection_factory.dart';
import 'package:food_tracker/core/database/daos/database_maintenance_helper.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/daos/meal_dao.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

Future<Database> _openFreshV8() async {
  sqfliteFfiInit();
  return databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 8,
      singleInstance: false,
      onConfigure: DatabaseConnectionFactory.configurePragmas,
      onCreate: (db, _) => DatabaseSchema.createAllTables(db),
      onUpgrade: DatabaseSchema.onUpgrade,
    ),
  );
}

Future<Set<String>> _indexNames(Database db) async {
  final rows = await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'index';");
  return rows.map((r) => r['name']?.toString() ?? '').toSet();
}

Future<Set<String>> _tableNames(Database db) async {
  final rows = await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table';");
  return rows.map((r) => r['name']?.toString() ?? '').toSet();
}

void main() {
  group('SQLite v8 Schema, Migration & Performance', () {
    test('fresh onCreate creates v8 tables/columns and omits duplicate indices', () async {
      final db = await _openFreshV8();
      addTearDown(db.close);

      final tables = await _tableNames(db);
      expect(tables, containsAll(['barcode_cache', 'food_correction_memory', 'ai_cache']));

      final mealCols = await DatabaseSchema.getTableColumns(db, db, 'meals');
      final itemCols = await DatabaseSchema.getTableColumns(db, db, 'meal_items');
      expect(mealCols, contains('image_dhash'));
      expect(itemCols, contains('estimated_grams'));

      final indices = await _indexNames(db);
      expect(indices, contains('idx_meals_image_dhash'));
      expect(indices, isNot(contains('idx_meals_date_type')));
      expect(indices, isNot(contains('idx_fasting_logs_active')));
      expect(indices, isNot(contains('idx_calibrated_dishware_default')));
      expect(indices, contains('idx_fasting_logs_single_active'));
      expect(indices, contains('idx_dishware_single_default'));
    });

    test('idempotent v7 -> v8 upgrade adds tables/columns, drops duplicates, preserves data', () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 7,
          singleInstance: false,
          onCreate: (d, _) async {
            await d.execute('''CREATE TABLE meals (
              id TEXT PRIMARY KEY, name TEXT NOT NULL, meal_type TEXT NOT NULL,
              date TEXT NOT NULL, date_key TEXT, image_path TEXT,
              calories REAL NOT NULL, protein REAL NOT NULL, carbs REAL NOT NULL,
              fat REAL NOT NULL, fiber REAL NOT NULL DEFAULT 0.0,
              sodium REAL NOT NULL DEFAULT 0.0, sugar REAL NOT NULL DEFAULT 0.0,
              notes TEXT, ai_breakdown_json TEXT)''');
            await d.execute('''CREATE TABLE meal_items (
              id TEXT PRIMARY KEY, meal_id TEXT NOT NULL, name TEXT NOT NULL,
              calories REAL NOT NULL, protein REAL NOT NULL, carbs REAL NOT NULL,
              fat REAL NOT NULL, fiber REAL NOT NULL DEFAULT 0.0,
              sodium REAL NOT NULL DEFAULT 0.0, sugar REAL NOT NULL DEFAULT 0.0)''');
            await d.execute('CREATE INDEX idx_meals_date_type ON meals(date, meal_type);');
            await d.execute('''CREATE TABLE fasting_logs (
              id TEXT PRIMARY KEY, start_time TEXT NOT NULL, is_active INTEGER NOT NULL DEFAULT 1)''');
            await d.execute('CREATE INDEX idx_fasting_logs_active ON fasting_logs(is_active);');
            await d.execute('''CREATE TABLE calibrated_dishware (
              id TEXT PRIMARY KEY, name TEXT NOT NULL, is_default INTEGER NOT NULL DEFAULT 0)''');
            await d.execute('CREATE INDEX idx_calibrated_dishware_default ON calibrated_dishware(is_default);');
            await d.insert('meals', {
              'id': 'legacy-1',
              'name': 'Ensalada',
              'meal_type': 'Almuerzo',
              'date': '2026-12-01T13:00:00.000',
              'date_key': '2026-12-01',
              'calories': 250.0,
              'protein': 12.0,
              'carbs': 20.0,
              'fat': 10.0,
            });
          },
        ),
      );
      addTearDown(db.close);

      await DatabaseSchema.onUpgrade(db, 7, 8);
      await DatabaseSchema.onUpgrade(db, 7, 8); // idempotent second pass

      final indices = await _indexNames(db);
      expect(indices, isNot(contains('idx_meals_date_type')));
      expect(indices, isNot(contains('idx_fasting_logs_active')));
      expect(indices, isNot(contains('idx_calibrated_dishware_default')));
      expect(indices, containsAll([
        'idx_meals_image_dhash',
        'idx_meals_date',
        'idx_meals_date_key',
        'idx_meals_meal_type',
        'idx_meals_image_path',
        'idx_fasting_logs_start',
        'idx_fasting_logs_single_active',
        'idx_dishware_single_default',
      ]));

      final mealCols = await DatabaseSchema.getTableColumns(db, db, 'meals');
      final itemCols = await DatabaseSchema.getTableColumns(db, db, 'meal_items');
      expect(mealCols, contains('image_dhash'));
      expect(itemCols, contains('estimated_grams'));

      final meals = await db.query('meals');
      expect(meals.single['id'], equals('legacy-1'));
    });

    test('upsertMeal batches meal_items with estimated_grams and supports includeImages flag', () async {
      final db = await _openFreshV8();
      addTearDown(db.close);
      final dao = MealDao(() async => db);

      final meal = Meal(
        id: 'batch-1',
        name: 'Plato Mixto',
        date: DateTime(2026, 12, 10, 13, 0),
        imagePath: '/tmp/main.jpg',
        imageDhash: '0123456789abcdef',
        extraImagePaths: const ['/tmp/extra.jpg'],
        items: [
          FoodItem(id: 'i1', name: 'Pollo', estimatedGrams: 180, calories: 290, protein: 50, carbs: 0, fat: 8),
          FoodItem(id: 'i2', name: 'Arroz', estimatedGrams: 150, calories: 195, protein: 4, carbs: 42, fat: 0.5),
        ],
      );
      await dao.upsertMeal(meal);

      final itemRows = await db.query('meal_items', where: 'meal_id = ?', whereArgs: ['batch-1'], orderBy: 'id ASC');
      expect(itemRows.length, equals(2));
      expect(itemRows[0]['estimated_grams'], equals(180.0));
      expect(itemRows[1]['estimated_grams'], equals(150.0));

      final referenced = await dao.getReferencedImagePaths();
      expect(referenced, equals({'/tmp/main.jpg', '/tmp/extra.jpg'}));
      final imgRows = await db.query('meal_images', where: 'meal_id = ?', whereArgs: ['batch-1'], orderBy: 'sort_order ASC');
      expect(imgRows.map((r) => r['image_path']), equals(['/tmp/main.jpg', '/tmp/extra.jpg']));

      final noImages = await dao.getMealsForExport(DateTime(2026, 12, 1), DateTime(2026, 12, 31), includeImages: false);
      expect(noImages.single.imagePath, isNull);
      expect(noImages.single.imageDhash, isNull);

      final withImages = await dao.getMealsForExport(DateTime(2026, 12, 1), DateTime(2026, 12, 31), includeImages: true);
      expect(withImages.single.imagePath, equals('/tmp/main.jpg'));
      expect(withImages.single.extraImagePaths, equals(['/tmp/extra.jpg']));
      expect(withImages.single.imageDhash, equals('0123456789abcdef'));
    });

    test('BarcodeCacheDao, AiCacheDao, and CorrectionMemoryDao respect TTLs and pruning', () async {
      final db = await _openFreshV8();
      addTearDown(db.close);
      final base = DateTime.utc(2026, 12, 1, 12, 0);

      final barcodeDao = BarcodeCacheDao(() async => db);
      final item = PantryItem(name: 'Avena', brand: 'Quaker', calories: 370, fiber: 10, sodium: 5, sugar: 1, barcode: '12345');
      await barcodeDao.putItem('12345', item, source: 'openFoodFacts', now: base);
      await barcodeDao.putNotFound('99999', now: base);

      expect((await barcodeDao.get('12345', now: base.add(const Duration(days: 89))))?.item?.fiber, equals(10.0));
      expect(await barcodeDao.get('12345', now: base.add(const Duration(days: 90))), isNull);
      expect((await barcodeDao.get('99999', now: base.add(const Duration(days: 13))))?.isNotFound, isTrue);
      expect(await barcodeDao.get('99999', now: base.add(const Duration(days: 14))), isNull);
      expect(await barcodeDao.pruneExpired(now: base.add(const Duration(days: 15))), equals(1));

      final aiDao = AiCacheDao(() async => db);
      await aiDao.put(
        cacheKey: 'k1',
        namespace: 'meal_vision',
        responseJson: '{"ok":true}',
        modelId: 'gemini-2.5-flash',
        promptVersion: 'v1',
        ttl: const Duration(hours: 24),
        now: base,
      );
      expect((await aiDao.get('k1', now: base.add(const Duration(hours: 23))))?.responseJson, equals('{"ok":true}'));
      expect(await aiDao.get('k1', now: base.add(const Duration(hours: 24))), isNull);
      expect(await aiDao.pruneExpired(now: base.add(const Duration(hours: 25))), equals(1));

      final corrDao = CorrectionMemoryDao(() async => db);
      await corrDao.upsert(const FoodCorrectionRecord(
        normalizedKey: 'arroz',
        displayName: 'Arroz',
        avgGrams: 160,
        m2: 200,
        count: 3,
        kcalPer100g: 130,
        updatedAt: '2026-12-01T12:00:00Z',
      ));
      final rec = await corrDao.getByKey('arroz');
      expect(rec?.hasVerifiedDensity, isTrue);
      expect(rec?.stdDev, equals(10.0));
      await corrDao.clear();
      expect(await corrDao.getAll(), isEmpty);
    });

    test('pruneExpiredCachesOnce removes expired rows from both caches once per DB handle', () async {
      final db = await _openFreshV8();
      addTearDown(db.close);
      final aiDao = AiCacheDao(() async => db);
      final barcodeDao = BarcodeCacheDao(() async => db);
      final past = DateTime.now().toUtc().subtract(const Duration(days: 30));

      await aiDao.put(
        cacheKey: 'expired-ai',
        namespace: 'ns',
        responseJson: '{}',
        modelId: 'm',
        promptVersion: 'v1',
        ttl: const Duration(hours: 1),
        now: past,
      );
      await aiDao.put(
        cacheKey: 'fresh-ai',
        namespace: 'ns',
        responseJson: '{}',
        modelId: 'm',
        promptVersion: 'v1',
        ttl: const Duration(days: 1),
      );
      await barcodeDao.putNotFound('000-expired', ttl: const Duration(hours: 1), now: past);
      await barcodeDao.putNotFound('111-fresh', ttl: const Duration(days: 1));

      await DatabaseMaintenanceHelper.pruneExpiredCachesOnce(db, aiDao, barcodeDao);

      expect(await db.query('ai_cache'), hasLength(1));
      expect((await db.query('ai_cache')).single['cache_key'], equals('fresh-ai'));
      expect(await db.query('barcode_cache'), hasLength(1));
      expect((await db.query('barcode_cache')).single['barcode'], equals('111-fresh'));

      // Second call on the same handle is a no-op (once per DB init).
      await aiDao.put(
        cacheKey: 'expired-ai-2',
        namespace: 'ns',
        responseJson: '{}',
        modelId: 'm',
        promptVersion: 'v1',
        ttl: const Duration(hours: 1),
        now: past,
      );
      await DatabaseMaintenanceHelper.pruneExpiredCachesOnce(db, aiDao, barcodeDao);
      expect(await db.query('ai_cache'), hasLength(2));
    });
  });
}
