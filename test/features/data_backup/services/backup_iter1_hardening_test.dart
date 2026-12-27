import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/features/data_backup/services/backup_snapshot_helper.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/settings_profile/models/user_profile.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('BackupSnapshotHelper Hardening', () {
    test('restoreSnapshot ignores empty user_profile map and preserves existing primary profile', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 7,
          singleInstance: false,
          onCreate: (d, _) => DatabaseSchema.createAllTables(d),
        ),
      );
      final existing = UserProfile(
        id: 'primary',
        name: 'Victor',
        age: 29,
        height: 178,
        weight: 75,
        bmr: 1740,
        tdee: 2500,
        targetCalories: 2100,
        targetProtein: 160,
        targetCarbs: 220,
        targetFat: 62,
      );
      await db.insert('user_profile', existing.toSqliteMap());

      final res = await BackupSnapshotHelper.restoreSnapshot(db, {
        'meals': <Map<String, dynamic>>[],
        'user_profile': <String, dynamic>{},
      });

      expect(res['imported_user_profile'], equals(0));
      final rows = await db.query('user_profile', where: 'id = ?', whereArgs: ['primary']);
      expect(rows, hasLength(1));
      expect(rows.first['name'], equals('Victor'));
      expect(rows.first['target_calories'], equals(2100.0));
      await db.close();
    });

    test('restoreSnapshot deletes stale meal_items even when foreign_keys pragma is off', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 7,
          singleInstance: false,
          onConfigure: (d) async => d.execute('PRAGMA foreign_keys = OFF;'),
          onCreate: (d, _) => DatabaseSchema.createAllTables(d),
        ),
      );

      final keepMeal = Meal(id: 'm-keep', name: 'Intacta', date: DateTime(2026, 10, 1));
      final clearedMeal = Meal(id: 'm-clear', name: 'Vieja', date: DateTime(2026, 10, 2));
      final replacedMeal = Meal(id: 'm-replace', name: 'Reemplazo', date: DateTime(2026, 10, 3));
      await db.insert('meals', keepMeal.toSqliteMap());
      await db.insert('meals', clearedMeal.toSqliteMap());
      await db.insert('meals', replacedMeal.toSqliteMap());
      await db.insert('meal_items', {'id': 'i-keep', 'meal_id': 'm-keep', 'name': 'Avena', 'calories': 150.0, 'protein': 5.0, 'carbs': 27.0, 'fat': 3.0});
      await db.insert('meal_items', {'id': 'i-stale-1', 'meal_id': 'm-clear', 'name': 'Viejo 1', 'calories': 200.0, 'protein': 10.0, 'carbs': 20.0, 'fat': 5.0});
      await db.insert('meal_items', {'id': 'i-stale-2', 'meal_id': 'm-replace', 'name': 'Viejo 2', 'calories': 300.0, 'protein': 15.0, 'carbs': 30.0, 'fat': 8.0});

      final newItem = FoodItem(id: 'i-new', name: 'Nuevo', calories: 180, protein: 20, carbs: 10, fat: 6);
      await BackupSnapshotHelper.restoreSnapshot(db, {
        'meals': [
          clearedMeal.copyWith(name: 'Sin items').toJson(),
          Meal(id: 'm-replace', name: 'Reemplazo', date: DateTime(2026, 10, 3), items: [newItem]).toJson(),
        ],
      });

      final kept = await db.query('meal_items', where: 'meal_id = ?', whereArgs: ['m-keep']);
      final cleared = await db.query('meal_items', where: 'meal_id = ?', whereArgs: ['m-clear']);
      final replaced = await db.query('meal_items', where: 'meal_id = ?', whereArgs: ['m-replace']);
      expect(kept.map((r) => r['id']), equals(['i-keep']));
      expect(cleared, isEmpty);
      expect(replaced.map((r) => r['id']), equals(['i-new']));
      await db.close();
    });
  });
}
