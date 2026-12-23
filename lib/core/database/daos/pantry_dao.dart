import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/errors/failures.dart';
import 'package:food_tracker/core/errors/result.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

/// Data Access Object for pantry catalog and favorites.
class PantryDao implements IPantryDao {
  final Future<Database> Function() _getDatabase;

  PantryDao(this._getDatabase);

  @override
  Future<int> insertPantryItem(PantryItem item) async {
    final db = await _getDatabase();
    return await db.insert(
      'pantry_items',
      item.toSqliteMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<int> updatePantryItem(PantryItem item) async {
    final db = await _getDatabase();
    return await db.update(
      'pantry_items',
      item.toSqliteMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  @override
  Future<int> deletePantryItem(String id) async {
    final db = await _getDatabase();
    return await db.delete('pantry_items', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<List<PantryItem>> getPantryItems({
    String? query,
    String? category,
    bool? onlyFavorites,
  }) async {
    final db = await _getDatabase();
    final whereClauses = <String>[];
    final whereArgs = <dynamic>[];

    if (query != null && query.trim().isNotEmpty) {
      final escaped = query
          .trim()
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      whereClauses.add(r"(name LIKE ? ESCAPE '\' OR brand LIKE ? ESCAPE '\')");
      whereArgs.add('%$escaped%');
      whereArgs.add('%$escaped%');
    }

    if (category != null && category.trim().isNotEmpty) {
      whereClauses.add('category = ?');
      whereArgs.add(category.trim());
    }

    if (onlyFavorites == true) {
      whereClauses.add('is_favorite = 1');
    }

    final whereString = whereClauses.isEmpty ? null : whereClauses.join(' AND ');
    final results = await db.query(
      'pantry_items',
      where: whereString,
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: 'is_favorite DESC, name ASC',
    );

    return results.map((p) => PantryItem.fromSqliteMap(p)).toList();
  }

  @override
  Future<String> getPantryPromptContext() async {
    final db = await _getDatabase();
    final cols = await DatabaseSchema.getTableColumns(db, db, 'pantry_items');
    final orderParts = <String>[
      if (cols.contains('is_verified_by_user')) 'is_verified_by_user DESC',
      if (cols.contains('is_favorite')) 'is_favorite DESC',
      'name COLLATE NOCASE ASC',
      'id ASC',
    ];
    final rows = await db.query(
      'pantry_items',
      orderBy: orderParts.join(', '),
      limit: 40,
    );
    if (rows.isEmpty) return '';
    final items = rows.map((p) => PantryItem.fromSqliteMap(p)).toList();

    final summaries = items.map((item) {
      final brandPrefix = (item.brand != null && item.brand!.trim().isNotEmpty)
          ? '${item.brand!.trim()} - '
          : '';
      final portion = '${item.servingSize.toStringAsFixed(0)}${item.servingUnit}';
      final micros = <String>[
        if (item.fiber > 0) 'Fib: ${item.fiber.toStringAsFixed(1)}g',
        if (item.sodium > 0) 'Na: ${item.sodium.toStringAsFixed(0)}mg',
        if (item.sugar > 0) 'Az: ${item.sugar.toStringAsFixed(1)}g',
      ];
      final microStr = micros.isNotEmpty ? ', ${micros.join(', ')}' : '';
      final keywords = (item.matchKeywords != null && item.matchKeywords!.trim().isNotEmpty)
          ? ' | ${item.matchKeywords!.trim()}'
          : '';
      return '$brandPrefix${item.name} (${item.calories.toStringAsFixed(0)} kcal/$portion, P: ${item.protein.toStringAsFixed(1)}g, C: ${item.carbs.toStringAsFixed(1)}g, F: ${item.fat.toStringAsFixed(1)}g$microStr$keywords)';
    }).join('; ');

    return 'Despensa del usuario: $summaries';
  }

  // ==========================================
  // FUNCTIONAL RESULT APIS
  // ==========================================

  @override
  Future<Result<int, DatabaseFailure>> insertPantryItemResult(PantryItem item) async {
    try {
      final id = await insertPantryItem(item);
      return Result.ok(id);
    } catch (e, stack) {
      return Result.err(
        DatabaseFailure(
          message: 'Error al persistir artículo de despensa: $e',
          cause: e,
          stackTrace: stack,
        ),
      );
    }
  }

  @override
  Future<Result<List<PantryItem>, DatabaseFailure>> getPantryItemsResult({
    String? query,
    String? category,
    bool? onlyFavorites,
  }) async {
    try {
      final items = await getPantryItems(
        query: query,
        category: category,
        onlyFavorites: onlyFavorites,
      );
      return Result.ok(items);
    } catch (e, stack) {
      return Result.err(
        DatabaseFailure(
          message: 'Error al consultar despensa: $e',
          cause: e,
          stackTrace: stack,
        ),
      );
    }
  }
}
