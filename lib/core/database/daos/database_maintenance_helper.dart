import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

/// SQLite maintenance routines: WAL checkpoint, VACUUM, optimize, quick_check, and health stats.
class DatabaseMaintenanceHelper {
  const DatabaseMaintenanceHelper._();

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

    final quickCheckOk = await runQuickCheck(db);

    return {
      'meals_count': mealsCount,
      'pantry_count': pantryCount,
      'weight_logs_count': weightCount,
      'has_user_profile': profileCount > 0,
      'file_size_bytes': fileSizeBytes,
      'file_size_kb': (fileSizeBytes / 1024).toStringAsFixed(1),
      'wal_size_bytes': walSizeBytes,
      'wal_size_kb': (walSizeBytes / 1024).toStringAsFixed(1),
      'quick_check_ok': quickCheckOk,
    };
  }
}
