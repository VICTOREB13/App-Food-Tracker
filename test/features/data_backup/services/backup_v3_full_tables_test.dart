import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/adapters/sqflite_database_adapter.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/features/biometrics_weight/models/weight_log.dart';
import 'package:food_tracker/features/data_backup/data_backup.controller.dart';
import 'package:food_tracker/features/data_backup/services/backup_snapshot_helper.dart';
import 'package:food_tracker/features/fasting_tracker/models/fasting_log.dart';
import 'package:food_tracker/features/food_entry/models/calibrated_dishware.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/models/meal_image.dart';
import 'package:food_tracker/features/food_entry/models/meal_template.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';
import 'package:food_tracker/features/settings_profile/models/user_profile.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<Database> openFullDb({bool foreignKeys = true, bool withPartialUnique = false}) {
    return databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 5,
        singleInstance: false,
        onConfigure: foreignKeys ? (d) async => d.execute('PRAGMA foreign_keys = ON;') : null,
        onCreate: (d, _) async {
          await DatabaseSchema.createAllTables(d);
          if (withPartialUnique) {
            await d.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_fasting_logs_single_active ON fasting_logs(is_active) WHERE is_active = 1;');
            await d.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_dishware_single_default ON calibrated_dishware(is_default) WHERE is_default = 1;');
          }
        },
      ),
    );
  }

  tearDown(() async {
    await DatabaseService.instance.closeForTesting();
  });

  group('Backup v3 Full 8-Table Export & Transactional Restore', () {
    test('round-trips all 8 SQLite tables with exact counts and inspectBackupFile metadata', () async {
      final tempDir = await Directory.systemTemp.createTemp('backup_v3_full_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      final sourceDb = await openFullDb();
      DatabaseService.instance.setDatabaseForTesting(sourceDb);
      final ctrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());

      await sourceDb.insert('meals', Meal(id: 'm1', name: 'Salmón con quinoa', mealType: 'Almuerzo', date: DateTime(2026, 12, 1, 13, 0), imagePath: '/img/m1_top.jpg', calories: 640, protein: 45, carbs: 52, fat: 26).toSqliteMap());
      await sourceDb.insert('meal_images', MealImage(id: 'mi1', mealId: 'm1', imagePath: '/img/m1_top.jpg', sortOrder: 0, angleLabel: 'top', createdAt: DateTime(2026, 12, 1, 13, 1)).toSqliteMap());
      await sourceDb.insert('meal_images', MealImage(id: 'mi2', mealId: 'm1', imagePath: '/img/m1_side.jpg', sortOrder: 1, angleLabel: 'side', createdAt: DateTime(2026, 12, 1, 13, 2)).toSqliteMap());
      await sourceDb.insert('pantry_items', PantryItem(id: 'p1', name: 'Quinoa orgánica', calories: 368, protein: 14, carbs: 64, fat: 6).toSqliteMap());
      await sourceDb.insert('weight_logs', WeightLog(id: 'w1', date: DateTime(2026, 12, 1, 7, 30), weight: 74.2, notes: 'Ayunas').toSqliteMap());
      await sourceDb.insert('user_profile', UserProfile(id: 'primary', name: 'Victor', age: 29, height: 178, weight: 74.2, bmr: 1730, tdee: 2550, targetCalories: 2150, targetProtein: 160, targetCarbs: 230, targetFat: 62, updatedAt: DateTime(2026, 12, 1, 8, 0)).toSqliteMap());
      await sourceDb.insert('fasting_logs', FastingLog(id: 'f1', startTime: DateTime(2026, 11, 30, 20, 0), targetHours: 16, endTime: DateTime(2026, 12, 1, 12, 0), isActive: false, notes: 'Completado').toMap());
      await sourceDb.insert('fasting_logs', FastingLog(id: 'f2', startTime: DateTime(2026, 12, 1, 20, 0), targetHours: 18, isActive: true, notes: 'En curso').toMap());
      await sourceDb.insert('calibrated_dishware', CalibratedDishware(id: 'd1', name: 'Plato Llano 26cm', diameterCm: 26, depthCm: 2, shape: 'circle', isDefault: true, createdAt: DateTime(2026, 11, 25, 10, 0)).toMap());
      await sourceDb.insert('meal_templates', MealTemplate(id: 't1', name: 'Post Entreno', mealType: 'Cena', calories: 520, protein: 42, carbs: 60, fat: 12, items: [FoodItem(name: 'Pollo', estimatedGrams: 150, calories: 250, protein: 35, carbs: 0, fat: 8)], createdAt: DateTime(2026, 11, 29, 19, 0)).toMap());

      final exportedFile = await ctrl.exportBackup(customDirectoryPath: tempDir.path);
      final rawJson = json.decode(await exportedFile.readAsString()) as Map<String, dynamic>;
      expect(rawJson['version'], equals('4.0.0'));
      expect(rawJson['schema_version'], equals(4));
      expect(rawJson['meals_count'], equals(1));
      expect(rawJson['meal_images_count'], equals(2));
      expect(rawJson['pantry_count'], equals(1));
      expect(rawJson['weight_logs_count'], equals(1));
      expect(rawJson['has_user_profile'], isTrue);
      expect(rawJson['fasting_logs_count'], equals(2));
      expect(rawJson['calibrated_dishware_count'], equals(1));
      expect(rawJson['meal_templates_count'], equals(1));
      expect(rawJson['food_correction_memory_count'], equals(0));
      expect(rawJson.containsKey('ai_cache'), isFalse);
      expect(rawJson.containsKey('barcode_cache'), isFalse);

      final meta = await ctrl.inspectBackupFile(exportedFile);
      expect(meta.mealsCount, equals(1));
      expect(meta.mealImagesCount, equals(2));
      expect(meta.pantryCount, equals(1));
      expect(meta.weightLogsCount, equals(1));
      expect(meta.hasUserProfile, isTrue);
      expect(meta.fastingLogsCount, equals(2));
      expect(meta.dishwareCount, equals(1));
      expect(meta.templatesCount, equals(1));
      expect(meta.correctionMemoryCount, equals(0));

      await DatabaseService.instance.closeForTesting();

      final targetDb = await openFullDb(withPartialUnique: true);
      DatabaseService.instance.setDatabaseForTesting(targetDb);
      final restoreCtrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());

      final res1 = await restoreCtrl.restoreBackup(file: exportedFile);
      final res2 = await restoreCtrl.restoreBackup(file: exportedFile);
      for (final res in [res1, res2]) {
        expect(res['imported_meals'], equals(1));
        expect(res['imported_meal_images'], equals(2));
        expect(res['imported_pantry'], equals(1));
        expect(res['imported_weight_logs'], equals(1));
        expect(res['imported_user_profile'], equals(1));
        expect(res['imported_fasting_logs'], equals(2));
        expect(res['imported_dishware'], equals(1));
        expect(res['imported_templates'], equals(1));
      }

      expect(await targetDb.query('meals'), hasLength(1));
      expect((await targetDb.query('meal_images', orderBy: 'sort_order ASC')).map((r) => r['angle_label']), equals(['top', 'side']));
      expect(await targetDb.query('pantry_items'), hasLength(1));
      expect(await targetDb.query('weight_logs'), hasLength(1));
      expect(await targetDb.query('user_profile'), hasLength(1));
      expect((await targetDb.query('fasting_logs', where: 'is_active = 1')).map((r) => r['id']), equals(['f2']));
      expect((await targetDb.query('calibrated_dishware', where: 'is_default = 1')).map((r) => r['id']), equals(['d1']));
      final tplRows = await targetDb.query('meal_templates');
      expect(tplRows, hasLength(1));
      expect(MealTemplate.fromMap(tplRows.first).items, hasLength(1));
    });

    test('exports partial legacy DB missing newer tables as empty arrays without crashing', () async {
      final partialDb = await databaseFactoryFfi.openDatabase(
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
              'id': 'legacy-m1', 'name': 'Arepa', 'meal_type': 'Desayuno',
              'date': '2026-08-01T08:00:00.000', 'calories': 300.0, 'protein': 10.0, 'carbs': 45.0, 'fat': 8.0,
            });
          },
        ),
      );
      DatabaseService.instance.setDatabaseForTesting(partialDb);
      final ctrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());

      final exported = json.decode(await ctrl.exportToJsonString()) as Map<String, dynamic>;
      expect(exported['schema_version'], equals(4));
      expect(exported['version'], equals('4.0.0'));
      expect(exported['meals_count'], equals(1));
      expect(exported['meal_images'], isEmpty);
      expect(exported['pantry_items'], isEmpty);
      expect(exported['weight_logs'], isEmpty);
      expect(exported['user_profile'], isNull);
      expect(exported['has_user_profile'], isFalse);
      expect(exported['fasting_logs'], isEmpty);
      expect(exported['calibrated_dishware'], isEmpty);
      expect(exported['meal_templates'], isEmpty);
      expect(exported['food_correction_memory'], isEmpty);
      expect(exported['food_correction_memory_count'], equals(0));
      expect(exported.containsKey('ai_cache'), isFalse);
      expect(exported.containsKey('barcode_cache'), isFalse);
    });

    test('restores cleanly into extended schema with extra columns (e.g. search_text)', () async {
      final extDb = await openFullDb();
      await extDb.execute('ALTER TABLE meals ADD COLUMN search_text TEXT;');
      DatabaseService.instance.setDatabaseForTesting(extDb);
      final ctrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());

      final res = await ctrl.restoreBackup(
        jsonContent: json.encode({
          'schema_version': 3,
          'meals': [
            {'id': 'm-ext', 'name': 'Pollo', 'meal_type': 'Almuerzo', 'date': '2026-12-02T12:00:00.000', 'calories': 400.0, 'protein': 40.0, 'carbs': 0.0, 'fat': 10.0, 'unknown_future_col': 'ignored'}
          ],
          'meal_images': [],
        }),
      );
      expect(res['imported_meals'], equals(1));
      expect(await extDb.query('meals', where: 'id = ?', whereArgs: ['m-ext']), hasLength(1));
    });

    test('preserves local meal_images on v2 restore, restores v3 images, and drops dangling FKs', () async {
      final db = await openFullDb(foreignKeys: true);
      await db.insert('meals', Meal(id: 'm1', name: 'Viejo', date: DateTime(2026, 12, 1)).toSqliteMap());
      await db.insert('meals', Meal(id: 'm2', name: 'Otro', date: DateTime(2026, 12, 1)).toSqliteMap());
      await db.insert('meal_images', MealImage(id: 'old-1', mealId: 'm1', imagePath: '/old/a.jpg', sortOrder: 0).toSqliteMap());
      DatabaseService.instance.setDatabaseForTesting(db);
      final ctrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());

      final v2Res = await ctrl.restoreBackup(
        jsonContent: json.encode({
          'schema_version': 2,
          'meals': [{'id': 'm1', 'name': 'Actualizado v2', 'meal_type': 'Almuerzo', 'date': '2026-12-01T12:00:00.000', 'calories': 500}],
        }),
      );
      expect(v2Res['imported_meal_images'], equals(0));
      expect(await db.query('meal_images', where: 'meal_id = ?', whereArgs: ['m1']), hasLength(1));

      final v3Res = await ctrl.restoreBackup(
        jsonContent: json.encode({
          'schema_version': 3,
          'meals': [{'id': 'm1', 'name': 'Actualizado v3', 'meal_type': 'Cena', 'date': '2026-12-01T20:00:00.000', 'calories': 520}],
          'meal_images': [
            {'id': 'new-1', 'meal_id': 'm1', 'image_path': '/new/1.jpg', 'sort_order': 0},
            {'id': 'existing-m2', 'meal_id': 'm2', 'image_path': '/m2/1.jpg', 'sort_order': 0},
            {'id': 'dangling', 'meal_id': 'ghost-meal', 'image_path': '/ghost.jpg', 'sort_order': 0},
          ],
        }),
      );
      expect(v3Res['imported_meal_images'], equals(2));
      expect((await db.query('meal_images', where: 'meal_id = ?', whereArgs: ['m1'])).map((r) => r['id']), equals(['new-1']));
      expect((await db.query('meal_images', where: 'meal_id = ?', whereArgs: ['m2'])).map((r) => r['id']), equals(['existing-m2']));
      expect(await db.query('meal_images', where: 'id = ?', whereArgs: ['dangling']), isEmpty);

      await DatabaseService.instance.closeForTesting();

      final fkOffDb = await openFullDb(foreignKeys: false);
      await fkOffDb.insert('meals', Meal(id: 'm1', name: 'Con Foto', date: DateTime(2026, 12, 1)).toSqliteMap());
      await fkOffDb.insert('meal_images', MealImage(id: 'stale', mealId: 'm1', imagePath: '/stale.jpg', sortOrder: 0).toSqliteMap());
      DatabaseService.instance.setDatabaseForTesting(fkOffDb);
      await DataBackupController(databasePort: SqfliteDatabaseAdapter()).restoreBackup(
        jsonContent: json.encode({
          'schema_version': 3,
          'meals': [{'id': 'm1', 'name': 'Sin Fotos', 'meal_type': 'Almuerzo', 'date': '2026-12-01T12:00:00.000', 'calories': 400}],
          'meal_images': [],
        }),
      );
      expect(await fkOffDb.query('meal_images', where: 'meal_id = ?', whereArgs: ['m1']), isEmpty);
    });

    test('enforces single-active fasting_log invariant under partial unique index', () async {
      final db = await openFullDb(withPartialUnique: true);
      await db.insert('fasting_logs', FastingLog(id: 'f-db', startTime: DateTime(2026, 11, 20, 20, 0), isActive: true).toMap());
      DatabaseService.instance.setDatabaseForTesting(db);
      final ctrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());

      final inactiveRes = await ctrl.restoreBackup(
        jsonContent: json.encode({
          'schema_version': 3,
          'fasting_logs': [{'id': 'f-done', 'start_time': '2026-11-10T20:00:00.000', 'target_hours': 16, 'is_active': 0}],
        }),
      );
      expect(inactiveRes['imported_fasting_logs'], equals(1));
      expect((await db.query('fasting_logs', where: 'is_active = 1')).map((r) => r['id']), equals(['f-db']));

      final multiActiveRes = await ctrl.restoreBackup(
        jsonContent: json.encode({
          'schema_version': 3,
          'fasting_logs': [
            {'id': 'f-older', 'start_time': '2026-12-01T20:00:00.000', 'target_hours': 16, 'is_active': 1},
            {'id': 'f-latest', 'start_time': '2026-12-05T20:00:00.000', 'target_hours': 18, 'is_active': 1},
          ],
        }),
      );
      expect(multiActiveRes['imported_fasting_logs'], equals(2));
      expect(await db.query('fasting_logs'), hasLength(4));
      expect((await db.query('fasting_logs', where: 'is_active = 1')).map((r) => r['id']), equals(['f-latest']));
    });

    test('enforces single-default calibrated_dishware invariant under partial unique index', () async {
      final db = await openFullDb(withPartialUnique: true);
      await db.insert('calibrated_dishware', CalibratedDishware(id: 'd-db', name: 'Original', diameterCm: 24, isDefault: true, createdAt: DateTime(2026, 11, 1)).toMap());
      DatabaseService.instance.setDatabaseForTesting(db);
      final ctrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());

      final nonDefaultRes = await ctrl.restoreBackup(
        jsonContent: json.encode({
          'schema_version': 3,
          'calibrated_dishware': [{'id': 'd-extra', 'name': 'Postre', 'diameter_cm': 18, 'is_default': 0, 'created_at': '2026-11-15T10:00:00.000'}],
        }),
      );
      expect(nonDefaultRes['imported_dishware'], equals(1));
      expect((await db.query('calibrated_dishware', where: 'is_default = 1')).map((r) => r['id']), equals(['d-db']));

      final multiDefaultRes = await ctrl.restoreBackup(
        jsonContent: json.encode({
          'schema_version': 3,
          'calibrated_dishware': [
            {'id': 'd-old', 'name': 'Viejo', 'diameter_cm': 22, 'is_default': 1, 'created_at': '2026-12-01T10:00:00.000'},
            {'id': 'd-new', 'name': 'Nuevo', 'diameter_cm': 28, 'is_default': 1, 'created_at': '2026-12-05T10:00:00.000'},
          ],
        }),
      );
      expect(multiDefaultRes['imported_dishware'], equals(2));
      expect(await db.query('calibrated_dishware'), hasLength(4));
      expect((await db.query('calibrated_dishware', where: 'is_default = 1')).map((r) => r['id']), equals(['d-new']));
    });

    test('restores v3 backup with Spanish aliases across all new tables', () async {
      final db = await openFullDb(withPartialUnique: true);
      DatabaseService.instance.setDatabaseForTesting(db);
      final ctrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());

      final res = await ctrl.restoreBackup(
        jsonContent: json.encode({
          'comidas': [{'id': 'm-es', 'nombre': 'Tacos', 'tipo': 'Cena', 'fecha': '2026-12-06T20:00:00.000', 'calorias': 550}],
          'imagenes_comidas': [{'id': 'mi-es', 'id_comida': 'm-es', 'ruta': '/es/tacos.jpg', 'orden': '0', 'angulo': 'top'}],
          'ayuno': [{'id': 'f-es', 'inicio': '2026-12-06T21:00:00.000', 'horas_objetivo': 16, 'activo': true}],
          'vajilla': [{'id': 'd-es', 'nombre': 'Plato ES', 'diametro_cm': 25, 'por_defecto': '1'}],
          'plantillas': [{
            'id': 't-es', 'nombre': 'Tacos Base', 'tipo_comida': 'Cena', 'calorias': 550,
            'ingredientes': [{'name': 'Tortilla', 'estimated_grams': 60, 'calories': 140, 'protein': 3, 'carbs': 28, 'fat': 2}],
          }],
        }),
      );

      expect(res['imported_meals'], equals(1));
      expect(res['imported_meal_images'], equals(1));
      expect(res['imported_fasting_logs'], equals(1));
      expect(res['imported_dishware'], equals(1));
      expect(res['imported_templates'], equals(1));
      expect(await db.query('meal_images'), hasLength(1));
      expect(await db.query('meal_templates'), hasLength(1));
    });

    test('preserves meal_items on restore under FK ON and sanitizes blank meal_image IDs', () async {
      final db = await openFullDb(foreignKeys: true);
      final meal = Meal(
        id: 'm-items',
        name: 'Bowl Proteico',
        date: DateTime(2026, 12, 7, 13, 0),
        calories: 500,
        protein: 40,
        carbs: 45,
        fat: 14,
        items: [
          FoodItem(id: 'fi-1', name: 'Pechuga', estimatedGrams: 150, calories: 250, protein: 35, carbs: 0, fat: 6),
        ],
      );
      await db.insert('meals', meal.toSqliteMap());
      await db.insert('meal_items', {...meal.items.first.toMap(), 'meal_id': meal.id}..removeWhere((k, _) => k == 'estimated_grams' || k == 'visual_justification'));
      DatabaseService.instance.setDatabaseForTesting(db);
      final ctrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());

      final exported = await ctrl.exportToJsonString();
      await ctrl.restoreBackup(jsonContent: exported);
      await ctrl.restoreBackup(jsonContent: exported);

      final itemRows = await db.query('meal_items', where: 'meal_id = ?', whereArgs: ['m-items']);
      expect(itemRows, hasLength(1));
      expect(itemRows.first['name'], equals('Pechuga'));
      expect(itemRows.first['calories'], equals(250.0));

      final directRes = await BackupSnapshotHelper.restoreSnapshot(db, {
        'meals': [],
        'meal_images': [
          {'id': '   ', 'meal_id': 'm-items', 'image_path': '/direct/top.jpg', 'sort_order': 0},
        ],
      });
      expect(directRes['imported_meal_images'], equals(1));
      final imgRows = await db.query('meal_images', where: 'meal_id = ?', whereArgs: ['m-items']);
      expect(imgRows, hasLength(1));
      expect((imgRows.first['id'] as String).trim(), isNotEmpty);
    });

    test('populates pantry_items.search_text on restore so accent-free search works', () async {
      final db = await openFullDb(foreignKeys: true);
      DatabaseService.instance.setDatabaseForTesting(db);
      final ctrl = DataBackupController(databasePort: SqfliteDatabaseAdapter());

      final res = await ctrl.restoreBackup(
        jsonContent: json.encode({
          'schema_version': 3,
          'pantry_items': [
            {
              'id': 'p-acc-1',
              'name': 'Proteína Whey',
              'brand': 'Optimum Nutrition',
              'calories': 120,
              'protein': 24,
              'carbs': 3,
              'fat': 1.5,
              'match_keywords': 'batido,atún',
            },
          ],
        }),
      );
      expect(res['imported_pantry'], equals(1));

      final rawRows = await db.query('pantry_items', where: 'id = ?', whereArgs: ['p-acc-1']);
      expect(rawRows.first['search_text'], equals('proteina whey optimum nutrition batido,atun'));

      final matches = await DatabaseService.instance.pantryDao.getPantryItems(query: 'proteina');
      expect(matches.map((p) => p.id), contains('p-acc-1'));

      final keywordMatches = await DatabaseService.instance.pantryDao.getPantryItems(query: 'atun');
      expect(keywordMatches.map((p) => p.id), contains('p-acc-1'));
    });
  });
}
