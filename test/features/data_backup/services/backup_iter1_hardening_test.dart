import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/daos/user_profile_dao.dart';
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

    test('restoreSnapshot replaces existing user_profile when backup uses a different id', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 8,
          singleInstance: false,
          onCreate: (d, _) => DatabaseSchema.createAllTables(d),
        ),
      );
      addTearDown(db.close);
      final dao = UserProfileDao(() async => db);

      await dao.saveUserProfile(UserProfile(
        id: 'old-device-profile',
        name: 'Viejo',
        age: 28,
        height: 175,
        weight: 80,
        bmr: 1700,
        tdee: 2400,
        targetCalories: 2000,
        targetProtein: 150,
        targetCarbs: 200,
        targetFat: 65,
        updatedAt: DateTime(2026, 12, 1),
      ));

      final res = await BackupSnapshotHelper.restoreSnapshot(db, {
        'meals': <Map<String, dynamic>>[],
        'user_profile': {
          'id': 'restored-profile',
          'name': 'Restaurado',
          'age': '32',
          'height': '180',
          'weight': '76.5',
          'estimated_steps': '10500',
          'bmr': '1760',
          'tdee': '2600',
          'target_calories': '2200',
          'target_protein': '165',
          'target_carbs': '230',
          'target_fat': '68',
          'updated_at': '2026-11-15T10:00:00.000Z',
        },
      });

      expect(res['imported_user_profile'], equals(1));
      final rows = await db.query('user_profile');
      expect(rows, hasLength(1));
      final active = await dao.getUserProfile();
      expect(active?.id, equals('restored-profile'));
      expect(active?.name, equals('Restaurado'));
      expect(active?.age, equals(32));
      expect(active?.estimatedSteps, equals(10500));
    });

    test('UserProfileDao.getUserProfile and export order by updated_at DESC and legacy missing id defaults to primary', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 8,
          singleInstance: false,
          onCreate: (d, _) => DatabaseSchema.createAllTables(d),
        ),
      );
      addTearDown(db.close);
      final dao = UserProfileDao(() async => db);

      await dao.saveUserProfile(UserProfile(
        id: 'older',
        name: 'Older',
        age: 25,
        height: 170,
        weight: 70,
        bmr: 1650,
        tdee: 2200,
        targetCalories: 1900,
        targetProtein: 140,
        targetCarbs: 190,
        targetFat: 60,
        updatedAt: DateTime(2026, 1, 1),
      ));
      await dao.saveUserProfile(UserProfile(
        id: 'newer',
        name: 'Newer',
        age: 26,
        height: 170,
        weight: 68,
        bmr: 1630,
        tdee: 2180,
        targetCalories: 1850,
        targetProtein: 145,
        targetCarbs: 180,
        targetFat: 58,
        updatedAt: DateTime(2026, 12, 20),
      ));

      expect((await dao.getUserProfile())?.id, equals('newer'));
      final snap = await BackupSnapshotHelper.buildExportSnapshot(db);
      expect((snap['user_profile'] as Map<String, dynamic>)['id'], equals('newer'));

      final legacy = UserProfile.fromMap(const {
        'name': 'Legacy',
        'age': '35',
        'estimated_steps': 'NaN',
        'height': '172',
        'weight': '74',
        'bmr': 1680,
        'tdee': 2300,
        'target_calories': 2000,
        'target_protein': 150,
        'target_carbs': 200,
        'target_fat': 65,
      });
      expect(legacy.id, equals('primary'));
      expect(legacy.age, equals(35));
      expect(legacy.estimatedSteps, equals(8000));
    });
  });
}
