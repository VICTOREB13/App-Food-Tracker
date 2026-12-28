import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/database/daos/ai_cache_dao.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';

/// Fail-safe persistent SQLite L2 facade over [AiCacheDao] (`ai_cache` table).
/// Any database error degrades cleanly to a cache miss and never crashes inference.
class AiPersistentCache {
  final AiCacheDao? _daoOverride;

  static AiPersistentCache? _mockInstance;
  static final AiPersistentCache _defaultInstance = AiPersistentCache();

  static AiPersistentCache get instance => _mockInstance ?? _defaultInstance;

  @visibleForTesting
  static void setMockInstance(AiPersistentCache? mock) => _mockInstance = mock;

  AiPersistentCache({AiCacheDao? dao}) : _daoOverride = dao;

  static const Duration decisionGateTtl = Duration(hours: 24);
  static const Duration mealPhotoTtl = Duration(hours: 24);
  static const Duration speechMealTtl = Duration(days: 7);
  static const Duration mealTextTtl = Duration(days: 7);
  static const Duration substitutionTtl = Duration(days: 7);
  static const Duration nutritionLabelTtl = Duration(days: 14);
  static const Duration modelsCatalogTtl = Duration(hours: 24);

  AiCacheDao get _dao => _daoOverride ?? DatabaseService.instance.aiCacheDao;

  /// Builds a collision-resistant length-prefixed SHA-256 key under [namespace].
  static String buildHashKey(String namespace, Iterable<String> parts) {
    final ns = namespace.trim().toLowerCase();
    final canonical = parts.map((p) => '${p.length}:$p').join('|');
    return '$ns:${sha256String(canonical)}';
  }

  /// Returns the cached raw JSON string for [cacheKey] when unexpired, else `null`.
  Future<String?> getString(String cacheKey, {DateTime? now}) async {
    try {
      final entry = await _dao.get(cacheKey, now: now);
      if (entry == null || entry.responseJson.isEmpty) return null;
      return entry.responseJson;
    } catch (e) {
      debugPrint('AiPersistentCache: read miss for $cacheKey ($e)');
      return null;
    }
  }

  /// Returns the decoded cached JSON object for [cacheKey] when unexpired, else `null`.
  Future<Object?> getJson(String cacheKey, {DateTime? now}) async {
    final raw = await getString(cacheKey, now: now);
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } catch (e) {
      debugPrint('AiPersistentCache: corrupt JSON for $cacheKey ($e)');
      return null;
    }
  }

  /// Stores a raw JSON string in `ai_cache`, silently ignoring DB errors.
  Future<void> putString({
    required String cacheKey,
    required String namespace,
    required String responseJson,
    required String modelId,
    String promptVersion = 'v1',
    required Duration ttl,
    DateTime? now,
  }) async {
    if (responseJson.isEmpty || ttl <= Duration.zero) return;
    try {
      await _dao.put(
        cacheKey: cacheKey,
        namespace: namespace,
        responseJson: responseJson,
        modelId: modelId,
        promptVersion: promptVersion,
        ttl: ttl,
        now: now,
      );
    } catch (e) {
      debugPrint('AiPersistentCache: write skipped for $cacheKey ($e)');
    }
  }

  /// Encodes and stores [value] in `ai_cache`, silently ignoring DB/encoding errors.
  Future<void> putJson({
    required String cacheKey,
    required String namespace,
    required Object value,
    required String modelId,
    String promptVersion = 'v1',
    required Duration ttl,
    DateTime? now,
  }) async {
    try {
      await putString(
        cacheKey: cacheKey,
        namespace: namespace,
        responseJson: jsonEncode(value),
        modelId: modelId,
        promptVersion: promptVersion,
        ttl: ttl,
        now: now,
      );
    } catch (e) {
      debugPrint('AiPersistentCache: encode skipped for $cacheKey ($e)');
    }
  }

  /// Removes expired rows safely and returns deleted count (0 on error).
  Future<int> pruneExpired({DateTime? now}) async {
    try {
      return await _dao.pruneExpired(now: now);
    } catch (_) {
      return 0;
    }
  }
}
