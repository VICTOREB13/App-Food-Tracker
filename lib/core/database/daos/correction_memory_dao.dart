import 'dart:math' as math;
import 'package:sqflite/sqflite.dart';

/// Persisted row from `food_correction_memory` using Welford's online variance state.
class FoodCorrectionRecord {
  final String normalizedKey;
  final String displayName;
  final double avgGrams;
  final double m2;
  final int count;
  final double? kcalPer100g;
  final double? proteinPer100g;
  final double? carbsPer100g;
  final double? fatPer100g;
  final double? fiberPer100g;
  final double? sodiumPer100g;
  final double? sugarPer100g;
  final String updatedAt;

  const FoodCorrectionRecord({
    required this.normalizedKey,
    required this.displayName,
    required this.avgGrams,
    this.m2 = 0.0,
    required this.count,
    this.kcalPer100g,
    this.proteinPer100g,
    this.carbsPer100g,
    this.fatPer100g,
    this.fiberPer100g,
    this.sodiumPer100g,
    this.sugarPer100g,
    required this.updatedAt,
  });

  bool get hasVerifiedDensity => kcalPer100g != null && kcalPer100g!.isFinite && kcalPer100g! >= 0;

  double get variance => count > 1 ? m2 / (count - 1) : 0.0;
  double get stdDev => count > 1 ? math.sqrt(math.max(0.0, variance)) : 0.0;

  Map<String, dynamic> toSqliteMap() => {
        'normalized_key': normalizedKey,
        'display_name': displayName,
        'avg_grams': avgGrams,
        'm2': m2,
        'count': count,
        'kcal_per_100g': kcalPer100g,
        'protein_per_100g': proteinPer100g,
        'carbs_per_100g': carbsPer100g,
        'fat_per_100g': fatPer100g,
        'fiber_per_100g': fiberPer100g,
        'sodium_per_100g': sodiumPer100g,
        'sugar_per_100g': sugarPer100g,
        'updated_at': updatedAt,
      };

  static double? _optDouble(Object? raw) {
    if (raw == null) return null;
    final val = raw is num ? raw.toDouble() : double.tryParse('$raw');
    return (val != null && val.isFinite) ? val : null;
  }

  factory FoodCorrectionRecord.fromSqliteMap(Map<String, dynamic> map) => FoodCorrectionRecord(
        normalizedKey: map['normalized_key']?.toString() ?? '',
        displayName: map['display_name']?.toString() ?? '',
        avgGrams: _optDouble(map['avg_grams']) ?? 0.0,
        m2: _optDouble(map['m2']) ?? 0.0,
        count: (map['count'] as num?)?.toInt() ?? 1,
        kcalPer100g: _optDouble(map['kcal_per_100g']),
        proteinPer100g: _optDouble(map['protein_per_100g']),
        carbsPer100g: _optDouble(map['carbs_per_100g']),
        fatPer100g: _optDouble(map['fat_per_100g']),
        fiberPer100g: _optDouble(map['fiber_per_100g']),
        sodiumPer100g: _optDouble(map['sodium_per_100g']),
        sugarPer100g: _optDouble(map['sugar_per_100g']),
        updatedAt: map['updated_at']?.toString() ?? '',
      );
}

/// Data Access Object for `food_correction_memory`.
class CorrectionMemoryDao {
  final Future<Database> Function() _getDatabase;

  CorrectionMemoryDao(this._getDatabase);

  Future<FoodCorrectionRecord?> getByKey(String normalizedKey) async {
    final db = await _getDatabase();
    final rows = await db.query(
      'food_correction_memory',
      where: 'normalized_key = ?',
      whereArgs: [normalizedKey],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return FoodCorrectionRecord.fromSqliteMap(rows.first);
  }

  Future<List<FoodCorrectionRecord>> getAll({int? limit}) async {
    final db = await _getDatabase();
    final rows = await db.query(
      'food_correction_memory',
      orderBy: 'updated_at DESC',
      limit: limit,
    );
    return rows.map(FoodCorrectionRecord.fromSqliteMap).toList();
  }

  Future<void> upsert(FoodCorrectionRecord record) async {
    final db = await _getDatabase();
    await db.insert(
      'food_correction_memory',
      record.toSqliteMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> pruneToMaxEntries(int maxEntries) async {
    final db = await _getDatabase();
    await db.rawDelete(
      '''DELETE FROM food_correction_memory
        WHERE normalized_key NOT IN (
          SELECT normalized_key FROM food_correction_memory
          ORDER BY updated_at DESC
          LIMIT ?
        );''',
      [maxEntries],
    );
  }

  Future<int> clear() async {
    final db = await _getDatabase();
    return db.delete('food_correction_memory');
  }
}
