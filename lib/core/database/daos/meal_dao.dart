import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/errors/failures.dart';
import 'package:food_tracker/core/errors/result.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/models/meal_image.dart';

/// Data Access Object for meals, constituent food items, and multi-angle images.
class MealDao implements IMealDao {
  final Future<Database> Function() _getDatabase;

  MealDao(this._getDatabase);

  @override
  Future<int> insertMeal(Meal meal) async => await upsertMeal(meal);

  @override
  Future<int> updateMeal(Meal meal) async => await upsertMeal(meal);

  @override
  Future<int> upsertMeal(Meal meal) async {
    final db = await _getDatabase();
    return await db.transaction((txn) async {
      final mealColumns = await DatabaseSchema.getTableColumns(db, txn, 'meals');
      final mealMap = Map<String, dynamic>.from(meal.toSqliteMap());
      if (mealColumns.isNotEmpty) {
        mealMap.removeWhere((k, _) => !mealColumns.contains(k));
      }
      final result = await txn.insert(
        'meals',
        mealMap,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      final itemColumns = await DatabaseSchema.getTableColumns(db, txn, 'meal_items');
      if (itemColumns.isNotEmpty) {
        await txn.delete('meal_items', where: 'meal_id = ?', whereArgs: [meal.id]);
        for (final item in meal.items) {
          final itemMap = <String, dynamic>{
            'id': item.id,
            'meal_id': meal.id,
            'name': item.name,
            'calories': item.calories,
            'protein': item.protein,
            'carbs': item.carbs,
            'fat': item.fat,
            if (itemColumns.contains('fiber')) 'fiber': item.fiber,
            if (itemColumns.contains('sodium')) 'sodium': item.sodium,
            if (itemColumns.contains('sugar')) 'sugar': item.sugar,
          };
          await txn.insert('meal_items', itemMap, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }

      final imageColumns = await DatabaseSchema.getTableColumns(db, txn, 'meal_images');
      if (imageColumns.isNotEmpty) {
        await txn.delete('meal_images', where: 'meal_id = ?', whereArgs: [meal.id]);
        final allPaths = meal.allImagePaths;
        final now = DateTime.now();
        for (var i = 0; i < allPaths.length; i++) {
          await txn.insert(
            'meal_images',
            MealImage(
              id: '${meal.id}_img_$i',
              mealId: meal.id,
              imagePath: allPaths[i],
              sortOrder: i,
              createdAt: now,
            ).toSqliteMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      return result;
    });
  }

  Future<List<Meal>> _hydrateExtraImages(Database db, List<Meal> meals) async {
    if (meals.isEmpty) return meals;
    final imageCols = await DatabaseSchema.getTableColumns(db, db, 'meal_images');
    if (imageCols.isEmpty) return meals;
    final ids = meals.map((m) => m.id).toList();
    final byMeal = <String, List<String>>{};
    for (var i = 0; i < ids.length; i += 500) {
      final end = (i + 500 > ids.length) ? ids.length : i + 500;
      final chunk = ids.sublist(i, end);
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await db.query(
        'meal_images',
        columns: ['meal_id', 'image_path'],
        where: 'meal_id IN ($placeholders)',
        whereArgs: chunk,
        orderBy: 'sort_order ASC',
      );
      for (final row in rows) {
        final mealId = row['meal_id']?.toString();
        final path = row['image_path']?.toString().trim() ?? '';
        if (mealId != null && path.isNotEmpty) {
          byMeal.putIfAbsent(mealId, () => []).add(path);
        }
      }
    }
    if (byMeal.isEmpty) return meals;
    return meals.map((meal) {
      final paths = byMeal[meal.id];
      if (paths == null || paths.isEmpty) return meal;
      final primary = meal.imagePath?.trim() ?? '';
      final extras = paths.where((p) => p != primary).toList();
      return extras.isEmpty ? meal : meal.copyWith(extraImagePaths: extras);
    }).toList();
  }

  @override
  Future<int> deleteMeal(String id) async {
    final db = await _getDatabase();
    return await db.delete('meals', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<Meal?> getMealById(String id) async {
    final db = await _getDatabase();
    final results = await db.query('meals', where: 'id = ?', whereArgs: [id], limit: 1);
    if (results.isEmpty) return null;
    final hydrated = await _hydrateExtraImages(db, [Meal.fromSqliteMap(results.first)]);
    return hydrated.first;
  }

  @override
  Future<List<Meal>> getMealsForDay(DateTime day) async {
    final db = await _getDatabase();
    final startOfDay = DateTime(day.year, day.month, day.day).toIso8601String();
    final nextDay = DateTime(day.year, day.month, day.day + 1).toIso8601String();
    final results = await db.query(
      'meals',
      where: 'date >= ? AND date < ?',
      whereArgs: [startOfDay, nextDay],
      orderBy: 'date ASC',
    );
    return _hydrateExtraImages(db, results.map(Meal.fromSqliteMap).toList());
  }

  @override
  Future<List<Meal>> getAllMeals() async {
    final db = await _getDatabase();
    final results = await db.query('meals', orderBy: 'date DESC');
    return _hydrateExtraImages(db, results.map(Meal.fromSqliteMap).toList());
  }

  @override
  Future<List<Meal>> getMealsByRange(DateTime start, DateTime end) async {
    final db = await _getDatabase();
    final startIso = DateTime(start.year, start.month, start.day).toIso8601String();
    final endExclusive =
        DateTime(end.year, end.month, end.day).add(const Duration(days: 1)).toIso8601String();
    final results = await db.query(
      'meals',
      where: 'date >= ? AND date < ?',
      whereArgs: [startIso, endExclusive],
      orderBy: 'date ASC',
    );
    return _hydrateExtraImages(db, results.map(Meal.fromSqliteMap).toList());
  }

  @override
  Future<Meal?> getMealByImagePath(String imagePath) async {
    final db = await _getDatabase();
    final results = await db.query(
      'meals',
      where: 'image_path = ?',
      whereArgs: [imagePath],
      limit: 1,
    );
    if (results.isEmpty) return null;
    final hydrated = await _hydrateExtraImages(db, [Meal.fromSqliteMap(results.first)]);
    return hydrated.first;
  }

  @override
  Future<List<String>> getDistinctMealDates() async {
    final db = await _getDatabase();
    final mealColumns = await DatabaseSchema.getTableColumns(db, db, 'meals');
    if (mealColumns.contains('date_key')) {
      final indexed = await db.rawQuery(
        "SELECT DISTINCT date_key AS meal_date FROM meals WHERE date_key IS NOT NULL AND date_key != '' ORDER BY date_key DESC",
      );
      if (indexed.isNotEmpty) {
        return indexed.map((r) => r['meal_date'] as String?).whereType<String>().toList();
      }
    }
    final results = await db.rawQuery(
      'SELECT DISTINCT substr(date, 1, 10) AS meal_date FROM meals ORDER BY meal_date DESC',
    );
    return results.map((r) => r['meal_date'] as String?).whereType<String>().toList();
  }

  @override
  Future<int> clearMealImagePath(String mealId) async {
    final db = await _getDatabase();
    return await db.transaction((txn) async {
      final count = await txn.update(
        'meals',
        {'image_path': null},
        where: 'id = ?',
        whereArgs: [mealId],
      );
      final imageColumns = await DatabaseSchema.getTableColumns(db, txn, 'meal_images');
      if (imageColumns.isNotEmpty) {
        await txn.delete('meal_images', where: 'meal_id = ?', whereArgs: [mealId]);
      }
      return count;
    });
  }

  @override
  Future<List<Meal>> getMealsOlderThanWithImages(DateTime cutoffDate) async {
    final db = await _getDatabase();
    final results = await db.query(
      'meals',
      where: 'date < ? AND image_path IS NOT NULL',
      whereArgs: [cutoffDate.toIso8601String()],
      orderBy: 'date ASC',
    );
    return _hydrateExtraImages(db, results.map(Meal.fromSqliteMap).toList());
  }

  // ==========================================
  // FUNCTIONAL RESULT APIS
  // ==========================================

  @override
  Future<Result<int, DatabaseFailure>> upsertMealResult(Meal meal) async {
    try {
      return Result.ok(await upsertMeal(meal));
    } catch (e, stack) {
      return Result.err(
        DatabaseFailure(message: 'Error al persistir comida: $e', cause: e, stackTrace: stack),
      );
    }
  }

  @override
  Future<Result<Meal?, DatabaseFailure>> getMealByIdResult(String id) async {
    try {
      return Result.ok(await getMealById(id));
    } catch (e, stack) {
      return Result.err(
        DatabaseFailure(message: 'Error al consultar comida $id: $e', cause: e, stackTrace: stack),
      );
    }
  }

  @override
  Future<Result<List<Meal>, DatabaseFailure>> getMealsForDayResult(DateTime day) async {
    try {
      return Result.ok(await getMealsForDay(day));
    } catch (e, stack) {
      return Result.err(
        DatabaseFailure(
          message: 'Error al consultar comidas del día: $e',
          cause: e,
          stackTrace: stack,
        ),
      );
    }
  }

  @override
  Future<Result<List<Meal>, DatabaseFailure>> getMealsByRangeResult(
    DateTime start,
    DateTime end,
  ) async {
    try {
      return Result.ok(await getMealsByRange(start, end));
    } catch (e, stack) {
      return Result.err(
        DatabaseFailure(
          message: 'Error al consultar comidas por rango: $e',
          cause: e,
          stackTrace: stack,
        ),
      );
    }
  }
}
