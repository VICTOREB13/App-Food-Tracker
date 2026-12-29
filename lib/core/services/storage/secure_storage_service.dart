import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/models/storage_mode.dart';
import 'package:food_tracker/core/services/storage/secure_storage_keys.dart';

/// Storage facade keeping API keys strictly inside encrypted Keystore/Keychain,
/// moving non-secret preferences to [SharedPreferences] with lazy one-time migration,
/// and deduplicating reads via an in-memory cache with generation-guarded invalidation.
class SecureStorageService {
  static SecureStorageService _instance = SecureStorageService._();
  static SecureStorageService get instance => _instance;

  final FlutterSecureStorage _storage;
  final Duration _timeout;
  final Future<SharedPreferences> Function() _prefsProvider;

  final Map<String, String?> _memoryCache = {};
  final Map<String, Future<String?>> _inFlightReads = {};
  int _cacheGeneration = 0;

  SecureStorageService._([
    FlutterSecureStorage? storage,
    Duration? timeout,
    Future<SharedPreferences> Function()? prefsProvider,
  ])  : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(resetOnError: true),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            ),
        _timeout = timeout ?? const Duration(seconds: 2),
        _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  @visibleForTesting
  static void setMockInstance(SecureStorageService mockService) => _instance = mockService;

  @visibleForTesting
  static void resetInstance() => _instance = SecureStorageService._();

  @visibleForTesting
  factory SecureStorageService.withStorage(
    FlutterSecureStorage storage, {
    Duration timeout = const Duration(seconds: 2),
    Future<SharedPreferences> Function()? prefsProvider,
  }) => SecureStorageService._(storage, timeout, prefsProvider);

  // --- Generic cached KV operations (delegated from EncryptedStorageAdapter) ---
  Future<String?> readRaw(String key) => _safeRead(key);
  Future<void> writeRaw(String key, String value) => _safeWrite(key, value);
  Future<void> deleteRaw(String key) => _safeDelete(key);

  Future<bool> containsKeyRaw(String key) async {
    if (_memoryCache.containsKey(key)) return _memoryCache[key] != null;
    return (await _safeRead(key)) != null;
  }

  Future<String?> _safeRead(String key) async {
    if (_memoryCache.containsKey(key)) return _memoryCache[key];
    final existing = _inFlightReads[key];
    if (existing != null) return existing;

    final gen = _cacheGeneration;
    late final Future<String?> future;
    future = () async {
      var failed = false;
      String? value;
      try {
        value = await _storage.read(key: key).timeout(_timeout, onTimeout: () {
          failed = true;
          return null;
        });
      } catch (e) {
        failed = true;
        debugPrint('SecureStorageService: error reading $key: $e');
        value = null;
      } finally {
        if (identical(_inFlightReads[key], future)) _inFlightReads.remove(key);
      }
      if (!failed && gen == _cacheGeneration) _memoryCache[key] = value;
      return value;
    }();
    _inFlightReads[key] = future;
    return future;
  }

  Future<void> _safeWrite(String key, String value) async {
    final gen = ++_cacheGeneration;
    _inFlightReads.remove(key);
    try {
      await _storage.write(key: key, value: value).timeout(_timeout);
      if (gen == _cacheGeneration) _memoryCache[key] = value;
    } catch (e) {
      debugPrint('SecureStorageService: error writing $key: $e');
    }
  }

  Future<void> _safeDelete(String key) async {
    final gen = ++_cacheGeneration;
    _inFlightReads.remove(key);
    try {
      await _storage.delete(key: key).timeout(_timeout);
      if (gen == _cacheGeneration) _memoryCache[key] = null;
    } catch (e) {
      debugPrint('SecureStorageService: error deleting $key: $e');
    }
  }

  /// Clears all secrets, migrated SharedPreferences entries, and cached values.
  Future<void> deleteAll() async {
    _cacheGeneration++;
    _memoryCache.clear();
    _inFlightReads.clear();
    try {
      await _storage.deleteAll().timeout(_timeout);
    } catch (e) {
      debugPrint('SecureStorageService: error deleting all: $e');
    }
    try {
      final prefs = await _prefsProvider();
      for (final key in SecureStorageKeys.prefKeys) {
        await prefs.remove(key);
      }
    } catch (e) {
      debugPrint('SecureStorageService: error clearing prefs: $e');
    }
  }

  @visibleForTesting
  void clearMemoryCache() {
    _cacheGeneration++;
    _memoryCache.clear();
    _inFlightReads.clear();
  }

  Future<String?> _readPref(String key, {String? fallbackPrefKey}) async {
    if (_memoryCache.containsKey(key)) return _memoryCache[key];
    final existing = _inFlightReads[key];
    if (existing != null) return existing;

    final gen = _cacheGeneration;
    late final Future<String?> future;
    future = () async {
      String? value;
      var prefsAvailable = false;
      var foundInPrefs = false;
      try {
        try {
          final prefs = await _prefsProvider();
          prefsAvailable = true;
          if (prefs.containsKey(key)) {
            value = prefs.getString(key);
            foundInPrefs = true;
          } else if (fallbackPrefKey != null && prefs.containsKey(fallbackPrefKey)) {
            value = prefs.getString(fallbackPrefKey);
            foundInPrefs = value != null;
          }
        } catch (e) {
          debugPrint('SecureStorageService: prefs read error for $key: $e');
        }

        if (!foundInPrefs) {
          final legacy = await _readLegacySecretWithoutCaching(key);
          if (legacy != null) {
            value = legacy;
            if (prefsAvailable) {
              try {
                final prefs = await _prefsProvider();
                if (await prefs.setString(key, legacy)) {
                  try { await _storage.delete(key: key).timeout(_timeout); } catch (_) {}
                }
              } catch (_) {}
            }
          }
        }
      } finally {
        if (identical(_inFlightReads[key], future)) _inFlightReads.remove(key);
      }
      if (prefsAvailable && gen == _cacheGeneration) _memoryCache[key] = value;
      return value;
    }();
    _inFlightReads[key] = future;
    return future;
  }

  Future<String?> _readLegacySecretWithoutCaching(String key) async {
    try {
      return await _storage.read(key: key).timeout(_timeout, onTimeout: () => null);
    } catch (e) {
      debugPrint('SecureStorageService: legacy read error for $key: $e');
      return null;
    }
  }

  Future<void> _writePref(String key, String value, {String? mirrorPrefKey}) async {
    final gen = ++_cacheGeneration;
    _inFlightReads.remove(key);
    try {
      final prefs = await _prefsProvider();
      await prefs.setString(key, value);
      if (mirrorPrefKey != null) await prefs.setString(mirrorPrefKey, value);
      if (gen == _cacheGeneration) _memoryCache[key] = value;
    } catch (e) {
      debugPrint('SecureStorageService: prefs write error for $key: $e');
    }
  }

  Future<void> _deletePref(String key, {String? mirrorPrefKey}) async {
    final gen = ++_cacheGeneration;
    _inFlightReads.remove(key);
    try {
      final prefs = await _prefsProvider();
      await prefs.remove(key);
      if (mirrorPrefKey != null) await prefs.remove(mirrorPrefKey);
      if (gen == _cacheGeneration) _memoryCache[key] = null;
    } catch (e) {
      debugPrint('SecureStorageService: prefs delete error for $key: $e');
    }
    try { await _storage.delete(key: key).timeout(_timeout); } catch (_) {}
  }

  // --- Active AI Inference Provider (Non-secret pref) ---
  Future<AiInferenceProvider> getAiInferenceProvider() async =>
      AiInferenceProvider.fromString(await _readPref(SecureStorageKeys.aiInferenceProvider));
  Future<void> setAiInferenceProvider(AiInferenceProvider provider) =>
      _writePref(SecureStorageKeys.aiInferenceProvider, provider.storageValue);

  // --- API Keys (Secrets strictly in Keystore) ---
  Future<String?> getApiKeyForProvider(AiInferenceProvider provider) =>
      provider == AiInferenceProvider.gemini ? getGeminiApiKey() : _safeRead(provider.apiKeyStorageKey);
  Future<void> setApiKeyForProvider(AiInferenceProvider provider, String apiKey) =>
      provider == AiInferenceProvider.gemini ? setGeminiApiKey(apiKey) : _safeWrite(provider.apiKeyStorageKey, apiKey.trim());
  Future<void> deleteApiKeyForProvider(AiInferenceProvider provider) =>
      provider == AiInferenceProvider.gemini ? deleteGeminiApiKey() : _safeDelete(provider.apiKeyStorageKey);

  Future<String?> getGeminiApiKey() => _safeRead(SecureStorageKeys.geminiApiKey);
  Future<void> setGeminiApiKey(String apiKey) => _safeWrite(SecureStorageKeys.geminiApiKey, apiKey.trim());
  Future<void> deleteGeminiApiKey() => _safeDelete(SecureStorageKeys.geminiApiKey);

  Future<String?> getUsdaApiKey() => _safeRead(SecureStorageKeys.usdaApiKey);
  Future<void> setUsdaApiKey(String key) => _safeWrite(SecureStorageKeys.usdaApiKey, key.trim());
  Future<void> deleteUsdaApiKey() => _safeDelete(SecureStorageKeys.usdaApiKey);

  // --- Selected Model, Thinking Level & Max Output Tokens (Non-secret prefs) ---
  Future<String?> getModelForProvider(AiInferenceProvider provider) =>
      provider == AiInferenceProvider.gemini ? getSelectedGeminiModel() : _readPref(provider.modelStorageKey);
  Future<void> setModelForProvider(AiInferenceProvider provider, String model) =>
      provider == AiInferenceProvider.gemini ? setSelectedGeminiModel(model) : _writePref(provider.modelStorageKey, model.trim());
  Future<void> deleteModelForProvider(AiInferenceProvider provider) =>
      provider == AiInferenceProvider.gemini ? deleteSelectedGeminiModel() : _deletePref(provider.modelStorageKey);

  Future<String?> getSelectedGeminiModel() => _readPref(SecureStorageKeys.geminiSelectedModel);
  Future<void> setSelectedGeminiModel(String model) => _writePref(SecureStorageKeys.geminiSelectedModel, model.trim());
  Future<void> deleteSelectedGeminiModel() => _deletePref(SecureStorageKeys.geminiSelectedModel);

  Future<String?> getThinkingLevel() => _readPref(SecureStorageKeys.geminiThinkingLevel);
  Future<void> setThinkingLevel(String level) => _writePref(SecureStorageKeys.geminiThinkingLevel, level.trim());

  Future<int?> getMaxOutputTokens() async {
    final str = await _readPref(SecureStorageKeys.geminiMaxOutputTokens);
    return str != null ? int.tryParse(str) : null;
  }
  Future<void> setMaxOutputTokens(int tokens) => _writePref(SecureStorageKeys.geminiMaxOutputTokens, tokens.toString());

  // --- Onboarding, Master Prompt, Daily Goals & Storage Mode (Non-secret prefs) ---
  Future<bool> hasCompletedOnboarding() async => (await _readPref(SecureStorageKeys.hasCompletedOnboarding)) == 'true';
  Future<void> setCompletedOnboarding(bool completed) => _writePref(SecureStorageKeys.hasCompletedOnboarding, completed.toString());
  Future<void> resetCompletedOnboarding() => _deletePref(SecureStorageKeys.hasCompletedOnboarding);

  Future<String?> getMasterPrompt() => _readPref(SecureStorageKeys.masterPrompt);
  Future<void> setMasterPrompt(String prompt) => _writePref(SecureStorageKeys.masterPrompt, prompt.trim());
  Future<void> deleteMasterPrompt() => _deletePref(SecureStorageKeys.masterPrompt);

  Future<DailyGoals> getDailyGoals() async {
    try {
      final raw = await _readPref(SecureStorageKeys.dailyGoals);
      if (raw != null && raw.isNotEmpty) {
        final decoded = json.decode(raw);
        if (decoded is Map<String, dynamic>) return DailyGoals.fromJson(decoded);
      }
    } catch (_) {}
    return const DailyGoals();
  }
  Future<void> setDailyGoals(DailyGoals goals) => _writePref(SecureStorageKeys.dailyGoals, json.encode(goals.toJson()));

  Future<StorageMode> getStorageMode() async =>
      StorageMode.fromString(await _readPref(SecureStorageKeys.storageMode, fallbackPrefKey: SecureStorageKeys.storageModeCache));
  Future<void> setStorageMode(StorageMode mode) =>
      _writePref(SecureStorageKeys.storageMode, mode.name, mirrorPrefKey: SecureStorageKeys.storageModeCache);
}
