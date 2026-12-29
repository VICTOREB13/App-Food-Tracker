import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/core/database/daos/correction_memory_dao.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';

/// Normalization, sanitization, and transactional export/restore helpers for
/// `food_correction_memory` (Backup schema v4, Welford portion memory).
class BackupCorrectionMemoryHelper {
  const BackupCorrectionMemoryHelper._();

  static const String tableName = 'food_correction_memory';
  static const int _maxKeyLength = 120;
  static const int _maxNameLength = 80;
  static const int _maxCount = 1000000;
  static const double _maxAvgGrams = 100000.0;
  static const double _maxM2 = 1e12;
  static const double _maxKcalPer100g = 1000.0;
  static const double _maxMacroPer100g = 100.0;
  static const double _maxSodiumPer100g = 100000.0;

  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]+');
  static final RegExp _multiSpace = RegExp(r'\s+');

  /// Normalizes a raw `food_correction_memory` JSON list, skipping non-map entries
  /// and rows without a valid `normalized_key`.
  static List<Map<String, dynamic>> normalizeList(Object? raw) {
    if (raw is! List) return <Map<String, dynamic>>[];
    final result = <Map<String, dynamic>>[];
    for (final entry in raw.whereType<Map>()) {
      final normalized = normalizeRow(Map<String, dynamic>.from(entry));
      if (normalized != null) result.add(normalized);
    }
    return result;
  }

  /// Strictly normalizes a single `food_correction_memory` row without spreading
  /// raw keys. Returns `null` when `normalized_key` is missing or empty.
  static Map<String, dynamic>? normalizeRow(Map<String, dynamic> raw) {
    final key = _sanitizeString(raw['normalized_key'], _maxKeyLength).toLowerCase();
    if (key.isEmpty) return null;

    final rawName = _sanitizeString(raw['display_name'], _maxNameLength);
    final displayName = rawName.isNotEmpty
        ? rawName
        : (key.length <= _maxNameLength ? key : key.substring(0, _maxNameLength).trim());

    return {
      'normalized_key': key,
      'display_name': displayName,
      'avg_grams': _nonNegativeDouble(raw['avg_grams'], _maxAvgGrams),
      'm2': _nonNegativeDouble(raw['m2'], _maxM2),
      'count': _nonNegativeInt(raw['count'], _maxCount),
      'kcal_per_100g': _optionalBoundedDouble(raw['kcal_per_100g'], _maxKcalPer100g),
      'protein_per_100g': _optionalBoundedDouble(raw['protein_per_100g'], _maxMacroPer100g),
      'carbs_per_100g': _optionalBoundedDouble(raw['carbs_per_100g'], _maxMacroPer100g),
      'fat_per_100g': _optionalBoundedDouble(raw['fat_per_100g'], _maxMacroPer100g),
      'fiber_per_100g': _optionalBoundedDouble(raw['fiber_per_100g'], _maxMacroPer100g),
      'sodium_per_100g': _optionalBoundedDouble(raw['sodium_per_100g'], _maxSodiumPer100g),
      'sugar_per_100g': _optionalBoundedDouble(raw['sugar_per_100g'], _maxMacroPer100g),
      'updated_at': _sanitizeIsoDate(raw['updated_at']),
    };
  }

  /// Returns whether [normalized] represents a v4 snapshot authorized to replace
  /// local `food_correction_memory` rows. Legacy v1/v2/v3 payloads return `false`.
  static bool shouldRestore(Map<String, dynamic> normalized) {
    if (!normalized.containsKey(tableName) || normalized[tableName] is! List) {
      return false;
    }
    final rawSchema = normalized['schema_version'];
    if (rawSchema == null) return true;
    final parsed = rawSchema is num
        ? (rawSchema.isFinite ? rawSchema.toInt() : 0)
        : (int.tryParse(rawSchema.toString().trim()) ?? 0);
    return parsed >= 4;
  }

  /// Exports all `food_correction_memory` rows from [db], returning empty list
  /// if the table does not exist in an older schema.
  static Future<List<Map<String, dynamic>>> exportRows(Database db) async {
    final cols = await DatabaseSchema.getTableColumns(db, db, tableName);
    if (cols.isEmpty) return <Map<String, dynamic>>[];
    final orderBy = cols.contains('updated_at')
        ? 'updated_at DESC'
        : (cols.contains('normalized_key') ? 'normalized_key ASC' : null);
    final rows = await db.query(tableName, orderBy: orderBy);
    return rows.map((r) => FoodCorrectionRecord.fromSqliteMap(r).toSqliteMap()).toList();
  }

  /// Clears existing rows inside [txn] and returns deduplicated, column-filtered
  /// rows ready to batch-insert. Returns `null` when existing rows must be preserved.
  static Future<List<Map<String, dynamic>>?> prepareRestore(
    Transaction txn,
    Set<String> columns,
    Map<String, dynamic> normalized,
  ) async {
    if (columns.isEmpty || !columns.contains('normalized_key') || !shouldRestore(normalized)) {
      return null;
    }
    final rowsByKey = <String, Map<String, dynamic>>{};
    for (final row in normalizeList(normalized[tableName])) {
      rowsByKey[row['normalized_key'] as String] = Map<String, dynamic>.from(row)
        ..removeWhere((k, _) => !columns.contains(k));
    }
    await txn.delete(tableName);
    return rowsByKey.values.toList(growable: false);
  }

  /// Queues replacement inserts into [batch] and returns the number of rows queued.
  static int enqueueInserts(Batch batch, List<Map<String, dynamic>> rows) {
    for (final row in rows) {
      batch.insert(tableName, row, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    return rows.length;
  }

  static String _sanitizeString(Object? raw, int maxLength) {
    if (raw is! String) return '';
    final cleaned = raw.replaceAll(_controlChars, ' ').replaceAll(_multiSpace, ' ').trim();
    return cleaned.length <= maxLength ? cleaned : cleaned.substring(0, maxLength).trim();
  }

  static double _nonNegativeDouble(Object? raw, double max) {
    if (raw == null) return 0.0;
    final val = raw is num ? raw.toDouble() : double.tryParse(raw.toString().trim());
    if (val == null || !val.isFinite || val < 0.0) return 0.0;
    return val > max ? max : val;
  }

  static int _nonNegativeInt(Object? raw, int max) {
    if (raw == null) return 0;
    if (raw is int) return raw < 0 ? 0 : (raw > max ? max : raw);
    final val = raw is num ? raw.toDouble() : double.tryParse(raw.toString().trim());
    if (val == null || !val.isFinite || val < 0.0) return 0;
    return val > max ? max : val.truncate();
  }

  static double? _optionalBoundedDouble(Object? raw, double max) {
    if (raw == null) return null;
    final val = raw is num ? raw.toDouble() : double.tryParse(raw.toString().trim());
    if (val == null || !val.isFinite || val < 0.0 || val > max) return null;
    return val;
  }

  static String _sanitizeIsoDate(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isNotEmpty && DateTime.tryParse(trimmed) != null) return trimmed;
    }
    return DateTime.now().toUtc().toIso8601String();
  }
}
