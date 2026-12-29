import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/utils/text_normalizer.dart';
import 'package:food_tracker/features/biometrics_weight/models/weight_log.dart';
import 'package:food_tracker/features/fasting_tracker/models/fasting_log.dart';
import 'package:food_tracker/features/food_entry/models/calibrated_dishware.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/models/meal_image.dart';
import 'package:food_tracker/features/food_entry/models/meal_template.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';
import 'package:food_tracker/features/settings_profile/models/user_profile.dart';
import 'backup_correction_memory_helper.dart';

/// Transactional snapshot helper for Backup schema v4 export and restore across
/// 9 SQLite business tables (strictly excluding ephemeral caches).
class BackupSnapshotHelper {
  static const int _sqlChunkSize = 500;

  /// Builds a schema v4 export payload from [db], safely returning empty lists
  /// when newer tables are absent and excluding `ai_cache`/`barcode_cache`.
  static Future<Map<String, dynamic>> buildExportSnapshot(Database db) async {
    final meals = await _exportList(db, 'meals', (c) => c.contains('date') ? 'date DESC' : null, (r) => Meal.fromSqliteMap(r).toJson());
    final mealImages = await _exportList(db, 'meal_images', (c) => c.contains('meal_id') && c.contains('sort_order') ? 'meal_id ASC, sort_order ASC' : null, (r) => MealImage.fromSqliteMap(r).toSqliteMap());
    final pantry = await _exportList(db, 'pantry_items', (_) => null, (r) => PantryItem.fromSqliteMap(r).toJson());
    final weightLogs = await _exportList(db, 'weight_logs', (c) => c.contains('date') ? 'date DESC' : null, (r) => WeightLog.fromSqliteMap(r).toJson());
    final fastingLogs = await _exportList(db, 'fasting_logs', (c) => c.contains('start_time') ? 'start_time DESC' : null, (r) => FastingLog.fromMap(r).toJson());
    final dishware = await _exportList(db, 'calibrated_dishware', (c) => c.contains('created_at') ? 'created_at ASC' : null, (r) => CalibratedDishware.fromMap(r).toJson());
    final templates = await _exportList(db, 'meal_templates', (c) => c.contains('created_at') ? 'created_at DESC' : null, (r) => MealTemplate.fromMap(r).toJson());
    final correctionMemory = await BackupCorrectionMemoryHelper.exportRows(db);

    final profileCols = await DatabaseSchema.getTableColumns(db, db, 'user_profile');
    Map<String, dynamic>? userProfile;
    if (profileCols.isNotEmpty) {
      final rows = await db.query('user_profile', orderBy: profileCols.contains('updated_at') ? 'updated_at DESC' : null, limit: 1);
      if (rows.isNotEmpty) userProfile = UserProfile.fromSqliteMap(rows.first).toJson();
    }

    return {
      'app': 'Victor Engineer Food Tracker',
      'version': '4.0.0',
      'schema_version': 4,
      'export_date': DateTime.now().toIso8601String(),
      'meals_count': meals.length,
      'meal_images_count': mealImages.length,
      'pantry_count': pantry.length,
      'weight_logs_count': weightLogs.length,
      'has_user_profile': userProfile != null,
      'fasting_logs_count': fastingLogs.length,
      'calibrated_dishware_count': dishware.length,
      'meal_templates_count': templates.length,
      'food_correction_memory_count': correctionMemory.length,
      'meals': meals,
      'meal_images': mealImages,
      'pantry_items': pantry,
      'weight_logs': weightLogs,
      'user_profile': userProfile,
      'fasting_logs': fastingLogs,
      'calibrated_dishware': dishware,
      'meal_templates': templates,
      'food_correction_memory': correctionMemory,
    };
  }

  /// Restores a normalized v1/v2/v3/v4 backup payload inside a single SQLite transaction.
  /// Preserves local `food_correction_memory` on legacy backups and ignores ephemeral caches.
  static Future<Map<String, int>> restoreSnapshot(Database db, Map<String, dynamic> normalized) async {
    int importedMeals = 0, importedMealImages = 0, importedPantry = 0, importedWeightLogs = 0;
    int importedUserProfile = 0, importedFastingLogs = 0, importedDishware = 0, importedTemplates = 0, importedCorrectionMemory = 0;

    await db.transaction((txn) async {
      final mealCols = await DatabaseSchema.getTableColumns(db, txn, 'meals');
      final mealItemCols = await DatabaseSchema.getTableColumns(db, txn, 'meal_items');
      final mealImgCols = await DatabaseSchema.getTableColumns(db, txn, 'meal_images');
      final pantryCols = await DatabaseSchema.getTableColumns(db, txn, 'pantry_items');
      final weightCols = await DatabaseSchema.getTableColumns(db, txn, 'weight_logs');
      final profileCols = await DatabaseSchema.getTableColumns(db, txn, 'user_profile');
      final fastingCols = await DatabaseSchema.getTableColumns(db, txn, 'fasting_logs');
      final dishwareCols = await DatabaseSchema.getTableColumns(db, txn, 'calibrated_dishware');
      final templateCols = await DatabaseSchema.getTableColumns(db, txn, 'meal_templates');
      final correctionCols = await DatabaseSchema.getTableColumns(db, txn, BackupCorrectionMemoryHelper.tableName);

      final rawMeals = normalized['meals'];
      final parsedMeals = (mealCols.isNotEmpty && rawMeals is List)
          ? [for (final m in rawMeals.whereType<Map>()) Meal.fromJson(Map<String, dynamic>.from(m))]
          : const <Meal>[];
      final restoredMealIds = {for (final meal in parsedMeals) meal.id};

      if (mealItemCols.isNotEmpty && restoredMealIds.isNotEmpty) {
        await _forChunks(restoredMealIds, (chunk, ph) async {
          await txn.delete('meal_items', where: 'meal_id IN ($ph)', whereArgs: chunk);
        });
      }

      final hasBackupMealImages = normalized.containsKey('meal_images') && normalized['meal_images'] is List;
      final preservedImages = <Map<String, dynamic>>[];
      final validBackupImages = <MealImage>[];

      if (mealImgCols.isNotEmpty) {
        if (!hasBackupMealImages && restoredMealIds.isNotEmpty) {
          await _forChunks(restoredMealIds, (chunk, ph) async {
            final rows = await txn.query('meal_images', where: 'meal_id IN ($ph)', whereArgs: chunk);
            for (final r in rows) {
              preservedImages.add(_filterColumns(r, mealImgCols));
            }
          });
        } else if (hasBackupMealImages) {
          final parsedImages = <MealImage>[];
          for (final item in (normalized['meal_images'] as List).whereType<Map>()) {
            final row = Map<String, dynamic>.from(item);
            if ((row['id']?.toString().trim() ?? '').isEmpty) row['id'] = null;
            final img = MealImage.fromSqliteMap(row);
            if (img.mealId.isNotEmpty && img.imagePath.isNotEmpty) parsedImages.add(img);
          }
          final candidateIds = {for (final img in parsedImages) img.mealId};
          final validMealIds = restoredMealIds.intersection(candidateIds);
          final missingIds = candidateIds.difference(restoredMealIds);
          if (mealCols.isNotEmpty && missingIds.isNotEmpty) {
            await _forChunks(missingIds, (chunk, ph) async {
              final rows = await txn.query('meals', columns: ['id'], where: 'id IN ($ph)', whereArgs: chunk);
              for (final r in rows) {
                final id = r['id']?.toString();
                if (id != null && id.isNotEmpty) validMealIds.add(id);
              }
            });
          }
          for (final img in parsedImages) {
            if (validMealIds.contains(img.mealId)) validBackupImages.add(img);
          }
          // Clear stale rows explicitly so replaced meals match the backup even with FK off.
          await _forChunks(restoredMealIds, (chunk, ph) async {
            await txn.delete('meal_images', where: 'meal_id IN ($ph)', whereArgs: chunk);
          });
        }
      }

      final (fastingLogs, hasActiveFast) = (fastingCols.isNotEmpty && normalized['fasting_logs'] is List)
          ? _enforceSingleFlag<FastingLog>(
              _parseById(normalized['fasting_logs'] as List, FastingLog.fromJson, (f) => f.id),
              isFlagged: (f) => f.isActive,
              timestampOf: (f) => f.startTime,
              idOf: (f) => f.id,
              clearFlag: (f) => f.copyWith(isActive: false),
            )
          : (const <FastingLog>[], false);
      if (hasActiveFast && fastingCols.contains('is_active')) {
        await txn.update('fasting_logs', {'is_active': 0}, where: 'is_active = 1');
      }

      final (dishwareList, hasDefaultDishware) =
          (dishwareCols.isNotEmpty && normalized['calibrated_dishware'] is List)
              ? _enforceSingleFlag<CalibratedDishware>(
                  _parseById(normalized['calibrated_dishware'] as List, CalibratedDishware.fromJson, (d) => d.id),
                  isFlagged: (d) => d.isDefault,
                  timestampOf: (d) => d.createdAt,
                  idOf: (d) => d.id,
                  clearFlag: (d) => d.copyWith(isDefault: false),
                )
              : (const <CalibratedDishware>[], false);
      if (hasDefaultDishware && dishwareCols.contains('is_default')) {
        await txn.update('calibrated_dishware', {'is_default': 0}, where: 'is_default = 1');
      }
      final correctionRows = await BackupCorrectionMemoryHelper.prepareRestore(txn, correctionCols, normalized);

      final batch = txn.batch();
      importedMeals = _batchInsertModels(batch, 'meals', mealCols, parsedMeals, (m) => m.toSqliteMap());
      if (mealItemCols.isNotEmpty) {
        for (final meal in parsedMeals) {
          for (final item in meal.items) {
            batch.insert('meal_items', _filterColumns({...item.toMap(), 'meal_id': meal.id}, mealItemCols), conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
      }
      if (!hasBackupMealImages) {
        for (final img in preservedImages) {
          batch.insert('meal_images', img, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      } else {
        importedMealImages = _batchInsertModels(batch, 'meal_images', mealImgCols, validBackupImages, (i) => i.toSqliteMap());
      }
      importedPantry = _batchInsertRaw(batch, 'pantry_items', pantryCols, normalized['pantry_items'], (m) {
        final item = PantryItem.fromJson(m);
        final row = item.toSqliteMap();
        if (pantryCols.contains('search_text')) {
          row['search_text'] = TextNormalizer.buildPantrySearchText(name: item.name, brand: item.brand, matchKeywords: item.matchKeywords);
        }
        return row;
      });
      importedWeightLogs = _batchInsertRaw(batch, 'weight_logs', weightCols, normalized['weight_logs'], (m) => WeightLog.fromJson(m).toSqliteMap());
      final userProfile = normalized['user_profile'];
      if (profileCols.isNotEmpty && userProfile is Map && userProfile.isNotEmpty) {
        await txn.delete('user_profile');
        final map = UserProfile.fromJson(Map<String, dynamic>.from(userProfile)).toSqliteMap();
        batch.insert('user_profile', _filterColumns(map, profileCols), conflictAlgorithm: ConflictAlgorithm.replace);
        importedUserProfile = 1;
      }
      importedFastingLogs = _batchInsertModels(batch, 'fasting_logs', fastingCols, fastingLogs, (f) => f.toMap());
      importedDishware = _batchInsertModels(batch, 'calibrated_dishware', dishwareCols, dishwareList, (d) => d.toMap());
      importedTemplates = _batchInsertRaw(batch, 'meal_templates', templateCols, normalized['meal_templates'], (m) => MealTemplate.fromJson(m).toMap());
      if (correctionRows != null) importedCorrectionMemory = BackupCorrectionMemoryHelper.enqueueInserts(batch, correctionRows);
      await batch.commit(noResult: true);
    });

    return {
      'imported_meals': importedMeals, 'imported_pantry': importedPantry,
      'imported_weight_logs': importedWeightLogs, 'imported_user_profile': importedUserProfile,
      'imported_meal_images': importedMealImages, 'imported_fasting_logs': importedFastingLogs,
      'imported_dishware': importedDishware, 'imported_templates': importedTemplates,
      'imported_correction_memory': importedCorrectionMemory,
    };
  }

  static Future<List<Map<String, dynamic>>> _exportList(Database db, String table, String? Function(Set<String> cols) orderByBuilder, Map<String, dynamic> Function(Map<String, dynamic> row) mapper) async {
    final cols = await DatabaseSchema.getTableColumns(db, db, table);
    if (cols.isEmpty) return <Map<String, dynamic>>[];
    final rows = await db.query(table, orderBy: orderByBuilder(cols));
    return rows.map(mapper).toList();
  }

  static int _batchInsertModels<T>(Batch batch, String table, Set<String> cols, Iterable<T> models, Map<String, dynamic> Function(T) toRow) {
    if (cols.isEmpty) return 0;
    var count = 0;
    for (final m in models) {
      batch.insert(table, _filterColumns(toRow(m), cols), conflictAlgorithm: ConflictAlgorithm.replace);
      count++;
    }
    return count;
  }

  static int _batchInsertRaw(
    Batch batch,
    String table,
    Set<String> cols,
    Object? raw,
    Map<String, dynamic> Function(Map<String, dynamic>) toRow,
  ) {
    if (cols.isEmpty || raw is! List) return 0;
    var count = 0;
    for (final item in raw.whereType<Map>()) {
      batch.insert(table, _filterColumns(toRow(Map<String, dynamic>.from(item)), cols), conflictAlgorithm: ConflictAlgorithm.replace);
      count++;
    }
    return count;
  }

  static List<T> _parseById<T>(
    List raw,
    T Function(Map<String, dynamic>) fromJson,
    String Function(T) idOf,
  ) {
    final byId = <String, T>{};
    for (final item in raw.whereType<Map>()) {
      final parsed = fromJson(Map<String, dynamic>.from(item));
      byId[idOf(parsed)] = parsed;
    }
    return byId.values.toList();
  }

  static (List<T>, bool) _enforceSingleFlag<T>(
    List<T> items, {
    required bool Function(T) isFlagged,
    required DateTime Function(T) timestampOf,
    required String Function(T) idOf,
    required T Function(T) clearFlag,
  }) {
    T? winner;
    for (final item in items) {
      if (!isFlagged(item)) continue;
      if (winner == null) {
        winner = item;
      } else if (!timestampOf(item).isBefore(timestampOf(winner))) {
        winner = item;
      }
    }
    if (winner == null) return (items, false);
    final winnerId = idOf(winner);
    return ([for (final i in items) (isFlagged(i) && idOf(i) != winnerId) ? clearFlag(i) : i], true);
  }

  static Map<String, dynamic> _filterColumns(Map<String, dynamic> row, Set<String> cols) =>
      Map<String, dynamic>.from(row)..removeWhere((k, _) => !cols.contains(k));

  static Future<void> _forChunks(
    Iterable<String> items,
    Future<void> Function(List<String> chunk, String placeholders) fn,
  ) async {
    final list = items.toList(growable: false);
    for (var i = 0; i < list.length; i += _sqlChunkSize) {
      final end = i + _sqlChunkSize > list.length ? list.length : i + _sqlChunkSize;
      final chunk = list.sublist(i, end);
      await fn(chunk, List.filled(chunk.length, '?').join(','));
    }
  }
}
