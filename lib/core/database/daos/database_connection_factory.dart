import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/daos/pantry_fts5_helper.dart';

/// Handles SQLite database path resolution, initialization, and pragma configuration.
class DatabaseConnectionFactory {
  static Future<String> getDatabasePath() async {
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      final directory = await getApplicationDocumentsDirectory();
      try {
        final dir = Directory(directory.path);
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
      } catch (_) {}
      return p.join(directory.path, 'app_food_tracker.db');
    } else {
      try {
        final databasesPath = await getDatabasesPath();
        try {
          final dir = Directory(databasesPath);
          if (!await dir.exists()) {
            await dir.create(recursive: true);
          }
        } catch (_) {}
        return p.join(databasesPath, 'app_food_tracker.db');
      } catch (e) {
        debugPrint('Warning: getDatabasesPath failed ($e), falling back to documents');
        final directory = await getApplicationDocumentsDirectory();
        try {
          final dir = Directory(directory.path);
          if (!await dir.exists()) {
            await dir.create(recursive: true);
          }
        } catch (_) {}
        return p.join(directory.path, 'app_food_tracker.db');
      }
    }
  }

  static Future<Database> openFoodTrackerDatabase() async {
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final dbPath = await getDatabasePath();

    return await openDatabase(
      dbPath,
      version: 8,
      onConfigure: configurePragmas,
      onCreate: (db, version) => DatabaseSchema.createAllTables(db),
      onUpgrade: DatabaseSchema.onUpgrade,
      onOpen: (db) async {
        final recursiveOk = await verifyRecursiveTriggersEnabled(db);
        if (!recursiveOk) {
          PantryFts5Helper.markUnavailable(db);
          return;
        }
        await PantryFts5Helper.ensureFts5Once(db);
      },
    );
  }

  static Future<void> configurePragmas(Database db) async {
    try {
      await db.rawQuery('PRAGMA busy_timeout = 5000;');
    } catch (e) {
      debugPrint('Warning: Failed to set PRAGMA busy_timeout: $e');
    }

    try {
      await db.rawQuery('PRAGMA journal_mode = WAL;');
    } catch (e) {
      debugPrint('Warning: Failed to set PRAGMA journal_mode: $e');
    }

    try {
      await db.execute('PRAGMA synchronous = NORMAL;');
    } catch (e) {
      debugPrint('Warning: Failed to set PRAGMA synchronous: $e');
    }

    try {
      await db.execute('PRAGMA foreign_keys = ON;');
    } catch (e) {
      debugPrint('Warning: Failed to set PRAGMA foreign_keys: $e');
    }

    try {
      await db.execute('PRAGMA temp_store = MEMORY;');
    } catch (e) {
      debugPrint('Warning: Failed to set PRAGMA temp_store: $e');
    }

    try {
      await db.execute('PRAGMA cache_size = -8000;');
    } catch (e) {
      debugPrint('Warning: Failed to set PRAGMA cache_size: $e');
    }

    final recursiveOk = await verifyRecursiveTriggersEnabled(db);
    if (!recursiveOk) {
      debugPrint('Warning: PRAGMA recursive_triggers != 1; FTS5 will remain disabled');
    }
  }

  /// Enables `PRAGMA recursive_triggers = ON` and verifies the returned row equals `1`.
  static Future<bool> verifyRecursiveTriggersEnabled(DatabaseExecutor db) async {
    try {
      await db.execute('PRAGMA recursive_triggers = ON;');
      final rows = await db.rawQuery('PRAGMA recursive_triggers;');
      if (rows.isEmpty || rows.first.values.isEmpty) return false;
      final value = rows.first.values.first;
      return value == 1 || value?.toString().trim() == '1';
    } catch (e) {
      debugPrint('Warning: Failed to verify PRAGMA recursive_triggers: $e');
      return false;
    }
  }
}
