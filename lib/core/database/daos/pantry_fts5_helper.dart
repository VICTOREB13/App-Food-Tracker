import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/core/utils/text_normalizer.dart';

/// Runtime-safe SQLite FTS5 indexing, trigger sync, and query sanitization for pantry search.
class PantryFts5Helper {
  const PantryFts5Helper._();

  static const String ftsTableName = 'pantry_fts';
  static const List<String> _requiredColumns = [
    'name',
    'brand',
    'match_keywords',
    'search_text',
  ];
  static const Set<String> _reservedOperators = {'and', 'or', 'not', 'near'};
  static final RegExp _nonAlphanumeric = RegExp(r'[^a-z0-9]+');

  static final Expando<bool> _availability = Expando<bool>('pantry_fts5_available');
  static final Expando<bool> _initialized = Expando<bool>('pantry_fts5_initialized');

  /// Returns true when [rawQuery] contains SQL LIKE wildcard/escape chars requiring exact LIKE.
  static bool containsLikeEscapableChar(String rawQuery) =>
      rawQuery.contains('%') || rawQuery.contains('_') || rawQuery.contains(r'\');

  /// Sanitizes user input into a safe FTS5 prefix MATCH expression (e.g. `"arep"* "queso"*`).
  ///
  /// Strips diacritics via [TextNormalizer], removes FTS5 syntax chars and reserved operators
  /// (`AND`, `OR`, `NOT`, `NEAR`), deduplicates tokens, and quotes each term as `"token"*`.
  /// Returns an empty string when no searchable token remains.
  static String buildPrefixMatchQuery(String rawQuery) {
    final normalized = TextNormalizer.normalize(rawQuery);
    if (normalized.isEmpty) return '';

    final tokens = <String>{};
    for (final part in normalized.split(_nonAlphanumeric)) {
      if (part.isEmpty || _reservedOperators.contains(part)) continue;
      tokens.add(part);
    }
    if (tokens.isEmpty) return '';
    return tokens.map((token) => '"$token"*').join(' ');
  }

  /// Returns true only for permanent schema/module errors that justify disabling FTS5.
  static bool isPermanentFtsError(Object error) {
    final msg = error.toString().toLowerCase();
    if (msg.contains('sqlite_busy') ||
        msg.contains('database is locked') ||
        msg.contains('sqlite_locked') ||
        msg.contains('database table is locked')) {
      return false;
    }
    return msg.contains('no such table') ||
        msg.contains('no such module') ||
        msg.contains('fts5');
  }

  /// Ensures `pantry_fts` and sync triggers exist at most once per [Database] handle.
  static Future<bool> ensureFts5Once(Database db) async {
    if (_initialized[db] == true) return _availability[db] ?? false;
    return ensureFts5(db);
  }

  /// Probes SQLite FTS5 support and idempotently configures `pantry_fts`, triggers, and backfill.
  ///
  /// Never throws if an OEM SQLite build omits FTS5 or if `pantry_items` uses a legacy schema.
  static Future<bool> ensureFts5(DatabaseExecutor db) async {
    if (db is Database) {
      _initialized[db] = true;
    }

    try {
      final hasRequiredSchema = await _hasRequiredPantryColumns(db);
      if (!hasRequiredSchema) {
        _setAvailability(db, false);
        return false;
      }

      final hasFts5Option = await _hasFts5CompileOption(db);
      if (!hasFts5Option) {
        _setAvailability(db, false);
        return false;
      }

      final existing = await db.rawQuery(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ? LIMIT 1;",
        [ftsTableName],
      );
      final wasMissing = existing.isEmpty;

      // Required so INSERT OR REPLACE (ConflictAlgorithm.replace) fires AFTER DELETE triggers.
      var recursiveOk = false;
      try {
        await db.execute('PRAGMA recursive_triggers = ON;');
        final rtRows = await db.rawQuery('PRAGMA recursive_triggers;');
        final rtVal = rtRows.isNotEmpty && rtRows.first.values.isNotEmpty
            ? rtRows.first.values.first
            : null;
        recursiveOk = rtVal == 1 || rtVal?.toString().trim() == '1';
      } catch (e) {
        debugPrint('Warning: Failed to verify PRAGMA recursive_triggers for FTS5: $e');
      }
      if (!recursiveOk) {
        debugPrint('Warning: PRAGMA recursive_triggers != 1; disabling FTS5 in favor of LIKE');
        _setAvailability(db, false);
        return false;
      }

      await db.execute('''CREATE VIRTUAL TABLE IF NOT EXISTS $ftsTableName USING fts5(
        name,
        brand,
        match_keywords,
        search_text,
        content='pantry_items',
        content_rowid='rowid',
        tokenize='unicode61 remove_diacritics 2'
      );''');

      await db.execute('''CREATE TRIGGER IF NOT EXISTS pantry_items_fts_ai
        AFTER INSERT ON pantry_items BEGIN
          INSERT INTO $ftsTableName(rowid, name, brand, match_keywords, search_text)
          VALUES (new.rowid, new.name, new.brand, new.match_keywords, new.search_text);
        END;''');

      await db.execute('''CREATE TRIGGER IF NOT EXISTS pantry_items_fts_ad
        AFTER DELETE ON pantry_items BEGIN
          INSERT INTO $ftsTableName($ftsTableName, rowid, name, brand, match_keywords, search_text)
          VALUES ('delete', old.rowid, old.name, old.brand, old.match_keywords, old.search_text);
        END;''');

      await db.execute('''CREATE TRIGGER IF NOT EXISTS pantry_items_fts_au
        AFTER UPDATE ON pantry_items BEGIN
          INSERT INTO $ftsTableName($ftsTableName, rowid, name, brand, match_keywords, search_text)
          VALUES ('delete', old.rowid, old.name, old.brand, old.match_keywords, old.search_text);
          INSERT INTO $ftsTableName(rowid, name, brand, match_keywords, search_text)
          VALUES (new.rowid, new.name, new.brand, new.match_keywords, new.search_text);
        END;''');

      if (wasMissing) {
        await db.execute("INSERT INTO $ftsTableName($ftsTableName) VALUES('rebuild');");
      }

      _setAvailability(db, true);
      return true;
    } catch (e) {
      debugPrint('Warning: SQLite FTS5 unavailable, using LIKE fallback: $e');
      _setAvailability(db, false);
      return false;
    }
  }

  /// Returns cached FTS5 availability for [db], checking `sqlite_master` at most once.
  static Future<bool> isAvailable(Database db) async {
    final cached = _availability[db];
    if (cached != null) return cached;

    try {
      final rows = await db.rawQuery(
        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ? LIMIT 1;",
        [ftsTableName],
      );
      final available = rows.isNotEmpty;
      _availability[db] = available;
      return available;
    } catch (e) {
      if (isPermanentFtsError(e)) _availability[db] = false;
      return false;
    }
  }

  /// Disables FTS5 queries for [db] after a runtime query failure.
  static void markUnavailable(Database db) {
    _availability[db] = false;
  }

  static void _setAvailability(DatabaseExecutor db, bool value) {
    if (db is Database) {
      _availability[db] = value;
    }
  }

  static Future<bool> _hasRequiredPantryColumns(DatabaseExecutor db) async {
    final tableRows = await db.rawQuery(
      "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'pantry_items' LIMIT 1;",
    );
    if (tableRows.isEmpty) return false;
    final info = await db.rawQuery('PRAGMA table_info(pantry_items);');
    final cols = info.map((r) => r['name']?.toString() ?? '').toSet();
    return _requiredColumns.every(cols.contains);
  }

  static Future<bool> _hasFts5CompileOption(DatabaseExecutor db) async {
    try {
      final rows = await db.rawQuery("SELECT sqlite_compileoption_used('ENABLE_FTS5');");
      if (rows.isNotEmpty && rows.first.values.isNotEmpty) {
        final val = rows.first.values.first;
        return val == 1 || val?.toString().trim() == '1';
      }
    } catch (_) {}
    try {
      final rows = await db.rawQuery('PRAGMA compile_options;');
      if (rows.isEmpty) return true;
      return rows.any(
        (row) => row.values.any(
          (val) => (val?.toString().toUpperCase() ?? '').contains('FTS5'),
        ),
      );
    } catch (_) {
      return true;
    }
  }
}
