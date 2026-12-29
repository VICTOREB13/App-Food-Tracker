import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/core/database/daos/database_schema_v8.dart';
import 'package:food_tracker/core/database/daos/pantry_fts5_helper.dart';
import 'package:food_tracker/core/utils/text_normalizer.dart';

/// Database schema definitions, DDL migrations, cached metadata, and indices.
class DatabaseSchema {
  static final Expando<Map<String, Set<String>>> _columnsCache =
      Expando<Map<String, Set<String>>>('db_table_columns_cache');

  /// Returns cached column names for [table] on [db], querying via [executor] once.
  /// Returns an empty set when the table does not exist.
  static Future<Set<String>> getTableColumns(
    Database db,
    DatabaseExecutor executor,
    String table,
  ) async {
    final cached = _columnsCache[db]?[table];
    if (cached != null) return cached;
    final rows = await executor.rawQuery('PRAGMA table_info($table);');
    final cols = Set<String>.unmodifiable(
      rows.map((r) => r['name']?.toString() ?? '').where((n) => n.isNotEmpty),
    );
    if (cols.isNotEmpty) {
      final map = _columnsCache[db] ??= <String, Set<String>>{};
      map[table] = cols;
    }
    return cols;
  }

  /// Clears cached table metadata for [db] (e.g. after running schema upgrades).
  static void invalidateTableCache(Database db) {
    _columnsCache[db] = null;
  }

  static Future<void> createAllTables(DatabaseExecutor db) async {
    await createMealsTable(db);
    await createMealItemsTable(db);
    await createMealImagesTable(db);
    await createPantryTable(db);
    await createWeightLogsTable(db);
    await createUserProfileTable(db);
    await createDishwareTable(db);
    await createMealTemplatesTable(db);
    await createFastingLogsTable(db);
    await createAnalysisQueueTable(db);
    await DatabaseSchemaV8.createV8Tables(db);
    await createIndices(db);
    await PantryFts5Helper.ensureFts5(db);
  }

  static Future<void> createMealsTable(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS meals (
      id TEXT PRIMARY KEY, name TEXT NOT NULL, meal_type TEXT NOT NULL,
      date TEXT NOT NULL, date_key TEXT, image_path TEXT, image_dhash TEXT,
      calories REAL NOT NULL, protein REAL NOT NULL, carbs REAL NOT NULL,
      fat REAL NOT NULL, fiber REAL NOT NULL DEFAULT 0.0,
      sodium REAL NOT NULL DEFAULT 0.0, sugar REAL NOT NULL DEFAULT 0.0,
      notes TEXT, ai_breakdown_json TEXT)''');
  }

  static Future<void> createMealItemsTable(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS meal_items (
      id TEXT PRIMARY KEY, meal_id TEXT NOT NULL, name TEXT NOT NULL,
      estimated_grams REAL,
      calories REAL NOT NULL, protein REAL NOT NULL, carbs REAL NOT NULL,
      fat REAL NOT NULL, fiber REAL NOT NULL DEFAULT 0.0,
      sodium REAL NOT NULL DEFAULT 0.0, sugar REAL NOT NULL DEFAULT 0.0,
      FOREIGN KEY (meal_id) REFERENCES meals (id) ON DELETE CASCADE)''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meal_items_meal_id ON meal_items(meal_id);');
  }

  static Future<void> createMealImagesTable(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS meal_images (
      id TEXT PRIMARY KEY, meal_id TEXT NOT NULL, image_path TEXT NOT NULL,
      sort_order INTEGER NOT NULL DEFAULT 0, angle_label TEXT, created_at TEXT NOT NULL,
      FOREIGN KEY (meal_id) REFERENCES meals (id) ON DELETE CASCADE)''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_meal_images_meal_order ON meal_images(meal_id, sort_order);',
    );
  }

  static Future<void> createPantryTable(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS pantry_items (
      id TEXT PRIMARY KEY, name TEXT NOT NULL, brand TEXT, category TEXT,
      calories REAL NOT NULL, protein REAL NOT NULL, carbs REAL NOT NULL, fat REAL NOT NULL,
      serving_size REAL DEFAULT 100.0, serving_unit TEXT DEFAULT 'g',
      package_weight REAL, expiration_date TEXT, stock_quantity REAL,
      fiber REAL DEFAULT 0.0, sodium REAL DEFAULT 0.0, sugar REAL DEFAULT 0.0,
      barcode TEXT, nutrition_label_image_path TEXT, is_verified_by_user INTEGER DEFAULT 0,
      match_keywords TEXT, is_favorite INTEGER NOT NULL DEFAULT 0, search_text TEXT)''');
  }

  static Future<void> createWeightLogsTable(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS weight_logs (
      id TEXT PRIMARY KEY, date TEXT NOT NULL, weight REAL NOT NULL, notes TEXT)''');
  }

  static Future<void> createUserProfileTable(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS user_profile (
      id TEXT PRIMARY KEY, name TEXT, age INTEGER NOT NULL, gender TEXT NOT NULL,
      height REAL NOT NULL, weight REAL NOT NULL, activity_level TEXT NOT NULL,
      body_goal TEXT NOT NULL, estimated_steps INTEGER NOT NULL DEFAULT 8000,
      bmr REAL NOT NULL, tdee REAL NOT NULL, target_calories REAL NOT NULL,
      target_protein REAL NOT NULL, target_carbs REAL NOT NULL, target_fat REAL NOT NULL,
      master_prompt TEXT, updated_at TEXT NOT NULL)''');
  }

  static Future<void> createDishwareTable(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS calibrated_dishware (
      id TEXT PRIMARY KEY, name TEXT NOT NULL, diameter_cm REAL NOT NULL,
      depth_cm REAL DEFAULT 0.0, shape TEXT NOT NULL DEFAULT 'circle',
      is_default INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL)''');
  }

  static Future<void> createMealTemplatesTable(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS meal_templates (
      id TEXT PRIMARY KEY, name TEXT NOT NULL, meal_type TEXT NOT NULL,
      calories REAL NOT NULL, protein REAL NOT NULL, carbs REAL NOT NULL, fat REAL NOT NULL,
      fiber REAL DEFAULT 0.0, sodium REAL DEFAULT 0.0, sugar REAL DEFAULT 0.0,
      items_json TEXT NOT NULL, created_at TEXT NOT NULL)''');
  }

  static Future<void> createFastingLogsTable(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS fasting_logs (
      id TEXT PRIMARY KEY, start_time TEXT NOT NULL, target_hours REAL NOT NULL DEFAULT 16.0,
      end_time TEXT, is_active INTEGER NOT NULL DEFAULT 1, notes TEXT)''');
  }

  static Future<void> createAnalysisQueueTable(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS analysis_queue (
      id TEXT PRIMARY KEY, image_path TEXT NOT NULL, extra_image_paths TEXT,
      meal_type TEXT NOT NULL, date TEXT NOT NULL, status TEXT NOT NULL,
      progress REAL NOT NULL DEFAULT 0.0, stage TEXT NOT NULL DEFAULT 'En cola',
      error TEXT, result_meal_id TEXT, created_at TEXT NOT NULL,
      user_context TEXT, dishware_diameter_cm REAL, dish_depth_cm REAL, dish_shape TEXT,
      force_analyze INTEGER NOT NULL DEFAULT 0, decision_result_json TEXT,
      is_partial INTEGER NOT NULL DEFAULT 0, retry_count INTEGER NOT NULL DEFAULT 0,
      error_code TEXT, updated_at TEXT)''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_analysis_queue_status_created ON analysis_queue(status, created_at);',
    );
  }

  static Future<void> createIndices(DatabaseExecutor db) async {
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meals_date ON meals(date);');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meals_date_key ON meals(date_key);');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meals_meal_type ON meals(meal_type);');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meals_image_path ON meals(image_path) WHERE image_path IS NOT NULL;');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meals_image_dhash ON meals(image_dhash) WHERE image_dhash IS NOT NULL;');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_name ON pantry_items(name COLLATE NOCASE);');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_brand ON pantry_items(brand COLLATE NOCASE);');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_category ON pantry_items(category);');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_barcode ON pantry_items(barcode);');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_favorite ON pantry_items(is_favorite);');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_search_text ON pantry_items(search_text);');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_weight_logs_date ON weight_logs(date);');
    await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_dishware_single_default ON calibrated_dishware(is_default) WHERE is_default = 1;');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_meal_templates_meal_type ON meal_templates(meal_type);');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_fasting_logs_start ON fasting_logs(start_time);');
    await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_fasting_logs_single_active ON fasting_logs(is_active) WHERE is_active = 1;');
  }

  static Future<bool> _tableExists(DatabaseExecutor db, String table) async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?;",
      [table],
    );
    return rows.isNotEmpty;
  }

  static Future<void> _safeAddColumn(DatabaseExecutor db, String table, String colDef) async {
    try {
      await db.execute('ALTER TABLE $table ADD COLUMN $colDef;');
    } catch (e) {
      if (!e.toString().toLowerCase().contains('duplicate column name')) rethrow;
    }
  }

  static Future<void> onUpgrade(Database db, int oldVersion, int newVersion) async {
    try {
      if (oldVersion < 2) {
        await createWeightLogsTable(db);
        await createUserProfileTable(db);
        await db.execute('CREATE INDEX IF NOT EXISTS idx_weight_logs_date ON weight_logs(date);');
      }
      if (oldVersion < 3) {
        await _safeAddColumn(db, 'meals', 'fiber REAL NOT NULL DEFAULT 0.0');
        await _safeAddColumn(db, 'meals', 'sodium REAL NOT NULL DEFAULT 0.0');
        await _safeAddColumn(db, 'meals', 'sugar REAL NOT NULL DEFAULT 0.0');
        await _safeAddColumn(db, 'meal_items', 'fiber REAL NOT NULL DEFAULT 0.0');
        await _safeAddColumn(db, 'meal_items', 'sodium REAL NOT NULL DEFAULT 0.0');
        await _safeAddColumn(db, 'meal_items', 'sugar REAL NOT NULL DEFAULT 0.0');
        await _safeAddColumn(db, 'pantry_items', 'serving_size REAL DEFAULT 100.0');
        await _safeAddColumn(db, 'pantry_items', 'serving_unit TEXT DEFAULT \'g\'');
        await _safeAddColumn(db, 'pantry_items', 'fiber REAL DEFAULT 0.0');
        await _safeAddColumn(db, 'pantry_items', 'sodium REAL DEFAULT 0.0');
        await _safeAddColumn(db, 'pantry_items', 'sugar REAL DEFAULT 0.0');
        await _safeAddColumn(db, 'pantry_items', 'barcode TEXT');
        await _safeAddColumn(db, 'pantry_items', 'nutrition_label_image_path TEXT');
        await _safeAddColumn(db, 'pantry_items', 'is_verified_by_user INTEGER DEFAULT 0');
        await _safeAddColumn(db, 'pantry_items', 'match_keywords TEXT');
        await createDishwareTable(db);
        await createMealTemplatesTable(db);
        await createFastingLogsTable(db);
        await db.execute('CREATE INDEX IF NOT EXISTS idx_calibrated_dishware_default ON calibrated_dishware(is_default);');
        await db.execute('CREATE INDEX IF NOT EXISTS idx_meal_templates_meal_type ON meal_templates(meal_type);');
        await db.execute('CREATE INDEX IF NOT EXISTS idx_fasting_logs_start ON fasting_logs(start_time);');
      }
      if (oldVersion < 4) {
        await _safeAddColumn(db, 'pantry_items', 'package_weight REAL');
        await _safeAddColumn(db, 'pantry_items', 'expiration_date TEXT');
        await _safeAddColumn(db, 'pantry_items', 'stock_quantity REAL');
      }
      if (oldVersion < 5) {
        if (await _tableExists(db, 'meals')) {
          await _safeAddColumn(db, 'meals', 'date_key TEXT');
          await db.execute("UPDATE meals SET date_key = substr(date, 1, 10) WHERE date_key IS NULL OR date_key = '';");
          await db.execute('CREATE INDEX IF NOT EXISTS idx_meals_date_key ON meals(date_key);');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_meals_image_path ON meals(image_path) WHERE image_path IS NOT NULL;');
        }
        await createMealImagesTable(db);
        await createAnalysisQueueTable(db);
        await _safeAddColumn(db, 'analysis_queue', 'extra_image_paths TEXT');
        await db.execute('CREATE INDEX IF NOT EXISTS idx_analysis_queue_status_created ON analysis_queue(status, created_at);');
        if (await _tableExists(db, 'pantry_items')) {
          await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_barcode ON pantry_items(barcode);');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_brand ON pantry_items(brand COLLATE NOCASE);');
        }
        if (await _tableExists(db, 'fasting_logs')) {
          await db.execute('CREATE INDEX IF NOT EXISTS idx_fasting_logs_active ON fasting_logs(is_active);');
        }
      }
      if (oldVersion < 6) {
        if (await _tableExists(db, 'pantry_items')) {
          await _safeAddColumn(db, 'pantry_items', 'search_text TEXT');
          final info = await db.rawQuery('PRAGMA table_info(pantry_items);');
          final cols = info.map((r) => r['name']?.toString() ?? '').toSet();
          final selectCols = [
            'id', 'name',
            if (cols.contains('brand')) 'brand',
            if (cols.contains('match_keywords')) 'match_keywords',
          ];
          final rows = await db.query('pantry_items', columns: selectCols, where: "search_text IS NULL OR search_text = ''");
          if (rows.isNotEmpty) {
            final batch = db.batch();
            for (final row in rows) {
              final searchText = TextNormalizer.buildPantrySearchText(
                name: row['name']?.toString() ?? '',
                brand: row['brand']?.toString(),
                matchKeywords: row['match_keywords']?.toString(),
              );
              batch.update('pantry_items', {'search_text': searchText},
                  where: 'id = ?', whereArgs: [row['id']]);
            }
            await batch.commit(noResult: true);
          }
          await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_search_text ON pantry_items(search_text);');
        }
        if (await _tableExists(db, 'fasting_logs')) {
          await db.execute('''UPDATE fasting_logs SET is_active = 0
            WHERE is_active = 1 AND id NOT IN (
              SELECT id FROM fasting_logs WHERE is_active = 1
              ORDER BY start_time DESC, id DESC LIMIT 1);''');
          await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_fasting_logs_single_active ON fasting_logs(is_active) WHERE is_active = 1;');
        }
        if (await _tableExists(db, 'calibrated_dishware')) {
          await db.execute('''UPDATE calibrated_dishware SET is_default = 0
            WHERE is_default = 1 AND id NOT IN (
              SELECT id FROM calibrated_dishware WHERE is_default = 1
              ORDER BY created_at DESC, id DESC LIMIT 1);''');
          await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_dishware_single_default ON calibrated_dishware(is_default) WHERE is_default = 1;');
        }
      }
      if (oldVersion < 7) {
        if (await _tableExists(db, 'analysis_queue')) {
          await _safeAddColumn(db, 'analysis_queue', 'user_context TEXT');
          await _safeAddColumn(db, 'analysis_queue', 'dishware_diameter_cm REAL');
          await _safeAddColumn(db, 'analysis_queue', 'dish_depth_cm REAL');
          await _safeAddColumn(db, 'analysis_queue', 'dish_shape TEXT');
          await _safeAddColumn(db, 'analysis_queue', 'force_analyze INTEGER NOT NULL DEFAULT 0');
          await _safeAddColumn(db, 'analysis_queue', 'decision_result_json TEXT');
          await _safeAddColumn(db, 'analysis_queue', 'is_partial INTEGER NOT NULL DEFAULT 0');
          await _safeAddColumn(db, 'analysis_queue', 'retry_count INTEGER NOT NULL DEFAULT 0');
          await _safeAddColumn(db, 'analysis_queue', 'error_code TEXT');
          await _safeAddColumn(db, 'analysis_queue', 'updated_at TEXT');
        } else {
          await createAnalysisQueueTable(db);
        }
      }
      if (oldVersion < 8 && newVersion >= 8) {
        await DatabaseSchemaV8.applyV8Upgrade(db);
      }
      await PantryFts5Helper.ensureFts5(db);
    } finally {
      invalidateTableCache(db);
    }
  }
}
