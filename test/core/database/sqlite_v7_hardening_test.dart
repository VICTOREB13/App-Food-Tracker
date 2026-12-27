import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/daos/fasting_dao.dart';
import 'package:food_tracker/core/database/daos/meal_dao.dart';
import 'package:food_tracker/core/database/daos/user_profile_dao.dart';
import 'package:food_tracker/core/database/daos/weight_log_dao.dart';
import 'package:food_tracker/features/biometrics_weight/models/weight_log.dart';
import 'package:food_tracker/features/fasting_tracker/models/fasting_log.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';

const _v7QueueColumns = [
  'user_context',
  'dishware_diameter_cm',
  'dish_depth_cm',
  'dish_shape',
  'force_analyze',
  'decision_result_json',
  'is_partial',
  'retry_count',
  'error_code',
  'updated_at',
];

Future<Database> _openV7MemoryDb() {
  return databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 7,
      singleInstance: false,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON;'),
      onCreate: (db, _) => DatabaseSchema.createAllTables(db),
    ),
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('SQLite v7 Migration & _safeAddColumn Hardening', () {
    test('onUpgrade v6 -> v7 adds all 10 analysis_queue columns and is idempotent', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 6,
          singleInstance: false,
          onCreate: (d, _) async {
            await d.execute('''CREATE TABLE analysis_queue (
              id TEXT PRIMARY KEY, image_path TEXT NOT NULL, extra_image_paths TEXT,
              meal_type TEXT NOT NULL, date TEXT NOT NULL, status TEXT NOT NULL,
              progress REAL NOT NULL DEFAULT 0.0, stage TEXT NOT NULL DEFAULT 'En cola',
              error TEXT, result_meal_id TEXT, created_at TEXT NOT NULL)''');
          },
        ),
      );

      final beforeCols = await DatabaseSchema.getTableColumns(db, db, 'analysis_queue');
      expect(beforeCols, isNot(contains('user_context')));

      await DatabaseSchema.onUpgrade(db, 6, 7);
      await DatabaseSchema.onUpgrade(db, 6, 7);

      final afterCols = await DatabaseSchema.getTableColumns(db, db, 'analysis_queue');
      expect(identical(beforeCols, afterCols), isFalse);
      expect(afterCols, containsAll(_v7QueueColumns));

      final info = await db.rawQuery('PRAGMA table_info(analysis_queue);');
      final byName = {for (final r in info) r['name'] as String: r};
      expect(byName['force_analyze']?['dflt_value'], equals('0'));
      expect(byName['is_partial']?['dflt_value'], equals('0'));
      expect(byName['retry_count']?['dflt_value'], equals('0'));
      await db.close();
    });

    test('onUpgrade v6 -> v7 creates analysis_queue when table is absent', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 6,
          singleInstance: false,
          onCreate: (d, _) => DatabaseSchema.createMealsTable(d),
        ),
      );

      await DatabaseSchema.onUpgrade(db, 6, 7);
      final cols = await DatabaseSchema.getTableColumns(db, db, 'analysis_queue');
      expect(cols, containsAll(_v7QueueColumns));
      await db.close();
    });

    test('_safeAddColumn rethrows non-duplicate SQLite errors and invalidates cache', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 6,
          singleInstance: false,
          onCreate: (d, _) async {
            await d.execute('CREATE TABLE analysis_queue (id TEXT PRIMARY KEY);');
          },
        ),
      );

      final cachedBefore = await DatabaseSchema.getTableColumns(db, db, 'analysis_queue');
      await db.execute('PRAGMA query_only = ON;');

      await expectLater(
        () => DatabaseSchema.onUpgrade(db, 6, 7),
        throwsA(isA<DatabaseException>()),
      );

      final cachedAfter = await DatabaseSchema.getTableColumns(db, db, 'analysis_queue');
      expect(identical(cachedBefore, cachedAfter), isFalse);
      expect(cachedAfter, equals({'id'}));
      await db.close();
    });
  });

  group('MealDao Hardening & DST Boundaries', () {
    test('getMealsByRange uses exclusive next-day calendar boundary across DST dates', () async {
      final db = await _openV7MemoryDb();
      final mealDao = MealDao(() async => db);

      await mealDao.upsertMeal(Meal(
        id: 'dst-spring-end',
        name: 'Cena cambio horario',
        date: DateTime(2026, 3, 8, 23, 59, 59),
      ));
      await mealDao.upsertMeal(Meal(
        id: 'dst-spring-next',
        name: 'Medianoche siguiente',
        date: DateTime(2026, 3, 9, 0, 0, 0),
      ));
      await mealDao.upsertMeal(Meal(
        id: 'dst-fall-end',
        name: 'Cena otoño',
        date: DateTime(2026, 11, 1, 23, 59, 59),
      ));
      await mealDao.upsertMeal(Meal(
        id: 'dst-fall-next',
        name: 'Medianoche otoño',
        date: DateTime(2026, 11, 2, 0, 0, 0),
      ));

      final spring = await mealDao.getMealsByRange(DateTime(2026, 3, 8), DateTime(2026, 3, 8));
      expect(spring.map((m) => m.id), equals(['dst-spring-end']));

      final fall = await mealDao.getMealsByRange(DateTime(2026, 11, 1), DateTime(2026, 11, 1));
      expect(fall.map((m) => m.id), equals(['dst-fall-end']));
      await db.close();
    });

    test('getDistinctMealDates falls back to date prefix when date_key is null or empty', () async {
      final db = await _openV7MemoryDb();
      final mealDao = MealDao(() async => db);

      await db.insert('meals', {
        'id': 'dk-null',
        'name': 'Null key',
        'meal_type': 'Almuerzo',
        'date': '2026-10-01T12:00:00.000',
        'date_key': null,
        'calories': 300.0,
        'protein': 20.0,
        'carbs': 30.0,
        'fat': 10.0,
      });
      await db.insert('meals', {
        'id': 'dk-empty',
        'name': 'Empty key',
        'meal_type': 'Cena',
        'date': '2026-10-02T20:00:00.000',
        'date_key': '',
        'calories': 400.0,
        'protein': 25.0,
        'carbs': 35.0,
        'fat': 12.0,
      });
      await mealDao.upsertMeal(Meal(
        id: 'dk-ok',
        name: 'Valid key',
        date: DateTime(2026, 10, 3, 8, 0),
      ));

      expect(
        await mealDao.getDistinctMealDates(),
        equals(['2026-10-03', '2026-10-02', '2026-10-01']),
      );
      await db.close();
    });

    test('upsertMeal preserves meal_images id, angle_label, and created_at', () async {
      final db = await _openV7MemoryDb();
      final mealDao = MealDao(() async => db);
      final originalCreated = '2026-10-01T09:15:30.000';
      final meal = Meal(
        id: 'm-preserve',
        name: 'Plato multi',
        date: DateTime(2026, 10, 1, 12, 0),
        imagePath: '/photos/top.jpg',
        extraImagePaths: ['/photos/side.jpg'],
      );
      await mealDao.upsertMeal(meal);
      await db.update(
        'meal_images',
        {'id': 'custom-img-id', 'angle_label': 'side', 'created_at': originalCreated},
        where: 'meal_id = ? AND image_path = ?',
        whereArgs: ['m-preserve', '/photos/side.jpg'],
      );

      await mealDao.upsertMeal(meal.copyWith(
        name: 'Plato multi editado',
        extraImagePaths: ['/photos/side.jpg', '/photos/detail.jpg'],
      ));

      final rows = await db.query(
        'meal_images',
        where: 'meal_id = ?',
        whereArgs: ['m-preserve'],
        orderBy: 'sort_order ASC',
      );
      expect(rows, hasLength(3));
      expect(rows[1]['id'], equals('custom-img-id'));
      expect(rows[1]['angle_label'], equals('side'));
      expect(rows[1]['created_at'], equals(originalCreated));
      expect(rows[2]['image_path'], equals('/photos/detail.jpg'));
      expect(rows[2]['angle_label'], isNull);

      final foundByExtra = await mealDao.getMealByImagePath('/photos/side.jpg');
      expect(foundByExtra?.id, equals('m-preserve'));
      expect(foundByExtra?.extraImagePaths, equals(['/photos/side.jpg', '/photos/detail.jpg']));
      expect(await mealDao.getMealByImagePath('/photos/missing.jpg'), isNull);
      await db.close();
    });
  });

  group('WeightLogDao, UserProfileDao & FastingDao Hardening', () {
    test('WeightLogDao.getWeightLogsByRange enforces exclusive next-day DST boundary', () async {
      final db = await _openV7MemoryDb();
      final weightDao = WeightLogDao(() async => db);

      await weightDao.insertWeightLog(WeightLog(
        id: 'w-end',
        date: DateTime(2026, 3, 8, 23, 59, 59),
        weight: 76.4,
      ));
      await weightDao.insertWeightLog(WeightLog(
        id: 'w-next',
        date: DateTime(2026, 3, 9, 0, 0, 0),
        weight: 76.1,
      ));

      final logs = await weightDao.getWeightLogsByRange(DateTime(2026, 3, 8), DateTime(2026, 3, 8));
      expect(logs.map((l) => l.id), equals(['w-end']));
      await db.close();
    });

    test('WeightLogDao and UserProfileDao propagate DB errors instead of swallowing', () async {
      final db = await _openV7MemoryDb();
      final weightDao = WeightLogDao(() async => db);
      final profileDao = UserProfileDao(() async => db);

      await db.execute('DROP TABLE weight_logs;');
      await db.execute('DROP TABLE user_profile;');

      await expectLater(() => weightDao.getWeightLogById('x'), throwsA(isA<DatabaseException>()));
      await expectLater(() => weightDao.getAllWeightLogs(), throwsA(isA<DatabaseException>()));
      await expectLater(() => weightDao.getLatestWeightLog(), throwsA(isA<DatabaseException>()));
      await expectLater(
        () => weightDao.getWeightLogsByRange(DateTime(2026, 1, 1), DateTime(2026, 1, 2)),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(() => profileDao.getUserProfile(), throwsA(isA<DatabaseException>()));

      expect((await weightDao.getLatestWeightLogResult()).isFailure, isTrue);
      expect(
        (await weightDao.getWeightLogsByRangeResult(DateTime(2026, 1, 1), DateTime(2026, 1, 2))).isFailure,
        isTrue,
      );
      expect((await profileDao.getUserProfileResult()).isFailure, isTrue);
      await db.close();
    });

    test('FastingDao sets end_time when auto-closing previous active fast if null', () async {
      final db = await _openV7MemoryDb();
      final fastingDao = FastingDao(() async => db);

      final first = FastingLog(id: 'f-open', startTime: DateTime(2026, 10, 1, 8), isActive: true);
      final second = FastingLog(id: 'f-new', startTime: DateTime(2026, 10, 2, 8), isActive: true);
      await fastingDao.insertFastingLog(first);
      await fastingDao.insertFastingLog(second);

      final closedFirst = await fastingDao.getFastingLogById('f-open');
      expect(closedFirst?.isActive, isFalse);
      expect(closedFirst?.endTime, isNotNull);

      final preservedEnd = DateTime(2026, 10, 2, 12, 30);
      await db.update(
        'fasting_logs',
        {'end_time': preservedEnd.toIso8601String()},
        where: 'id = ?',
        whereArgs: ['f-new'],
      );
      await fastingDao.updateFastingLog(first.copyWith(isActive: true));

      final closedSecond = await fastingDao.getFastingLogById('f-new');
      expect(closedSecond?.isActive, isFalse);
      expect(closedSecond?.endTime, equals(preservedEnd));
      await db.close();
    });
  });
}
