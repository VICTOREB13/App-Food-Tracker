import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/core/services/ai/gemini_cache_service.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_rest_client.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

/// Factory resolving the active BYOK [IVisionModelProvider] and gating rules.
class AiVisionProviderFactory {
  final SecureStorageService _storage;
  final GeminiRestClient? _geminiRestClient;
  final DecisionGateService? _decisionGate;
  final GeminiCacheService? _cacheService;
  final OpenAiCompatibleRestClient? _openAiRestClient;

  AiVisionProviderFactory({
    SecureStorageService? storage,
    GeminiRestClient? geminiRestClient,
    DecisionGateService? decisionGate,
    GeminiCacheService? cacheService,
    OpenAiCompatibleRestClient? openAiRestClient,
  })  : _storage = storage ?? SecureStorageService.instance,
        _geminiRestClient = geminiRestClient,
        _decisionGate = decisionGate,
        _cacheService = cacheService,
        _openAiRestClient = openAiRestClient;

  static final AiVisionProviderFactory instance = AiVisionProviderFactory();

  /// Only Google Gemini supports the `/v1beta/decisions` pre-evaluation gate.
  static bool shouldRunDecisionGate(AiInferenceProvider provider) =>
      provider.supportsDecisionGate;

  /// Instantiates the concrete [IVisionModelProvider] for the requested provider.
  IVisionModelProvider createProvider({
    required AiInferenceProvider provider,
    required String apiKey,
    String? modelName,
    String? masterPrompt,
  }) {
    final effectiveModel = (modelName != null && modelName.trim().isNotEmpty)
        ? modelName.trim()
        : provider.defaultModel;

    return switch (provider) {
      AiInferenceProvider.gemini => GeminiVisionService(
          apiKey: apiKey.trim(),
          modelName: effectiveModel,
          masterPrompt: masterPrompt,
          restClient: _geminiRestClient,
          decisionGate: _decisionGate,
          cacheService: _cacheService,
        ),
      AiInferenceProvider.openRouter ||
      AiInferenceProvider.openCodeGo ||
      AiInferenceProvider.openCodeApi =>
        OpenAiCompatibleVisionService(
          provider: provider,
          apiKey: apiKey.trim(),
          modelName: effectiveModel,
          masterPrompt: masterPrompt,
          restClient: _openAiRestClient,
        ),
    };
  }

  /// Resolves the active provider, API key, selected model, and master prompt from storage.
  Future<IVisionModelProvider> resolveActiveProvider({
    String? overrideModel,
    String? overrideMasterPrompt,
  }) async {
    final provider = await _storage.getAiInferenceProvider();
    final apiKey = await _storage.getApiKeyForProvider(provider);
    if (apiKey == null || apiKey.trim().isEmpty) {
      throw StateError(
        'Tu API Key de ${provider.displayName} no está configurada. Por favor regístrala en Ajustes.',
      );
    }

    final selectedModel = await _storage.getModelForProvider(provider);
    final masterPrompt = await _storage.getMasterPrompt();

    return createProvider(
      provider: provider,
      apiKey: apiKey.trim(),
      modelName: overrideModel ?? selectedModel ?? provider.defaultModel,
      masterPrompt: overrideMasterPrompt ?? masterPrompt,
    );
  }
}
