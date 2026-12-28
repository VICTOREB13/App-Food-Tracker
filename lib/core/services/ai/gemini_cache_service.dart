import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

/// Model-aware Context Caching service for Gemini v1beta.
/// Preserves `systemInstruction` alongside canonical `masterPrompt + pantryContext`
/// and persists cache metadata in `SharedPreferences` across app restarts.
class GeminiCacheService {
  final GeminiRestClient _restClient;
  final SecureStorageService _secureStorage;
  final int? _configuredMinTokens;
  final Future<SharedPreferences> Function() _prefsProvider;

  static const int apiMinTokenThreshold = 32768;
  static const int gemini3MinTokenThreshold = 4096;
  static const int gemini25MinTokenThreshold = 2048;

  static const String _prefNameKey = 'gemini_ctx_cache_name';
  static const String _prefExpiresAtKey = 'gemini_ctx_cache_expires_at';
  static const String _prefSignatureKey = 'gemini_ctx_cache_signature';

  String? _activeCacheName;
  DateTime? _activeCacheExpiresAt;
  String? _activeCacheSignature;
  bool _hydrated = false;

  GeminiCacheService({
    GeminiRestClient? restClient,
    SecureStorageService? secureStorage,
    int? minTokensForCache,
    Future<SharedPreferences> Function()? prefsProvider,
  })  : _restClient = restClient ?? GeminiRestClient.instance,
        _secureStorage = secureStorage ?? SecureStorageService.instance,
        _configuredMinTokens = minTokensForCache,
        _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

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

  Future<void> _hydrateIfNeeded() async {
    if (_hydrated) return;
    _hydrated = true;
    try {
      final prefs = await _prefsProvider();
      final name = prefs.getString(_prefNameKey);
      final expIso = prefs.getString(_prefExpiresAtKey);
      final sig = prefs.getString(_prefSignatureKey);
      if (name != null && name.isNotEmpty && expIso != null && sig != null && sig.isNotEmpty) {
        final exp = DateTime.tryParse(expIso);
        if (exp != null && DateTime.now().isBefore(exp)) {
          _activeCacheName = name;
          _activeCacheExpiresAt = exp;
          _activeCacheSignature = sig;
        } else {
          await _clearPersistedMetadata();
        }
      }
    } catch (_) {}
  }

  Future<void> _persistMetadata(String name, DateTime expiresAt, String signature) async {
    try {
      final prefs = await _prefsProvider();
      await prefs.setString(_prefNameKey, name);
      await prefs.setString(_prefExpiresAtKey, expiresAt.toIso8601String());
      await prefs.setString(_prefSignatureKey, signature);
    } catch (_) {}
  }

  Future<void> _clearPersistedMetadata() async {
    try {
      final prefs = await _prefsProvider();
      await prefs.remove(_prefNameKey);
      await prefs.remove(_prefExpiresAtKey);
      await prefs.remove(_prefSignatureKey);
    } catch (_) {}
  }

  String? get activeCacheName {
    if (_activeCacheExpiresAt != null && DateTime.now().isAfter(_activeCacheExpiresAt!)) {
      _activeCacheName = null;
      _activeCacheExpiresAt = null;
      _activeCacheSignature = null;
      unawaited(_clearPersistedMetadata());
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
    await _hydrateIfNeeded();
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
        final expiresAt = DateTime.now().add(ttl);
        _activeCacheName = cacheName;
        _activeCacheExpiresAt = expiresAt;
        _activeCacheSignature = signature;
        await _persistMetadata(cacheName, expiresAt, signature);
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
    await _clearPersistedMetadata();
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
