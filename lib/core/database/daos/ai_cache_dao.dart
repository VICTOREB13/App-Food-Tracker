import 'package:sqflite/sqflite.dart';

/// Persisted entry from the `ai_cache` SQLite table.
class AiCacheEntry {
  final String cacheKey;
  final String namespace;
  final String responseJson;
  final String modelId;
  final String promptVersion;
  final DateTime createdAt;
  final DateTime expiresAt;

  const AiCacheEntry({
    required this.cacheKey,
    required this.namespace,
    required this.responseJson,
    required this.modelId,
    required this.promptVersion,
    required this.createdAt,
    required this.expiresAt,
  });

  bool isExpiredAt(DateTime now) => !now.isBefore(expiresAt);
}

/// Data Access Object for persistent SQLite AI response caching (`ai_cache`).
class AiCacheDao {
  final Future<Database> Function() _getDatabase;

  AiCacheDao(this._getDatabase);

  /// Returns an unexpired entry for [cacheKey], or `null` when missing/expired.
  Future<AiCacheEntry?> get(String cacheKey, {DateTime? now}) async {
    final key = cacheKey.trim();
    if (key.isEmpty) return null;
    final db = await _getDatabase();
    final rows = await db.query(
      'ai_cache',
      where: 'cache_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final row = rows.first;
    final clock = (now ?? DateTime.now()).toUtc();
    final expiresAt = DateTime.tryParse(row['expires_at']?.toString() ?? '')?.toUtc();
    final createdAt = DateTime.tryParse(row['created_at']?.toString() ?? '')?.toUtc() ?? clock;
    if (expiresAt == null || !clock.isBefore(expiresAt)) {
      return null;
    }

    return AiCacheEntry(
      cacheKey: key,
      namespace: row['namespace']?.toString() ?? 'default',
      responseJson: row['response_json']?.toString() ?? '',
      modelId: row['model_id']?.toString() ?? '',
      promptVersion: row['prompt_version']?.toString() ?? '',
      createdAt: createdAt,
      expiresAt: expiresAt,
    );
  }

  /// Inserts or replaces a cached AI response entry with explicit [ttl].
  Future<void> put({
    required String cacheKey,
    required String namespace,
    required String responseJson,
    required String modelId,
    required String promptVersion,
    required Duration ttl,
    DateTime? now,
  }) async {
    final key = cacheKey.trim();
    if (key.isEmpty || ttl <= Duration.zero) return;
    final clock = (now ?? DateTime.now()).toUtc();
    final expires = clock.add(ttl);
    final db = await _getDatabase();
    await db.insert(
      'ai_cache',
      {
        'cache_key': key,
        'namespace': namespace.trim().isEmpty ? 'default' : namespace.trim(),
        'response_json': responseJson,
        'model_id': modelId,
        'prompt_version': promptVersion,
        'created_at': clock.toIso8601String(),
        'expires_at': expires.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Removes all expired rows from `ai_cache` and returns the deleted count.
  Future<int> pruneExpired({DateTime? now}) async {
    final db = await _getDatabase();
    final cutoff = (now ?? DateTime.now()).toUtc().toIso8601String();
    return db.delete('ai_cache', where: 'expires_at <= ?', whereArgs: [cutoff]);
  }

  /// Deletes all entries belonging to [namespace].
  Future<int> invalidateNamespace(String namespace) async {
    final db = await _getDatabase();
    return db.delete('ai_cache', where: 'namespace = ?', whereArgs: [namespace.trim()]);
  }

  /// Clears all entries in `ai_cache`.
  Future<int> clear() async {
    final db = await _getDatabase();
    return db.delete('ai_cache');
  }
}
