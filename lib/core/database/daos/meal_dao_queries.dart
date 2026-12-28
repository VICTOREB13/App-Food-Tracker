import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/models/daily_macro_aggregate.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/services/image_quality_analyzer.dart';

/// Read-only analytical and media-path query helpers extracted from [MealDao].
class MealDaoQueries {
  const MealDaoQueries._();

  /// Queries only persisted image paths across `meals` and `meal_images`.
  static Future<Set<String>> getReferencedImagePaths(Database db) async {
    final referenced = <String>{};
    final mealRows = await db.rawQuery(
      "SELECT image_path FROM meals WHERE image_path IS NOT NULL AND image_path != ''",
    );
    for (final row in mealRows) {
      final path = row['image_path']?.toString().trim() ?? '';
      if (path.isNotEmpty) referenced.add(path);
    }
    final imageCols = await DatabaseSchema.getTableColumns(db, db, 'meal_images');
    if (imageCols.isNotEmpty) {
      final extraRows = await db.rawQuery(
        "SELECT image_path FROM meal_images WHERE image_path IS NOT NULL AND image_path != ''",
      );
      for (final row in extraRows) {
        final path = row['image_path']?.toString().trim() ?? '';
        if (path.isNotEmpty) referenced.add(path);
      }
    }
    return referenced;
  }

  /// Queries meals across inclusive days [start]..[end], optionally skipping image columns.
  static Future<List<Meal>> getMealsForRange(
    Database db,
    DateTime start,
    DateTime end, {
    bool includeImages = false,
  }) async {
    final startIso = DateTime(start.year, start.month, start.day).toIso8601String();
    final endExclusive = DateTime(end.year, end.month, end.day + 1).toIso8601String();
    final cols = await DatabaseSchema.getTableColumns(db, db, 'meals');
    final selectCols = includeImages || cols.isEmpty
        ? null
        : cols.where((c) => c != 'image_path' && c != 'image_dhash').toList(growable: false);
    final results = await db.query(
      'meals',
      columns: selectCols,
      where: 'date >= ? AND date < ?',
      whereArgs: [startIso, endExclusive],
      orderBy: 'date ASC',
    );
    return results.map(Meal.fromSqliteMap).toList();
  }

  /// Aggregates daily macro/micro totals in SQL across inclusive calendar days [start]..[end].
  static Future<List<DailyMacroAggregate>> getDailyMacroAggregates(
    Database db,
    DateTime start,
    DateTime end,
  ) async {
    final cols = await DatabaseSchema.getTableColumns(db, db, 'meals');
    final dateKeyExpr = cols.contains('date_key')
        ? "COALESCE(NULLIF(date_key, ''), substr(date, 1, 10))"
        : 'substr(date, 1, 10)';
    final fiberExpr = cols.contains('fiber') ? 'COALESCE(SUM(fiber), 0.0)' : '0.0';
    final sodiumExpr = cols.contains('sodium') ? 'COALESCE(SUM(sodium), 0.0)' : '0.0';
    final sugarExpr = cols.contains('sugar') ? 'COALESCE(SUM(sugar), 0.0)' : '0.0';
    final startIso = DateTime(start.year, start.month, start.day).toIso8601String();
    final endExclusive = DateTime(end.year, end.month, end.day + 1).toIso8601String();
    final rows = await db.rawQuery(
      '''SELECT $dateKeyExpr AS date_key, COUNT(*) AS meal_count,
        COALESCE(SUM(calories), 0.0) AS calories, COALESCE(SUM(protein), 0.0) AS protein,
        COALESCE(SUM(carbs), 0.0) AS carbs, COALESCE(SUM(fat), 0.0) AS fat,
        $fiberExpr AS fiber, $sodiumExpr AS sodium, $sugarExpr AS sugar
      FROM meals WHERE date >= ? AND date < ? GROUP BY 1 ORDER BY 1 ASC''',
      [startIso, endExclusive],
    );
    return rows.map(DailyMacroAggregate.fromSqliteMap).toList();
  }

  /// Finds the closest recent meal matching perceptual [dhash] within [maxHamming] bits.
  /// Queries only indexed non-null `image_dhash` rows (`idx_meals_image_dhash`) — no full scan.
  static Future<({Meal meal, int distance})?> findSimilarMealByDhash(
    Database db,
    String dhash, {
    int maxHamming = ImageQualityAnalyzer.defaultDuplicateHammingThreshold,
    int limit = 60,
    Duration maxAge = const Duration(days: 30),
  }) async {
    final normalized = dhash.trim().toLowerCase();
    if (normalized.length != 16) return null;
    final cols = await DatabaseSchema.getTableColumns(db, db, 'meals');
    if (!cols.contains('image_dhash')) return null;

    // Fast exact hit on partial index idx_meals_image_dhash.
    final exact = await db.query(
      'meals',
      where: 'image_dhash = ?',
      whereArgs: [normalized],
      orderBy: 'date DESC',
      limit: 1,
    );
    if (exact.isNotEmpty) {
      return (meal: Meal.fromSqliteMap(exact.first), distance: 0);
    }

    final cutoff = DateTime.now().subtract(maxAge).toIso8601String();
    final rows = await db.query(
      'meals',
      where: "image_dhash IS NOT NULL AND image_dhash != '' AND date >= ?",
      whereArgs: [cutoff],
      orderBy: 'date DESC',
      limit: limit,
    );
    final threshold = maxHamming.clamp(0, ImageQualityAnalyzer.maxDuplicateHammingThreshold);
    Map<String, Object?>? bestRow;
    int bestDistance = threshold + 1;
    for (final row in rows) {
      final candidate = row['image_dhash']?.toString();
      final dist = ImageQualityAnalyzer.hammingDistance(normalized, candidate);
      if (dist <= threshold && dist < bestDistance) {
        bestDistance = dist;
        bestRow = row;
        if (dist == 0) break;
      }
    }
    if (bestRow == null) return null;
    return (meal: Meal.fromSqliteMap(bestRow), distance: bestDistance);
  }
}
