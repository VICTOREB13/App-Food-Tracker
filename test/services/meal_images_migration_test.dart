import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/adapters/sqflite_database_adapter.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/daos/meal_dao.dart';
import 'package:food_tracker/core/database/daos/pantry_dao.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/features/data_backup/data_backup.controller.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/models/meal_image.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('SQLite v5 Migration, Caching & Multi-Image Persistence', () {
    test('onUpgrade v4 -> v5 backfills date_key, creates tables/indices, and is idempotent', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 4,
          singleInstance: false,
          onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON;'),
          onCreate: (d, _) async {
            await d.execute('''CREATE TABLE meals (
              id TEXT PRIMARY KEY, name TEXT NOT NULL, meal_type TEXT NOT NULL,
              date TEXT NOT NULL, image_path TEXT,
              calories REAL NOT NULL, protein REAL NOT NULL, carbs REAL NOT NULL,
              fat REAL NOT NULL, fiber REAL NOT NULL DEFAULT 0.0,
              sodium REAL NOT NULL DEFAULT 0.0, sugar REAL NOT NULL DEFAULT 0.0,
              notes TEXT, ai_breakdown_json TEXT)''');
            await DatabaseSchema.createMealItemsTable(d);
            await DatabaseSchema.createPantryTable(d);
            await DatabaseSchema.createWeightLogsTable(d);
            await DatabaseSchema.createUserProfileTable(d);
            await DatabaseSchema.createDishwareTable(d);
            await DatabaseSchema.createMealTemplatesTable(d);
            await DatabaseSchema.createFastingLogsTable(d);
            await d.execute('''CREATE TABLE analysis_queue (
              id TEXT PRIMARY KEY, image_path TEXT NOT NULL, meal_type TEXT NOT NULL,
              date TEXT NOT NULL, status TEXT NOT NULL, progress REAL NOT NULL DEFAULT 0.0,
              stage TEXT NOT NULL DEFAULT 'En cola', error TEXT,
              result_meal_id TEXT, created_at TEXT NOT NULL)''');
            await d.insert('meals', {
              'id': 'legacy-1',
              'name': 'Desayuno v4',
              'meal_type': 'Desayuno',
              'date': '2026-10-01T08:15:00.000',
              'image_path': '/img/legacy.jpg',
              'calories': 400.0,
              'protein': 20.0,
              'carbs': 40.0,
              'fat': 15.0,
            });
          },
        ),
      );

      await DatabaseSchema.onUpgrade(db, 4, 5);
      await DatabaseSchema.onUpgrade(db, 4, 5);

      final mealRows = await db.query('meals', where: 'id = ?', whereArgs: ['legacy-1']);
      expect(mealRows.first['date_key'], equals('2026-10-01'));

      final queueCols = await DatabaseSchema.getTableColumns(db, db, 'analysis_queue');
      expect(queueCols, contains('extra_image_paths'));

      final indexRows = await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'index';");
      final indices = indexRows.map((r) => r['name'] as String).toSet();
      expect(
        indices,
        containsAll([
          'idx_meal_images_meal_order',
          'idx_meals_date_key',
          'idx_meals_image_path',
          'idx_pantry_barcode',
          'idx_pantry_brand',
          'idx_fasting_logs_active',
          'idx_analysis_queue_status_created',
        ]),
      );

      await db.close();
    });

    test('getTableColumns caches per Database instance and invalidates cleanly', () async {
      final dbA = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 5,
          singleInstance: false,
          onCreate: (d, _) => DatabaseSchema.createAllTables(d),
        ),
      );
      final dbB = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 5,
          singleInstance: false,
          onCreate: (d, _) => DatabaseSchema.createAllTables(d),
        ),
      );

      final a1 = await DatabaseSchema.getTableColumns(dbA, dbA, 'meals');
      final a2 = await DatabaseSchema.getTableColumns(dbA, dbA, 'meals');
      final b1 = await DatabaseSchema.getTableColumns(dbB, dbB, 'meals');

      expect(identical(a1, a2), isTrue);
      expect(identical(a1, b1), isFalse);

      DatabaseSchema.invalidateTableCache(dbA);
      final a3 = await DatabaseSchema.getTableColumns(dbA, dbA, 'meals');
      expect(identical(a1, a3), isFalse);
      expect(a3, equals(a1));

      await dbA.close();
      await dbB.close();
    });

    test('MealDao persists and batch-hydrates multi-angle images and cascades delete', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 5,
          singleInstance: false,
          onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON;'),
          onCreate: (d, _) => DatabaseSchema.createAllTables(d),
        ),
      );
      final mealDao = MealDao(() async => db);

      final multi = Meal(
        id: 'm-multi',
        name: 'Bowl 3 ángulos',
        mealType: 'Almuerzo',
        date: DateTime(2026, 10, 5, 12, 30),
        imagePath: '/photos/angle1.jpg',
        extraImagePaths: ['/photos/angle2.jpg', '/photos/angle3.jpg', '/photos/angle1.jpg'],
        calories: 620,
      );
      final single = Meal(
        id: 'm-single',
        name: 'Manzana',
        mealType: 'Snack',
        date: DateTime(2026, 10, 6, 15, 0),
        imagePath: '/photos/apple.jpg',
        calories: 95,
      );

      await mealDao.upsertMeal(multi);
      await mealDao.upsertMeal(single);

      final imgRows = await db.query(
        'meal_images',
        where: 'meal_id = ?',
        whereArgs: ['m-multi'],
        orderBy: 'sort_order ASC',
      );
      expect(imgRows.length, equals(3));
      expect(imgRows.map((r) => r['image_path']), equals([
        '/photos/angle1.jpg',
        '/photos/angle2.jpg',
        '/photos/angle3.jpg',
      ]));
      expect(imgRows.map((r) => r['sort_order']), equals([0, 1, 2]));

      final fetched = await mealDao.getMealById('m-multi');
      expect(fetched?.extraImagePaths, equals(['/photos/angle2.jpg', '/photos/angle3.jpg']));
      expect(fetched?.allImagePaths, equals([
        '/photos/angle1.jpg',
        '/photos/angle2.jpg',
        '/photos/angle3.jpg',
      ]));

      final byDay = await mealDao.getMealsForDay(DateTime(2026, 10, 5));
      expect(byDay.first.extraImagePaths, equals(['/photos/angle2.jpg', '/photos/angle3.jpg']));

      final all = await mealDao.getAllMeals();
      final hydratedMulti = all.firstWhere((m) => m.id == 'm-multi');
      final hydratedSingle = all.firstWhere((m) => m.id == 'm-single');
      expect(hydratedMulti.extraImagePaths.length, equals(2));
      expect(hydratedSingle.extraImagePaths, isEmpty);

      final ranged = await mealDao.getMealsByRange(DateTime(2026, 10, 5), DateTime(2026, 10, 6));
      expect(ranged.firstWhere((m) => m.id == 'm-multi').extraImagePaths.length, equals(2));

      final byImg = await mealDao.getMealByImagePath('/photos/angle1.jpg');
      expect(byImg?.extraImagePaths, equals(['/photos/angle2.jpg', '/photos/angle3.jpg']));

      expect(await mealDao.getDistinctMealDates(), equals(['2026-10-06', '2026-10-05']));

      await mealDao.clearMealImagePath('m-multi');
      final cleared = await mealDao.getMealById('m-multi');
      expect(cleared?.imagePath, isNull);
      expect(cleared?.extraImagePaths, isEmpty);

      await mealDao.upsertMeal(multi);
      await mealDao.deleteMeal('m-multi');
      final afterDelete = await db.query('meal_images', where: 'meal_id = ?', whereArgs: ['m-multi']);
      expect(afterDelete, isEmpty);

      await db.close();
    });

    test('PantryDao escapes SQL LIKE wildcards %, _, and backslash', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 5,
          singleInstance: false,
          onCreate: (d, _) => DatabaseSchema.createAllTables(d),
        ),
      );
      final pantryDao = PantryDao(() async => db);

      await pantryDao.insertPantryItem(PantryItem(id: 'p1', name: 'Leche 100% Pura', brand: 'Campo', calories: 60));
      await pantryDao.insertPantryItem(PantryItem(id: 'p2', name: 'Leche 1000', brand: 'Campo', calories: 60));
      await pantryDao.insertPantryItem(PantryItem(id: 'p3', name: 'Avena_Plus', brand: 'Fit', calories: 150));
      await pantryDao.insertPantryItem(PantryItem(id: 'p4', name: 'AvenaXPlus', brand: 'Fit', calories: 150));
      await pantryDao.insertPantryItem(PantryItem(id: 'p5', name: r'Salsa A\B', brand: 'Casa', calories: 40));
      await pantryDao.insertPantryItem(PantryItem(id: 'p6', name: 'Salsa AXB', brand: 'Casa', calories: 40));

      final pct = await pantryDao.getPantryItems(query: '100%');
      expect(pct.map((e) => e.id), equals(['p1']));

      final under = await pantryDao.getPantryItems(query: 'Avena_Plus');
      expect(under.map((e) => e.id), equals(['p3']));

      final slash = await pantryDao.getPantryItems(query: r'A\B');
      expect(slash.map((e) => e.id), equals(['p5']));

      await db.close();
    });

    test('MealImage serializes and deserializes cleanly', () {
      final created = DateTime(2026, 10, 5, 12, 0);
      final img = MealImage(
        id: 'mi-1',
        mealId: 'm-1',
        imagePath: '/photos/side.jpg',
        sortOrder: 1,
        angleLabel: 'side',
        createdAt: created,
      );
      final restored = MealImage.fromSqliteMap(img.toSqliteMap());
      expect(restored.id, equals('mi-1'));
      expect(restored.mealId, equals('m-1'));
      expect(restored.imagePath, equals('/photos/side.jpg'));
      expect(restored.sortOrder, equals(1));
      expect(restored.angleLabel, equals('side'));
      expect(restored.createdAt, equals(created));
    });

    test('getTableColumns does not cache empty result for missing table', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 5,
          singleInstance: false,
          onCreate: (d, _) => DatabaseSchema.createMealsTable(d),
        ),
      );
      expect(await DatabaseSchema.getTableColumns(db, db, 'meal_images'), isEmpty);
      await DatabaseSchema.createMealImagesTable(db);
      expect(await DatabaseSchema.getTableColumns(db, db, 'meal_images'), contains('image_path'));
      await db.close();
    });

    test('restoreBackup filters pre-v5 columns and preserves existing meal_images rows', () async {
      final v5Db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 5,
          singleInstance: false,
          onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON;'),
          onCreate: (d, _) => DatabaseSchema.createAllTables(d),
        ),
      );
      final mealDao = MealDao(() async => v5Db);
      await mealDao.upsertMeal(Meal(
        id: 'm-keep', name: 'Viejo', date: DateTime(2026, 10, 5),
        imagePath: '/p/a1.jpg', extraImagePaths: ['/p/a2.jpg'],
      ));
      DatabaseService.instance.setDatabaseForTesting(v5Db);
      final backupCtrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());
      await backupCtrl.restoreBackup(
        jsonContent: '{"meals":[{"id":"m-keep","name":"Restaurado","meal_type":"Cena","date":"2026-10-05T20:00:00.000","image_path":"/p/a1.jpg","calories":500,"protein":30,"carbs":50,"fat":15}]}',
      );
      final restored = await mealDao.getMealById('m-keep');
      expect(restored?.name, equals('Restaurado'));
      expect(restored?.extraImagePaths, equals(['/p/a2.jpg']));
      await DatabaseService.instance.closeForTesting();

      final preV5Db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 4,
          singleInstance: false,
          onCreate: (d, _) async {
            await d.execute('''CREATE TABLE meals (
              id TEXT PRIMARY KEY, name TEXT NOT NULL, meal_type TEXT NOT NULL,
              date TEXT NOT NULL, image_path TEXT, calories REAL NOT NULL,
              protein REAL NOT NULL, carbs REAL NOT NULL, fat REAL NOT NULL,
              fiber REAL NOT NULL DEFAULT 0.0, sodium REAL NOT NULL DEFAULT 0.0,
              sugar REAL NOT NULL DEFAULT 0.0, notes TEXT, ai_breakdown_json TEXT)''');
            await DatabaseSchema.createPantryTable(d);
            await DatabaseSchema.createWeightLogsTable(d);
            await DatabaseSchema.createUserProfileTable(d);
          },
        ),
      );
      DatabaseService.instance.setDatabaseForTesting(preV5Db);
      await backupCtrl.restoreBackup(
        jsonContent: '{"meals":[{"id":"m-old","name":"PreV5","meal_type":"Almuerzo","date":"2026-10-05T12:00:00.000","calories":400,"protein":20,"carbs":40,"fat":10}]}',
      );
      final rows = await preV5Db.query('meals', where: 'id = ?', whereArgs: ['m-old']);
      expect(rows.length, equals(1));
      await DatabaseService.instance.closeForTesting();
    });
  });
}
