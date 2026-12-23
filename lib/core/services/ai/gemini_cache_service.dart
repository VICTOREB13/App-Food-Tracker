import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

/// Model-aware Context Caching service for Gemini v1beta.
/// Preserves `systemInstruction` alongside canonical `masterPrompt + pantryContext`
/// so explicit caching never drops clinical rules. Falls back inline below threshold.
class GeminiCacheService {
  final GeminiRestClient _restClient;
  final SecureStorageService _secureStorage;
  final int? _configuredMinTokens;

  static const int apiMinTokenThreshold = 32768;
  static const int gemini3MinTokenThreshold = 4096;
  static const int gemini25MinTokenThreshold = 2048;

  String? _activeCacheName;
  DateTime? _activeCacheExpiresAt;
  String? _activeCacheSignature;

  GeminiCacheService({
    GeminiRestClient? restClient, SecureStorageService? secureStorage, int? minTokensForCache,
  })  : _restClient = restClient ?? GeminiRestClient.instance,
        _secureStorage = secureStorage ?? SecureStorageService.instance,
        _configuredMinTokens = minTokensForCache;

  static final GeminiCacheService instance = GeminiCacheService();

  int get minTokensForCache => _configuredMinTokens ?? apiMinTokenThreshold;

  /// Resolves the minimum context caching token threshold for [model].
  static int resolveMinTokenThreshold(String model) {
    final lower = GeminiRestClient.normalizeModelId(model).toLowerCase();
    if (lower.startsWith('gemini-3') || lower.startsWith('gemini-4')) return gemini3MinTokenThreshold;
    if (lower.startsWith('gemini-2.5')) return gemini25MinTokenThreshold;
    return apiMinTokenThreshold;
  }

  int effectiveMinTokensFor(String model) => _configuredMinTokens ?? resolveMinTokenThreshold(model);

  /// Normalizes line endings and surrounding whitespace for stable cache signatures.
  static String canonicalizeContext(String? raw) => (raw ?? '').replaceAll('\r\n', '\n').trim();

  String? get activeCacheName {
    if (_activeCacheExpiresAt != null && DateTime.now().isAfter(_activeCacheExpiresAt!)) {
      _activeCacheName = null;
      _activeCacheExpiresAt = null;
      _activeCacheSignature = null;
    }
    return _activeCacheName;
  }

  /// Fast token approximation heuristic (~3.8 characters per token).
  static int estimateTokenCount(String text) => text.isEmpty ? 0 : (text.length / 3.8).ceil();

  bool shouldCache(String combinedContext, {String? model}) {
    final threshold = model != null ? effectiveMinTokensFor(model) : minTokensForCache;
    return estimateTokenCount(canonicalizeContext(combinedContext)) >= threshold;
  }

  /// Retrieves an existing active cachedContent or creates a new one if threshold is met.
  /// Returns null when below threshold or when caching fails, triggering inline fallback.
  Future<String?> getOrCreateCachedContext({
    required String model, required String masterPrompt, String? pantryContext,
    String? systemInstruction, String language = 'es', Duration ttl = const Duration(minutes: 60),
  }) async {
    final cleanModel = GeminiRestClient.normalizeModelId(model);
    final canonicalSystem = canonicalizeContext(systemInstruction);
    final canonicalMaster = canonicalizeContext(masterPrompt);
    final canonicalPantry = canonicalizeContext(pantryContext);
    final combinedContext = [
      if (canonicalMaster.isNotEmpty) canonicalMaster,
      if (canonicalPantry.isNotEmpty) canonicalPantry,
    ].join('\n');
    // Gemini REST cachedContents.create requires non-empty contents.
    if (combinedContext.isEmpty) return null;
    final estimableText = [
      if (canonicalSystem.isNotEmpty) canonicalSystem,
      combinedContext,
    ].join('\n');

    final threshold = effectiveMinTokensFor(cleanModel);
    final estimatedTokens = estimateTokenCount(estimableText);
    if (estimatedTokens < threshold) {
      debugPrint('GeminiCacheService: $estimatedTokens tokens < $threshold minimum for $cleanModel. Inline fallback.');
      return null;
    }

    final signature = sha256String('$cleanModel|${language.trim().toLowerCase()}|$canonicalSystem|$combinedContext');
    final currentActive = activeCacheName;
    if (currentActive != null && _activeCacheSignature == signature) return currentActive;

    final apiKey = await _secureStorage.getGeminiApiKey();
    if (apiKey == null || apiKey.trim().isEmpty) return null;

    try {
      final payload = <String, dynamic>{
        'model': 'models/$cleanModel',
        'ttl': '${ttl.inSeconds}s',
        if (canonicalSystem.isNotEmpty) 'systemInstruction': {'parts': [{'text': canonicalSystem}]},
        if (combinedContext.isNotEmpty)
          'contents': [{'role': 'user', 'parts': [{'text': combinedContext}]}],
      };
      final response = await _restClient.createCachedContent(apiKey: apiKey.trim(), body: payload);
      final cacheName = response['name'] as String?;
      if (cacheName != null && cacheName.isNotEmpty) {
        final previousCache = _activeCacheName;
        _activeCacheName = cacheName;
        _activeCacheExpiresAt = DateTime.now().add(ttl);
        _activeCacheSignature = signature;
        debugPrint('GeminiCacheService: Created cached content $cacheName for $cleanModel');
        if (previousCache != null && previousCache != cacheName) {
          unawaited(_safeDeleteCache(apiKey.trim(), previousCache));
        }
        return cacheName;
      }
    } catch (e) {
      debugPrint('GeminiCacheService: Failed to create cachedContent ($e), falling back inline');
    }
    return null;
  }

  /// Invalidates and removes the current active cache remote resource.
  Future<void> purgeActiveCache() async {
    final name = _activeCacheName;
    _activeCacheName = null;
    _activeCacheExpiresAt = null;
    _activeCacheSignature = null;
    if (name == null) return;
    final apiKey = await _secureStorage.getGeminiApiKey();
    if (apiKey != null && apiKey.trim().isNotEmpty) {
      await _safeDeleteCache(apiKey.trim(), name);
    }
  }

  Future<void> _safeDeleteCache(String apiKey, String name) async {
    try {
      await _restClient.deleteCachedContent(apiKey: apiKey, name: name);
    } catch (e) {
      debugPrint('GeminiCacheService: Error deleting cache ($e)');
    }
  }
}
