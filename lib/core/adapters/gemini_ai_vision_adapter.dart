import 'dart:typed_data';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
import 'package:food_tracker/core/services/ai/ai_vision_provider_factory.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/core/services/ai/gemini_cache_service.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_rest_client.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import '../interfaces/vision_model_provider_interface.dart';
import '../ports/ai_vision_port.dart';

/// Multimodal BYOK implementation adapter for the [IAiVisionPort] hexagonal contract.
class GeminiAiVisionAdapter implements IAiVisionPort {
  final IVisionModelProvider? _providedService;
  final AiVisionProviderFactory _providerFactory;

  GeminiAiVisionAdapter({
    SecureStorageService? storage,
    IVisionModelProvider? visionModelProvider,
    GeminiRestClient? restClient,
    DecisionGateService? decisionGate,
    GeminiCacheService? cacheService,
    OpenAiCompatibleRestClient? openAiRestClient,
    AiVisionProviderFactory? providerFactory,
  })  : _providedService = visionModelProvider,
        _providerFactory = providerFactory ??
            AiVisionProviderFactory(
              storage: storage,
              geminiRestClient: restClient,
              decisionGate: decisionGate,
              cacheService: cacheService,
              openAiRestClient: openAiRestClient,
            );

  Future<IVisionModelProvider> _resolveProvider({
    String? overrideModel,
    String? overrideMasterPrompt,
  }) async {
    if (_providedService != null) return _providedService;
    return _providerFactory.resolveActiveProvider(
      overrideModel: overrideModel,
      overrideMasterPrompt: overrideMasterPrompt,
    );
  }

  @override
  Future<MealAnalysisResult> analyzeMealPhoto({
    required Uint8List rawImageBytes,
    String? userContext,
    String? overrideModel,
    String? overrideMasterPrompt,
    double? dishwareDiameterCm,
    double? dishDepthCm,
    String? dishShape,
    String? pantryContext,
    DecisionGateResult? precomputedDecision,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
    bool highDetail = false,
  }) async {
    final provider = await _resolveProvider(
      overrideModel: overrideModel,
      overrideMasterPrompt: overrideMasterPrompt,
    );
    return await provider.analyzeMealPhoto(
      rawImageBytes: rawImageBytes,
      userContext: userContext,
      overrideModel: overrideModel,
      overrideMasterPrompt: overrideMasterPrompt,
      dishwareDiameterCm: dishwareDiameterCm,
      dishDepthCm: dishDepthCm,
      dishShape: dishShape,
      pantryContext: pantryContext,
      precomputedDecision: precomputedDecision,
      thinkingLevel: thinkingLevel,
      maxOutputTokens: maxOutputTokens,
      language: language,
      highDetail: highDetail,
    );
  }

  @override
  Future<MealAnalysisResult> reanalyzeWithIngredientSubstitution({
    required Uint8List rawImageBytes,
    required List<FoodItem> currentItems,
    required String oldIngredient,
    required String newIngredient,
    String? userNotes,
    double? dishwareDiameterCm,
    double? dishDepthCm,
    String? dishShape,
    String? pantryContext,
    String? overrideModel,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
  }) async {
    final provider = await _resolveProvider(overrideModel: overrideModel);
    return await provider.reanalyzeWithIngredientSubstitution(
      rawImageBytes: rawImageBytes,
      currentItems: currentItems,
      oldIngredient: oldIngredient,
      newIngredient: newIngredient,
      userNotes: userNotes,
      dishwareDiameterCm: dishwareDiameterCm,
      dishDepthCm: dishDepthCm,
      dishShape: dishShape,
      pantryContext: pantryContext,
      overrideModel: overrideModel,
      thinkingLevel: thinkingLevel,
      maxOutputTokens: maxOutputTokens,
      language: language,
    );
  }

  @override
  Future<MealAnalysisResult> analyzeSpeechMeal({
    required Uint8List audioBytes,
    String mimeType = 'audio/m4a',
    String? userNotes,
    String? overrideModel,
    String? pantryContext,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
  }) async {
    final provider = await _resolveProvider(overrideModel: overrideModel);
    return await provider.analyzeSpeechMeal(
      audioBytes: audioBytes,
      mimeType: mimeType,
      userNotes: userNotes,
      overrideModel: overrideModel,
      pantryContext: pantryContext,
      thinkingLevel: thinkingLevel,
      maxOutputTokens: maxOutputTokens,
      language: language,
    );
  }

  @override
  Future<MealAnalysisResult> analyzeMealText({
    required String textPrompt,
    String? overrideModel,
    String? pantryContext,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
  }) async {
    final provider = await _resolveProvider(overrideModel: overrideModel);
    return await provider.analyzeMealText(
      textPrompt: textPrompt,
      overrideModel: overrideModel,
      pantryContext: pantryContext,
      thinkingLevel: thinkingLevel,
      maxOutputTokens: maxOutputTokens,
      language: language,
    );
  }

  @override
  Future<MealAnalysisResult> analyzeVideoFramesMeal({
    required List<Uint8List> frameBytesList,
    String? userNotes,
    double? dishwareDiameterCm,
    double? dishDepthCm,
    String? dishShape,
    String? pantryContext,
    String? overrideModel,
    DecisionGateResult? precomputedDecision,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
    bool highDetail = false,
  }) async {
    final provider = await _resolveProvider(overrideModel: overrideModel);
    return await provider.analyzeVideoFramesMeal(
      frameBytesList: frameBytesList,
      userNotes: userNotes,
      dishwareDiameterCm: dishwareDiameterCm,
      dishDepthCm: dishDepthCm,
      dishShape: dishShape,
      pantryContext: pantryContext,
      overrideModel: overrideModel,
      precomputedDecision: precomputedDecision,
      thinkingLevel: thinkingLevel,
      maxOutputTokens: maxOutputTokens,
      language: language,
      highDetail: highDetail,
    );
  }

  @override
  Future<MealAnalysisResult> reanalyzeMealWithPrompt({
    required MealAnalysisResult currentResult,
    required String prompt,
    Uint8List? rawImageBytes,
  }) async {
    final itemsSummary = currentResult.items.isNotEmpty
        ? currentResult.items
            .map((e) => '${e.name}: ${e.estimatedGrams.toStringAsFixed(0)}g')
            .join(', ')
        : 'sin ingredientes';

    final userContext = 'El comensal corrigió el análisis previo: '
        'Plato: "${currentResult.dishName}", Ingredientes previos: $itemsSummary. '
        'Indicaciones del comensal: "$prompt". '
        'Desglosa CADA ingrediente de forma independiente con sus gramos y macronutrientes reales ajustados.';

    if (rawImageBytes != null) {
      return await analyzeMealPhoto(
        rawImageBytes: rawImageBytes,
        userContext: userContext,
      );
    }

    throw ArgumentError(
      'reanalyzeMealWithPrompt requires rawImageBytes to perform multimodal vision evaluation',
    );
  }

  @override
  String formatUserFriendlyError(dynamic error) =>
      GeminiVisionService.userFriendlyErrorMessage(error);
}
