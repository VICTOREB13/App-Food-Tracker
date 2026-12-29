import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/daos/meal_dao_queries.dart';
import 'package:food_tracker/core/errors/failures.dart';
import 'package:food_tracker/core/errors/result.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/core/models/daily_macro_aggregate.dart';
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
      final imageColumns = await DatabaseSchema.getTableColumns(db, txn, 'meal_images');
      final existingImages = <String, Map<String, Object?>>{};
      if (imageColumns.isNotEmpty) {
        final existing = await txn.query('meal_images', where: 'meal_id = ?', whereArgs: [meal.id]);
        for (final row in existing) {
          final path = row['image_path']?.toString().trim() ?? '';
          if (path.isNotEmpty) existingImages[path] = row;
        }
      }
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
        if (meal.items.isNotEmpty) {
          final batch = txn.batch();
          for (final item in meal.items) {
            final itemMap = <String, dynamic>{
              'id': item.id, 'meal_id': meal.id, 'name': item.name,
              if (itemColumns.contains('estimated_grams')) 'estimated_grams': item.estimatedGrams,
              'calories': item.calories, 'protein': item.protein,
              'carbs': item.carbs, 'fat': item.fat,
              if (itemColumns.contains('fiber')) 'fiber': item.fiber,
              if (itemColumns.contains('sodium')) 'sodium': item.sodium,
              if (itemColumns.contains('sugar')) 'sugar': item.sugar,
            };
            batch.insert('meal_items', itemMap, conflictAlgorithm: ConflictAlgorithm.replace);
          }
          await batch.commit(noResult: true);
        }
      }

      if (imageColumns.isNotEmpty) {
        await txn.delete('meal_images', where: 'meal_id = ?', whereArgs: [meal.id]);
        final allPaths = meal.allImagePaths;
        if (allPaths.isNotEmpty) {
          final now = DateTime.now();
          final batch = txn.batch();
          for (var i = 0; i < allPaths.length; i++) {
            final row = existingImages[allPaths[i].trim()];
            final rowId = row?['id']?.toString().trim();
            batch.insert(
              'meal_images',
              MealImage(
                id: (rowId != null && rowId.isNotEmpty) ? rowId : null,
                mealId: meal.id,
                imagePath: allPaths[i],
                sortOrder: i,
                angleLabel: row?['angle_label']?.toString(),
                createdAt: DateTime.tryParse(row?['created_at']?.toString() ?? '') ?? now,
              ).toSqliteMap(),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
          await batch.commit(noResult: true);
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
  Future<List<Meal>> getMealsByRange(DateTime start, DateTime end) =>
      getMealsForExport(start, end, includeImages: true);

  /// Queries meals across inclusive days [start]..[end], optionally skipping image hydration.
  Future<List<Meal>> getMealsForExport(
    DateTime start,
    DateTime end, {
    bool includeImages = false,
  }) async {
    final db = await _getDatabase();
    final meals = await MealDaoQueries.getMealsForRange(db, start, end, includeImages: includeImages);
    return includeImages ? _hydrateExtraImages(db, meals) : meals;
  }

  /// Queries only persisted image paths across `meals` and `meal_images`.
  Future<Set<String>> getReferencedImagePaths() async =>
      MealDaoQueries.getReferencedImagePaths(await _getDatabase());

  @override
  Future<Meal?> getMealByImagePath(String imagePath) async {
    final db = await _getDatabase();
    final hasImages = (await DatabaseSchema.getTableColumns(db, db, 'meal_images')).isNotEmpty;
    final where = hasImages
        ? 'image_path = ? OR EXISTS (SELECT 1 FROM meal_images mi WHERE mi.meal_id = meals.id AND mi.image_path = ?)'
        : 'image_path = ?';
    final results = await db.query(
      'meals',
      where: where,
      whereArgs: hasImages ? [imagePath, imagePath] : [imagePath],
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
    final sql = mealColumns.contains('date_key')
        ? '''SELECT DISTINCT date_key AS meal_date FROM meals
             WHERE date_key IS NOT NULL AND date_key != ''
             UNION
             SELECT DISTINCT substr(date, 1, 10) AS meal_date FROM meals
             WHERE date_key IS NULL OR date_key = ''
             ORDER BY meal_date DESC'''
        : 'SELECT DISTINCT substr(date, 1, 10) AS meal_date FROM meals ORDER BY meal_date DESC';
    final results = await db.rawQuery(sql);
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
    final imageCols = await DatabaseSchema.getTableColumns(db, db, 'meal_images');
    final where = imageCols.isNotEmpty
        ? 'date < ? AND (image_path IS NOT NULL OR EXISTS (SELECT 1 FROM meal_images mi WHERE mi.meal_id = meals.id))'
        : 'date < ? AND image_path IS NOT NULL';
    final results = await db.query('meals', where: where, whereArgs: [cutoffDate.toIso8601String()], orderBy: 'date ASC');
    return _hydrateExtraImages(db, results.map(Meal.fromSqliteMap).toList());
  }

  /// Aggregates daily macro/micro totals in SQL across inclusive calendar days [start]..[end].
  Future<List<DailyMacroAggregate>> getDailyMacroAggregates(DateTime start, DateTime end) async =>
      MealDaoQueries.getDailyMacroAggregates(await _getDatabase(), start, end);

  /// Finds the closest recent meal matching perceptual [dhash] within [maxHamming] bits.
  Future<({Meal meal, int distance})?> findSimilarMealByDhash(
    String dhash, {
    int maxHamming = 6,
    int limit = 60,
    Duration maxAge = const Duration(days: 30),
  }) async =>
      MealDaoQueries.findSimilarMealByDhash(
        await _getDatabase(),
        dhash,
        maxHamming: maxHamming,
        limit: limit,
        maxAge: maxAge,
      );

  @override
  Future<Result<int, DatabaseFailure>> upsertMealResult(Meal meal) async {
    try { return Result.ok(await upsertMeal(meal)); }
    catch (e, s) { return Result.err(DatabaseFailure(message: 'Error al persistir comida: $e', cause: e, stackTrace: s)); }
  }

  @override
  Future<Result<Meal?, DatabaseFailure>> getMealByIdResult(String id) async {
    try { return Result.ok(await getMealById(id)); }
    catch (e, s) { return Result.err(DatabaseFailure(message: 'Error al consultar comida $id: $e', cause: e, stackTrace: s)); }
  }

  @override
  Future<Result<List<Meal>, DatabaseFailure>> getMealsForDayResult(DateTime day) async {
    try { return Result.ok(await getMealsForDay(day)); }
    catch (e, s) { return Result.err(DatabaseFailure(message: 'Error al consultar comidas del día: $e', cause: e, stackTrace: s)); }
  }

  @override
  Future<Result<List<Meal>, DatabaseFailure>> getMealsByRangeResult(DateTime start, DateTime end) async {
    try { return Result.ok(await getMealsByRange(start, end)); }
    catch (e, s) { return Result.err(DatabaseFailure(message: 'Error al consultar comidas por rango: $e', cause: e, stackTrace: s)); }
  }
}
