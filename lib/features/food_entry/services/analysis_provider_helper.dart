import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/ai/ai_vision_provider_factory.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.controller.dart';

/// Resolved active provider credentials and inference preferences for a queued task.
class ResolvedAnalysisConfig {
  final AiInferenceProvider provider;
  final String apiKey;
  final String effectiveModel;
  final String? masterPrompt;
  final String? thinkingLevel;
  final int? maxOutputTokens;
  final String language;

  const ResolvedAnalysisConfig({
    required this.provider,
    required this.apiKey,
    required this.effectiveModel,
    required this.masterPrompt,
    required this.thinkingLevel,
    required this.maxOutputTokens,
    required this.language,
  });

  /// Returns true only when the active provider supports Google's Decision Gate.
  bool get shouldRunDecisionGate => AiVisionProviderFactory.shouldRunDecisionGate(provider);
}

/// Helper resolving BYOK provider configuration and vision service instances for the analysis queue.
class AnalysisProviderHelper {
  static Future<ResolvedAnalysisConfig> resolve({
    SecureStorageService? storage,
    SettingsProfileController? settingsController,
  }) async {
    final secure = storage ?? resolveService<SecureStorageService>(() => SecureStorageService.instance);
    final settings = settingsController ?? resolveService<SettingsProfileController>(() => SettingsProfileController.instance);
    final provider = await secure.getAiInferenceProvider();
    final apiKey = await secure.getApiKeyForProvider(provider);
    if (apiKey == null || apiKey.trim().isEmpty) {
      throw Exception('Configura tu API Key de ${provider.displayName} en Ajustes.');
    }

    final selectedModel = await secure.getModelForProvider(provider);
    final effectiveModel = (selectedModel != null && selectedModel.trim().isNotEmpty)
        ? selectedModel.trim()
        : provider.defaultModel;

    return ResolvedAnalysisConfig(
      provider: provider,
      apiKey: apiKey.trim(),
      effectiveModel: effectiveModel,
      masterPrompt: await secure.getMasterPrompt(),
      thinkingLevel: await secure.getThinkingLevel(),
      maxOutputTokens: await secure.getMaxOutputTokens(),
      language: settings.currentLocale?.languageCode ?? 'es',
    );
  }

  static IVisionModelProvider buildProvider({
    required ResolvedAnalysisConfig config,
    AiVisionProviderFactory? providerFactory,
    IVisionModelProvider Function({
      required String apiKey,
      required String modelName,
      String? masterPrompt,
    })? factoryOverride,
  }) {
    if (factoryOverride != null) {
      return factoryOverride(
        apiKey: config.apiKey,
        modelName: config.effectiveModel,
        masterPrompt: config.masterPrompt,
      );
    }
    final factory = providerFactory ??
        resolveService<AiVisionProviderFactory>(() => AiVisionProviderFactory.instance);
    return factory.createProvider(
      provider: config.provider,
      apiKey: config.apiKey,
      modelName: config.effectiveModel,
      masterPrompt: config.masterPrompt,
    );
  }
}
