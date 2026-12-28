import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/models/storage_mode.dart';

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
  static void setMockInstance(SecureStorageService mockService) {
    _instance = mockService;
  }

  @visibleForTesting
  static void resetInstance() {
    _instance = SecureStorageService._();
  }

  @visibleForTesting
  factory SecureStorageService.withStorage(
    FlutterSecureStorage storage, {
    Duration timeout = const Duration(seconds: 2),
    Future<SharedPreferences> Function()? prefsProvider,
  }) => SecureStorageService._(storage, timeout, prefsProvider);

  // Secret keys (strictly inside FlutterSecureStorage)
  static const String _geminiApiKeyKey = 'gemini_api_key';
  static const String _usdaApiKeyKey = 'usda_api_key';

  // Non-secret preference keys (SharedPreferences + lazy migration from Keystore)
  static const String _aiInferenceProviderKey = 'ai_inference_provider';
  static const String _geminiSelectedModelKey = 'gemini_selected_model';
  static const String _geminiThinkingLevelKey = 'gemini_thinking_level';
  static const String _geminiMaxOutputTokensKey = 'gemini_max_output_tokens';
  static const String _hasCompletedOnboardingKey = 'has_completed_onboarding';
  static const String _masterPromptKey = 'user_master_prompt';
  static const String _dailyGoalsKey = 'daily_goals_json';
  static const String _storageModeKey = 'storage_mode';
  static const String _storageModeCacheKey = 'storage_mode_cache';

  Future<String?> _safeRead(String key) async {
    if (_memoryCache.containsKey(key)) return _memoryCache[key];
    final existing = _inFlightReads[key];
    if (existing != null) return existing;

    final gen = _cacheGeneration;
    final future = () async {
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
        _inFlightReads.remove(key);
      }
      if (!failed && gen == _cacheGeneration) {
        _memoryCache[key] = value;
      }
      return value;
    }();
    _inFlightReads[key] = future;
    return future;
  }

  Future<void> _safeWrite(String key, String value) async {
    _cacheGeneration++;
    _memoryCache[key] = value;
    _inFlightReads.remove(key);
    try {
      await _storage.write(key: key, value: value).timeout(_timeout);
    } catch (e) {
      debugPrint('SecureStorageService: error writing $key: $e');
    }
  }

  Future<void> _safeDelete(String key) async {
    _cacheGeneration++;
    _memoryCache[key] = null;
    _inFlightReads.remove(key);
    try {
      await _storage.delete(key: key).timeout(_timeout);
    } catch (e) {
      debugPrint('SecureStorageService: error deleting $key: $e');
    }
  }

  /// Clears all secrets and cached preferences.
  Future<void> deleteAll() async {
    _cacheGeneration++;
    _memoryCache.clear();
    _inFlightReads.clear();
    try {
      await _storage.deleteAll().timeout(_timeout);
    } catch (e) {
      debugPrint('SecureStorageService: error deleting all: $e');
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
    final future = () async {
      String? value;
      var prefsAvailable = false;
      var foundInPrefs = false;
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
              await prefs.setString(key, legacy);
            } catch (_) {}
          }
        }
      }
      _inFlightReads.remove(key);
      if (prefsAvailable && gen == _cacheGeneration) {
        _memoryCache[key] = value;
      }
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
    _cacheGeneration++;
    _memoryCache[key] = value;
    _inFlightReads.remove(key);
    try {
      final prefs = await _prefsProvider();
      await prefs.setString(key, value);
      if (mirrorPrefKey != null) await prefs.setString(mirrorPrefKey, value);
    } catch (e) {
      debugPrint('SecureStorageService: prefs write error for $key: $e');
    }
  }

  Future<void> _deletePref(String key, {String? mirrorPrefKey}) async {
    _cacheGeneration++;
    _memoryCache[key] = null;
    _inFlightReads.remove(key);
    try {
      final prefs = await _prefsProvider();
      await prefs.remove(key);
      if (mirrorPrefKey != null) await prefs.remove(mirrorPrefKey);
    } catch (e) {
      debugPrint('SecureStorageService: prefs delete error for $key: $e');
    }
    try { await _storage.delete(key: key).timeout(_timeout); } catch (_) {}
  }

  // --- Active AI Inference Provider (Non-secret pref) ---
  Future<AiInferenceProvider> getAiInferenceProvider() async =>
      AiInferenceProvider.fromString(await _readPref(_aiInferenceProviderKey));
  Future<void> setAiInferenceProvider(AiInferenceProvider provider) =>
      _writePref(_aiInferenceProviderKey, provider.storageValue);

  // --- API Keys (Secrets strictly in Keystore) ---
  Future<String?> getApiKeyForProvider(AiInferenceProvider provider) =>
      provider == AiInferenceProvider.gemini ? getGeminiApiKey() : _safeRead(provider.apiKeyStorageKey);
  Future<void> setApiKeyForProvider(AiInferenceProvider provider, String apiKey) =>
      provider == AiInferenceProvider.gemini ? setGeminiApiKey(apiKey) : _safeWrite(provider.apiKeyStorageKey, apiKey.trim());
  Future<void> deleteApiKeyForProvider(AiInferenceProvider provider) =>
      provider == AiInferenceProvider.gemini ? deleteGeminiApiKey() : _safeDelete(provider.apiKeyStorageKey);

  Future<String?> getGeminiApiKey() => _safeRead(_geminiApiKeyKey);
  Future<void> setGeminiApiKey(String apiKey) => _safeWrite(_geminiApiKeyKey, apiKey.trim());
  Future<void> deleteGeminiApiKey() => _safeDelete(_geminiApiKeyKey);

  Future<String?> getUsdaApiKey() => _safeRead(_usdaApiKeyKey);
  Future<void> setUsdaApiKey(String key) => _safeWrite(_usdaApiKeyKey, key.trim());
  Future<void> deleteUsdaApiKey() => _safeDelete(_usdaApiKeyKey);

  // --- Selected Model, Thinking Level & Max Output Tokens (Non-secret prefs) ---
  Future<String?> getModelForProvider(AiInferenceProvider provider) =>
      provider == AiInferenceProvider.gemini ? getSelectedGeminiModel() : _readPref(provider.modelStorageKey);
  Future<void> setModelForProvider(AiInferenceProvider provider, String model) =>
      provider == AiInferenceProvider.gemini ? setSelectedGeminiModel(model) : _writePref(provider.modelStorageKey, model.trim());
  Future<void> deleteModelForProvider(AiInferenceProvider provider) =>
      provider == AiInferenceProvider.gemini ? deleteSelectedGeminiModel() : _deletePref(provider.modelStorageKey);

  Future<String?> getSelectedGeminiModel() => _readPref(_geminiSelectedModelKey);
  Future<void> setSelectedGeminiModel(String model) => _writePref(_geminiSelectedModelKey, model.trim());
  Future<void> deleteSelectedGeminiModel() => _deletePref(_geminiSelectedModelKey);

  Future<String?> getThinkingLevel() => _readPref(_geminiThinkingLevelKey);
  Future<void> setThinkingLevel(String level) => _writePref(_geminiThinkingLevelKey, level.trim());

  Future<int?> getMaxOutputTokens() async {
    final str = await _readPref(_geminiMaxOutputTokensKey);
    return str != null ? int.tryParse(str) : null;
  }
  Future<void> setMaxOutputTokens(int tokens) => _writePref(_geminiMaxOutputTokensKey, tokens.toString());

  // --- Onboarding, Master Prompt, Daily Goals & Storage Mode (Non-secret prefs) ---
  Future<bool> hasCompletedOnboarding() async => (await _readPref(_hasCompletedOnboardingKey)) == 'true';
  Future<void> setCompletedOnboarding(bool completed) => _writePref(_hasCompletedOnboardingKey, completed.toString());
  Future<void> resetCompletedOnboarding() => _deletePref(_hasCompletedOnboardingKey);

  Future<String?> getMasterPrompt() => _readPref(_masterPromptKey);
  Future<void> setMasterPrompt(String prompt) => _writePref(_masterPromptKey, prompt.trim());
  Future<void> deleteMasterPrompt() => _deletePref(_masterPromptKey);

  Future<DailyGoals> getDailyGoals() async {
    try {
      final raw = await _readPref(_dailyGoalsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = json.decode(raw);
        if (decoded is Map<String, dynamic>) return DailyGoals.fromJson(decoded);
      }
    } catch (_) {}
    return const DailyGoals();
  }
  Future<void> setDailyGoals(DailyGoals goals) => _writePref(_dailyGoalsKey, json.encode(goals.toJson()));

  Future<StorageMode> getStorageMode() async =>
      StorageMode.fromString(await _readPref(_storageModeKey, fallbackPrefKey: _storageModeCacheKey));
  Future<void> setStorageMode(StorageMode mode) =>
      _writePref(_storageModeKey, mode.name, mirrorPrefKey: _storageModeCacheKey);
}
