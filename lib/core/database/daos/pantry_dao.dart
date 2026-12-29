import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/daos/pantry_fts5_helper.dart';
import 'package:food_tracker/core/errors/failures.dart';
import 'package:food_tracker/core/errors/result.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/core/utils/text_normalizer.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

/// Data Access Object for pantry catalog and favorites.
class PantryDao implements IPantryDao {
  static const int defaultPromptLimit = 10;
  static const int hintPromptLimit = 40;

  final Future<Database> Function() _getDatabase;
  final bool _forceLikeFallback;

  PantryDao(this._getDatabase, {@visibleForTesting bool forceLikeFallback = false})
      : _forceLikeFallback = forceLikeFallback;

  String _escapeLike(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');

  Future<Map<String, dynamic>> _toPersistenceMap(Database db, PantryItem item) async {
    final map = Map<String, dynamic>.from(item.toSqliteMap());
    final cols = await DatabaseSchema.getTableColumns(db, db, 'pantry_items');
    if (cols.contains('search_text')) {
      map['search_text'] = TextNormalizer.buildPantrySearchText(
        name: item.name,
        brand: item.brand,
        matchKeywords: item.matchKeywords,
      );
    }
    return map;
  }

  String _buildPromptOrderBy(Set<String> cols) {
    final orderParts = <String>[
      if (cols.contains('is_verified_by_user')) 'is_verified_by_user DESC',
      if (cols.contains('is_favorite')) 'is_favorite DESC',
      'name COLLATE NOCASE ASC',
      'id ASC',
    ];
    return orderParts.join(', ');
  }

  @override
  Future<int> insertPantryItem(PantryItem item) async {
    final db = await _getDatabase();
    return await db.insert(
      'pantry_items',
      await _toPersistenceMap(db, item),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<int> updatePantryItem(PantryItem item) async {
    final db = await _getDatabase();
    return await db.update(
      'pantry_items',
      await _toPersistenceMap(db, item),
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
      final trimmed = query.trim();
      final ftsItems = await _tryQueryWithFts5(
        db,
        rawQuery: trimmed,
        category: category,
        onlyFavorites: onlyFavorites,
      );
      if (ftsItems != null) return ftsItems;

      final escaped = _escapeLike(trimmed);
      final normalized = TextNormalizer.normalize(trimmed);
      final cols = await DatabaseSchema.getTableColumns(db, db, 'pantry_items');
      if (cols.contains('search_text') && normalized.isNotEmpty) {
        final normalizedEscaped = _escapeLike(normalized);
        whereClauses.add(
          r"(search_text LIKE ? ESCAPE '\' OR name LIKE ? ESCAPE '\' OR brand LIKE ? ESCAPE '\')",
        );
        whereArgs.add('%$normalizedEscaped%');
        whereArgs.add('%$escaped%');
        whereArgs.add('%$escaped%');
      } else {
        whereClauses.add(r"(name LIKE ? ESCAPE '\' OR brand LIKE ? ESCAPE '\')");
        whereArgs.add('%$escaped%');
        whereArgs.add('%$escaped%');
      }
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

  Future<List<PantryItem>?> _tryQueryWithFts5(
    Database db, {
    required String rawQuery,
    String? category,
    bool? onlyFavorites,
  }) async {
    if (_forceLikeFallback || PantryFts5Helper.containsLikeEscapableChar(rawQuery)) {
      return null;
    }
    if (!await PantryFts5Helper.isAvailable(db)) return null;

    final ftsQuery = PantryFts5Helper.buildPrefixMatchQuery(rawQuery);
    if (ftsQuery.isEmpty) return null;

    final whereClauses = <String>['${PantryFts5Helper.ftsTableName} MATCH ?'];
    final whereArgs = <dynamic>[ftsQuery];
    if (category != null && category.trim().isNotEmpty) {
      whereClauses.add('p.category = ?');
      whereArgs.add(category.trim());
    }
    if (onlyFavorites == true) {
      whereClauses.add('p.is_favorite = 1');
    }

    try {
      final rows = await db.rawQuery(
        'SELECT p.* FROM pantry_items p '
        'INNER JOIN ${PantryFts5Helper.ftsTableName} ON p.rowid = ${PantryFts5Helper.ftsTableName}.rowid '
        'WHERE ${whereClauses.join(' AND ')} '
        'ORDER BY p.is_favorite DESC, p.name ASC',
        whereArgs,
      );
      return rows.map((p) => PantryItem.fromSqliteMap(p)).toList();
    } catch (e) {
      debugPrint('Warning: FTS5 query failed, falling back to LIKE: $e');
      if (PantryFts5Helper.isPermanentFtsError(e)) {
        PantryFts5Helper.markUnavailable(db);
      }
      return null;
    }
  }

  @override
  Future<String> getPantryPromptContext() async {
    final db = await _getDatabase();
    final cols = await DatabaseSchema.getTableColumns(db, db, 'pantry_items');
    final rows = await db.query(
      'pantry_items',
      orderBy: _buildPromptOrderBy(cols),
      limit: defaultPromptLimit,
    );
    if (rows.isEmpty) return '';
    return _formatPantryPromptContext(rows.map(PantryItem.fromSqliteMap).toList());
  }

  /// Ranks pantry items by token overlap with [contextHint] before taking top 40.
  /// Falls back to the compact top [defaultPromptLimit] list when [contextHint] is empty.
  Future<String> getRelevantPantryPromptContext({String? contextHint}) async {
    final tokens = TextNormalizer.tokenize(contextHint);
    if (tokens.isEmpty) return getPantryPromptContext();

    final db = await _getDatabase();
    final cols = await DatabaseSchema.getTableColumns(db, db, 'pantry_items');
    final rows = await db.query('pantry_items', orderBy: _buildPromptOrderBy(cols));
    if (rows.isEmpty) return '';

    final scored = <(PantryItem item, int index, int score)>[];
    for (var i = 0; i < rows.length; i++) {
      final item = PantryItem.fromSqliteMap(rows[i]);
      final haystack = TextNormalizer.buildPantrySearchText(
        name: item.name,
        brand: item.brand,
        matchKeywords: item.matchKeywords,
      );
      final itemTokens = TextNormalizer.tokenize(haystack);
      var score = 0;
      for (final token in tokens) {
        if (itemTokens.contains(token)) {
          score += 2;
        } else if (haystack.contains(token)) {
          score += 1;
        }
      }
      scored.add((item, i, score));
    }

    scored.sort((a, b) {
      final cmp = b.$3.compareTo(a.$3);
      return cmp != 0 ? cmp : a.$2.compareTo(b.$2);
    });

    return _formatPantryPromptContext(scored.take(hintPromptLimit).map((e) => e.$1).toList());
  }

  String _formatPantryPromptContext(List<PantryItem> items) {
    if (items.isEmpty) return '';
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
