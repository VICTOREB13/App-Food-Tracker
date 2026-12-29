import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/core/database/daos/ai_cache_dao.dart';
import 'package:food_tracker/core/database/daos/barcode_cache_dao.dart';

/// SQLite maintenance routines: cache pruning, WAL checkpoint, VACUUM, quick_check, and health stats.
class DatabaseMaintenanceHelper {
  const DatabaseMaintenanceHelper._();

  static final Expando<bool> _cachesPruned = Expando<bool>('db_caches_pruned');

  /// Schedules a one-time, non-blocking expired cache prune for [db].
  static void schedulePruneExpiredCaches(
    Database db,
    AiCacheDao aiCacheDao,
    BarcodeCacheDao barcodeCacheDao,
  ) {
    if (_cachesPruned[db] == true || !db.isOpen) return;
    unawaited(pruneExpiredCachesOnce(db, aiCacheDao, barcodeCacheDao));
  }

  /// Best-effort deletes expired rows from `ai_cache` and `barcode_cache` once per [db].
  static Future<void> pruneExpiredCachesOnce(
    Database db,
    AiCacheDao aiCacheDao,
    BarcodeCacheDao barcodeCacheDao,
  ) async {
    if (_cachesPruned[db] == true || !db.isOpen) return;
    _cachesPruned[db] = true;
    try {
      await aiCacheDao.pruneExpired();
    } catch (e) {
      debugPrint('Warning: ai_cache pruneExpired failed: $e');
    }
    if (!db.isOpen) return;
    try {
      await barcodeCacheDao.pruneExpired();
    } catch (e) {
      debugPrint('Warning: barcode_cache pruneExpired failed: $e');
    }
  }

  /// Checkpoints and truncates the WAL file, compacts storage via VACUUM, and runs PRAGMA optimize.
  static Future<void> executeVacuum(Database db) async {
    try {
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (e) {
      debugPrint('Warning: PRAGMA wal_checkpoint(TRUNCATE) failed: $e');
    }

    await db.execute('VACUUM;');

    try {
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (e) {
      debugPrint('Warning: post-VACUUM PRAGMA wal_checkpoint(TRUNCATE) failed: $e');
    }

    try {
      await db.rawQuery('PRAGMA optimize;');
    } catch (e) {
      debugPrint('Warning: PRAGMA optimize failed: $e');
    }
  }

  /// Runs PRAGMA quick_check and returns true only when SQLite reports a single 'ok' row.
  static Future<bool> runQuickCheck(Database db) async {
    try {
      final rows = await db.rawQuery('PRAGMA quick_check;');
      if (rows.length != 1 || rows.first.values.isEmpty) return false;
      final value = rows.first.values.first?.toString().trim().toLowerCase();
      return value == 'ok';
    } catch (e) {
      debugPrint('Warning: PRAGMA quick_check failed: $e');
      return false;
    }
  }

  /// Collects table counts, main/WAL file sizes, and integrity status.
  static Future<Map<String, dynamic>> getDatabaseStats(Database db) async {
    final mealsCountRes = await db.rawQuery('SELECT COUNT(*) as count FROM meals;');
    final mealsCount = Sqflite.firstIntValue(mealsCountRes) ?? 0;

    final pantryCountRes = await db.rawQuery('SELECT COUNT(*) as count FROM pantry_items;');
    final pantryCount = Sqflite.firstIntValue(pantryCountRes) ?? 0;

    var weightCount = 0;
    try {
      final weightCountRes = await db.rawQuery('SELECT COUNT(*) as count FROM weight_logs;');
      weightCount = Sqflite.firstIntValue(weightCountRes) ?? 0;
    } catch (_) {}

    var profileCount = 0;
    try {
      final profileCountRes = await db.rawQuery('SELECT COUNT(*) as count FROM user_profile;');
      profileCount = Sqflite.firstIntValue(profileCountRes) ?? 0;
    } catch (_) {}

    var fileSizeBytes = 0;
    var walSizeBytes = 0;
    try {
      final dbPath = db.path;
      if (dbPath.isNotEmpty && dbPath != inMemoryDatabasePath) {
        final file = File(dbPath);
        if (await file.exists()) {
          fileSizeBytes = await file.length();
        }
        final walFile = File('$dbPath-wal');
        if (await walFile.exists()) {
          walSizeBytes = await walFile.length();
        }
      }
    } catch (_) {}

    return {
      'meals_count': mealsCount,
      'pantry_count': pantryCount,
      'weight_logs_count': weightCount,
      'has_user_profile': profileCount > 0,
      'file_size_bytes': fileSizeBytes,
      'file_size_kb': (fileSizeBytes / 1024).toStringAsFixed(1),
      'wal_size_bytes': walSizeBytes,
      'wal_size_kb': (walSizeBytes / 1024).toStringAsFixed(1),
    };
  }
}
