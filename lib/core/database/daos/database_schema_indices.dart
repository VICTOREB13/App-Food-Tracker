import 'package:sqflite/sqflite.dart';

/// Creates canonical SQLite indices safely across full and partially upgraded schemas.
class DatabaseSchemaIndices {
  const DatabaseSchemaIndices._();

  static Future<void> createIndices(DatabaseExecutor db) async {
    final tableRows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table';",
    );
    final tables = tableRows.map((r) => r['name']?.toString() ?? '').toSet();

    Future<Set<String>> colsOf(String table) async {
      if (!tables.contains(table)) return const {};
      final rows = await db.rawQuery('PRAGMA table_info($table);');
      return rows.map((r) => r['name']?.toString() ?? '').toSet();
    }

    final mealCols = await colsOf('meals');
    if (mealCols.isNotEmpty) {
      if (mealCols.contains('date')) await db.execute('CREATE INDEX IF NOT EXISTS idx_meals_date ON meals(date);');
      if (mealCols.contains('date_key')) await db.execute('CREATE INDEX IF NOT EXISTS idx_meals_date_key ON meals(date_key);');
      if (mealCols.contains('meal_type')) await db.execute('CREATE INDEX IF NOT EXISTS idx_meals_meal_type ON meals(meal_type);');
      if (mealCols.contains('image_path')) {
        await db.execute('CREATE INDEX IF NOT EXISTS idx_meals_image_path ON meals(image_path) WHERE image_path IS NOT NULL;');
      }
      if (mealCols.contains('image_dhash')) {
        await db.execute('CREATE INDEX IF NOT EXISTS idx_meals_image_dhash ON meals(image_dhash) WHERE image_dhash IS NOT NULL;');
      }
    }

    final pantryCols = await colsOf('pantry_items');
    if (pantryCols.isNotEmpty) {
      if (pantryCols.contains('name')) await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_name ON pantry_items(name COLLATE NOCASE);');
      if (pantryCols.contains('brand')) await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_brand ON pantry_items(brand COLLATE NOCASE);');
      if (pantryCols.contains('category')) await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_category ON pantry_items(category);');
      if (pantryCols.contains('barcode')) await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_barcode ON pantry_items(barcode);');
      if (pantryCols.contains('is_favorite')) await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_favorite ON pantry_items(is_favorite);');
      if (pantryCols.contains('search_text')) await db.execute('CREATE INDEX IF NOT EXISTS idx_pantry_search_text ON pantry_items(search_text);');
    }

    final weightCols = await colsOf('weight_logs');
    if (weightCols.contains('date')) {
      await db.execute('CREATE INDEX IF NOT EXISTS idx_weight_logs_date ON weight_logs(date);');
    }

    final dishwareCols = await colsOf('calibrated_dishware');
    if (dishwareCols.contains('is_default')) {
      await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_dishware_single_default ON calibrated_dishware(is_default) WHERE is_default = 1;');
    }

    final templateCols = await colsOf('meal_templates');
    if (templateCols.contains('meal_type')) {
      await db.execute('CREATE INDEX IF NOT EXISTS idx_meal_templates_meal_type ON meal_templates(meal_type);');
    }

    final fastingCols = await colsOf('fasting_logs');
    if (fastingCols.contains('start_time')) {
      await db.execute('CREATE INDEX IF NOT EXISTS idx_fasting_logs_start ON fasting_logs(start_time);');
    }
    if (fastingCols.contains('is_active')) {
      await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_fasting_logs_single_active ON fasting_logs(is_active) WHERE is_active = 1;');
    }
  }
}
