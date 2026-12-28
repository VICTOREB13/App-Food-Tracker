import 'package:sqflite/sqflite.dart';

/// Schema v8 tables, columns, and duplicate-index cleanup helpers.
class DatabaseSchemaV8 {
  const DatabaseSchemaV8._();

  static Future<void> createV8Tables(DatabaseExecutor db) async {
    await createBarcodeCacheTable(db);
    await createFoodCorrectionMemoryTable(db);
    await createAiCacheTable(db);
  }

  static Future<void> createBarcodeCacheTable(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS barcode_cache (
      barcode TEXT PRIMARY KEY,
      product_name TEXT,
      brand TEXT,
      category TEXT,
      calories REAL NOT NULL DEFAULT 0.0,
      protein REAL NOT NULL DEFAULT 0.0,
      carbs REAL NOT NULL DEFAULT 0.0,
      fat REAL NOT NULL DEFAULT 0.0,
      fiber REAL NOT NULL DEFAULT 0.0,
      sodium REAL NOT NULL DEFAULT 0.0,
      sugar REAL NOT NULL DEFAULT 0.0,
      serving_size REAL NOT NULL DEFAULT 100.0,
      serving_unit TEXT NOT NULL DEFAULT 'g',
      payload_json TEXT,
      source TEXT NOT NULL,
      is_not_found INTEGER NOT NULL DEFAULT 0,
      cached_at TEXT NOT NULL,
      expires_at TEXT NOT NULL)''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_barcode_cache_expires ON barcode_cache(expires_at);',
    );
  }

  static Future<void> createFoodCorrectionMemoryTable(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS food_correction_memory (
      normalized_key TEXT PRIMARY KEY,
      display_name TEXT NOT NULL,
      avg_grams REAL NOT NULL,
      m2 REAL NOT NULL DEFAULT 0.0,
      count INTEGER NOT NULL DEFAULT 1,
      kcal_per_100g REAL,
      protein_per_100g REAL,
      carbs_per_100g REAL,
      fat_per_100g REAL,
      fiber_per_100g REAL,
      sodium_per_100g REAL,
      sugar_per_100g REAL,
      updated_at TEXT NOT NULL)''');
  }

  static Future<void> createAiCacheTable(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS ai_cache (
      cache_key TEXT PRIMARY KEY,
      namespace TEXT NOT NULL,
      response_json TEXT NOT NULL,
      model_id TEXT NOT NULL,
      prompt_version TEXT NOT NULL,
      created_at TEXT NOT NULL,
      expires_at TEXT NOT NULL)''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ai_cache_expires ON ai_cache(expires_at);',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ai_cache_namespace ON ai_cache(namespace);',
    );
  }

  static Future<bool> _tableExists(DatabaseExecutor db, String table) async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?;",
      [table],
    );
    return rows.isNotEmpty;
  }

  static Future<void> _safeAddColumn(
    DatabaseExecutor db,
    String table,
    String colDef,
  ) async {
    try {
      await db.execute('ALTER TABLE $table ADD COLUMN $colDef;');
    } catch (e) {
      if (!e.toString().toLowerCase().contains('duplicate column name')) rethrow;
    }
  }

  /// Applies idempotent SQLite schema upgrade from v7 to v8.
  static Future<void> applyV8Upgrade(DatabaseExecutor db) async {
    await createV8Tables(db);

    if (await _tableExists(db, 'meal_items')) {
      await _safeAddColumn(db, 'meal_items', 'estimated_grams REAL');
    }

    if (await _tableExists(db, 'meals')) {
      await _safeAddColumn(db, 'meals', 'image_dhash TEXT');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_meals_image_dhash ON meals(image_dhash) WHERE image_dhash IS NOT NULL;',
      );
    }

    // Drop duplicate/shadowed indices kept from legacy versions.
    await db.execute('DROP INDEX IF EXISTS idx_meals_date_type;');
    await db.execute('DROP INDEX IF EXISTS idx_fasting_logs_active;');
    await db.execute('DROP INDEX IF EXISTS idx_calibrated_dishware_default;');
  }
}
