import 'package:food_tracker/core/models/ai_inference_provider.dart';

/// Shared storage keys for encrypted secrets and migrated SharedPreferences entries.
class SecureStorageKeys {
  const SecureStorageKeys._();

  // Secret keys (strictly inside FlutterSecureStorage)
  static const String geminiApiKey = 'gemini_api_key';
  static const String usdaApiKey = 'usda_api_key';

  // Non-secret preference keys (SharedPreferences + lazy migration from Keystore)
  static const String aiInferenceProvider = 'ai_inference_provider';
  static const String geminiSelectedModel = 'gemini_selected_model';
  static const String geminiThinkingLevel = 'gemini_thinking_level';
  static const String geminiMaxOutputTokens = 'gemini_max_output_tokens';
  static const String hasCompletedOnboarding = 'has_completed_onboarding';
  static const String masterPrompt = 'user_master_prompt';
  static const String dailyGoals = 'daily_goals_json';
  static const String storageMode = 'storage_mode';
  static const String storageModeCache = 'storage_mode_cache';

  /// All non-secret keys stored in SharedPreferences that `deleteAll()` must clear.
  static final List<String> prefKeys = List.unmodifiable([
    aiInferenceProvider,
    geminiSelectedModel,
    geminiThinkingLevel,
    geminiMaxOutputTokens,
    hasCompletedOnboarding,
    masterPrompt,
    dailyGoals,
    storageMode,
    storageModeCache,
    for (final provider in AiInferenceProvider.values)
      if (provider != AiInferenceProvider.gemini) provider.modelStorageKey,
  ]);
}
