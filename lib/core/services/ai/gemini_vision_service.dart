import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/ai_error_mapper.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';
import 'package:food_tracker/core/services/ai/gemini_model_service.dart';
import 'package:food_tracker/core/services/ai/gemini_resilience_helper.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/core/services/ai/gemini_cache_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';

class GeminiVisionService implements IVisionModelProvider {
  final String apiKey, modelName;
  final String? masterPrompt;
  final GeminiRestClient _restClient;
  final DecisionGateService _decisionGate;
  final GeminiCacheService _cacheService;
  final AiResponseCache _responseCache;
  final AiCacheTelemetry _telemetry;
  final ImageProcessingService _imageProcessor;

  static const String defaultModel = 'gemini-3.8-flash', clinicalModel = 'gemini-3.1-pro-preview', fallbackModel = 'gemini-3.6-flash';
  static const Duration defaultTimeout = Duration(seconds: 90), clinicalTimeout = Duration(seconds: 120);
  static const String defaultThinkingLevel = GeminiModelService.defaultThinkingLevel;
  static const String baseSystemInstruction = GeminiResilienceHelper.baseSystemInstruction, systemInstruction = baseSystemInstruction;
  static String? resolveThinkingLevel(String modelName) => GeminiModelService.resolveThinkingLevel(modelName);
  static Duration resolveTimeout(String modelName) => GeminiModelService.supportsThinking(modelName) ? clinicalTimeout : defaultTimeout;
  static String userFriendlyErrorMessage(dynamic error) => AiErrorMapper.userFriendlyErrorMessage(error);
  static Map<String, dynamic> buildCallConfig({required String modelName, int? customThinkingBudget, String? customThinkingLevel}) =>
      GeminiModelService.buildCallConfig(modelName: modelName, customThinkingBudget: customThinkingBudget, customThinkingLevel: customThinkingLevel);
  static String buildSystemInstruction([String? masterPrompt, String? pantryContext, String language = 'es']) =>
      GeminiResilienceHelper.buildSystemPrompt(masterPrompt: masterPrompt, pantryContext: pantryContext, language: language);

  GeminiVisionService({
    required this.apiKey, this.modelName = defaultModel, this.masterPrompt,
    GeminiRestClient? restClient, DecisionGateService? decisionGate, GeminiCacheService? cacheService,
    AiResponseCache? responseCache, AiCacheTelemetry? telemetry, ImageProcessingService? imageProcessor,
  })  : _restClient = restClient ?? GeminiRestClient.instance,
        _decisionGate = decisionGate ?? DecisionGateService.instance,
        _cacheService = cacheService ?? GeminiCacheService.instance,
        _responseCache = responseCache ?? AiResponseCache.instance,
        _telemetry = telemetry ?? AiCacheTelemetry.instance,
        _imageProcessor = imageProcessor ?? ImageProcessingService.instance;

  Future<MealAnalysisResult> analyzeMealImage(
    Uint8List imageBytes, {
    String? userContext, String? overrideModel, String? overrideMasterPrompt,
    double? dishwareDiameterCm, double? dishDepthCm, String? dishShape, String? pantryContext,
    DecisionGateResult? precomputedDecision, String? thinkingLevel, int? maxOutputTokens,
    String language = 'es', bool highDetail = false,
  }) => analyzeMealPhoto(
    rawImageBytes: imageBytes, userContext: userContext, overrideModel: overrideModel, overrideMasterPrompt: overrideMasterPrompt,
    dishwareDiameterCm: dishwareDiameterCm, dishDepthCm: dishDepthCm, dishShape: dishShape, pantryContext: pantryContext,
    precomputedDecision: precomputedDecision, thinkingLevel: thinkingLevel, maxOutputTokens: maxOutputTokens,
    language: language, highDetail: highDetail,
  );
  String _effectiveModel(String? override) => (override != null && override.trim().isNotEmpty) ? override.trim() : modelName;
  Future<String?> _readManualThinking([String? explicit]) async {
    if (explicit != null && explicit.trim().isNotEmpty && explicit.toUpperCase().trim() != 'AUTO') return explicit.toUpperCase().trim();
    final stored = (await SecureStorageService.instance.getThinkingLevel())?.toUpperCase().trim();
    return (stored != null && stored.isNotEmpty && stored != 'AUTO') ? stored : null;
  }
  Future<int> _resolveMaxOutputTokens([int? overrideTokens]) async =>
      (overrideTokens != null && overrideTokens > 0) ? overrideTokens : await SecureStorageService.instance.getMaxOutputTokens() ?? 16384;
  Future<Uint8List> _prepareImageBytes(Uint8List rawBytes, {bool highDetail = false}) => _imageProcessor.compressAndResizeAsync(
        rawBytes, targetMaxDimension: ImageProcessingService.resolveDimension(highDetail: highDetail), quality: 85,
      );
  List<Map<String, dynamic>> _buildMediaParts(String prompt, List<Uint8List> media, String mimeType, {bool labelAngles = false, String language = 'es'}) => [
        {'text': prompt},
        for (var i = 0; i < media.length; i++) ...[
          if (labelAngles && media.length >= 2) {'text': GeminiResilienceHelper.multiAngleFrameLabel(i, language: language)},
          {'inlineData': {'mimeType': mimeType, 'data': base64Encode(media[i])}},
        ],
      ];
  Future<MealAnalysisResult> _dispatch({
    required String operation, required String? overrideModel, required String? effectiveMasterPrompt,
    required String? pantryContext, required String language, required List<Map<String, dynamic>> parts,
    required String thinkingLevel, int? maxOutputTokens, String? mediaResolution,
    bool decisionGateFailOpen = false, String? decisionGateReason, String? cacheKey,
  }) async {
    final initialModel = _effectiveModel(overrideModel);
    if (cacheKey != null && !decisionGateFailOpen) {
      final cached = _responseCache.get<MealAnalysisResult>(cacheKey);
      if (cached != null) {
        _telemetry.recordLocalCacheHit(model: initialModel, operation: operation);
        return cached;
      }
      _telemetry.recordLocalCacheMiss();
    }
    final isEn = language.toLowerCase().startsWith('en');
    final cachedName = await _cacheService.getOrCreateCachedContext(
      model: initialModel, systemInstruction: isEn ? GeminiResilienceHelper.baseSystemInstructionEn : GeminiResilienceHelper.baseSystemInstruction,
      masterPrompt: effectiveMasterPrompt ?? '', pantryContext: pantryContext, language: language,
    );
    final fullInstruction = buildSystemInstruction(effectiveMasterPrompt, pantryContext, language);
    final result = await _executeGenerativeContent(
      operation: operation, parts: parts, systemInstruction: fullInstruction, initialModel: initialModel,
      thinkingLevel: thinkingLevel, maxOutputTokens: await _resolveMaxOutputTokens(maxOutputTokens),
      cachedContent: cachedName, mediaResolution: mediaResolution,
      decisionGateFailOpen: decisionGateFailOpen, decisionGateReason: decisionGateReason,
    );
    if (cacheKey != null && !decisionGateFailOpen) _responseCache.put<MealAnalysisResult>(cacheKey, result);
    return result;
  }

  Future<MealAnalysisResult> _analyzeVisual({
    required String operation, required List<Uint8List> rawFrames, required String prompt,
    String? userNotes, String? overrideModel, String? overrideMasterPrompt,
    double? dishwareDiameterCm, double? dishDepthCm, String? dishShape, String? pantryContext,
    DecisionGateResult? precomputedDecision, String? thinkingLevel, int? maxOutputTokens,
    String language = 'es', bool highDetail = false,
  }) async {
    final frames = await Future.wait([
      _prepareImageBytes(rawFrames.first, highDetail: highDetail),
      ...rawFrames.skip(1).map((b) => _prepareImageBytes(b)),
    ]);
    final initialModel = _effectiveModel(overrideModel);
    final effectivePrompt = overrideMasterPrompt ?? masterPrompt;
    final manualThinking = await _readManualThinking(thinkingLevel);
    DecisionGateResult? decision;
    if (manualThinking == null) {
      decision = precomputedDecision ?? await _decisionGate.evaluatePhoto(photoBytes: frames.first, userNotes: userNotes);
      if (decision.failOpen) { final reason = decision.reason ?? 'unknown'; debugPrint('GeminiVisionService: AUTO DecisionGate failOpen ($reason)'); }
    }
    final complexity = decision?.dishComplexity.toLowerCase().trim();
    final useHighDetail = highDetail || complexity == 'complex' || complexity == 'extreme';
    if (useHighDetail && !highDetail) frames[0] = await _prepareImageBytes(rawFrames.first, highDetail: true);
    final thinking = manualThinking ?? decision!.recommendedThinkingLevel;
    final mediaResolution = useHighDetail ? 'MEDIA_RESOLUTION_HIGH' : 'MEDIA_RESOLUTION_MEDIUM';
    final cacheKey = AiResponseCache.buildMealKey(
      operation: operation, model: initialModel, language: language, thinkingLevel: thinking,
      masterPrompt: effectivePrompt, pantryContext: pantryContext, userContext: userNotes,
      dishwareDiameterCm: dishwareDiameterCm, dishDepthCm: dishDepthCm, dishShape: dishShape,
      mediaPayloads: frames, extraKey: mediaResolution,
    );
    return _dispatch(
      operation: operation, overrideModel: overrideModel, effectiveMasterPrompt: effectivePrompt,
      pantryContext: pantryContext, language: language,
      parts: _buildMediaParts(prompt, frames, 'image/jpeg', labelAngles: operation == 'video_frames', language: language),
      thinkingLevel: thinking, maxOutputTokens: maxOutputTokens, mediaResolution: mediaResolution,
      decisionGateFailOpen: decision?.failOpen ?? false, decisionGateReason: decision?.reason, cacheKey: cacheKey,
    );
  }

  @override
  Future<MealAnalysisResult> analyzeMealPhoto({
    required Uint8List rawImageBytes,
    String? userContext, String? overrideModel, String? overrideMasterPrompt,
    double? dishwareDiameterCm, double? dishDepthCm, String? dishShape, String? pantryContext,
    DecisionGateResult? precomputedDecision, String? thinkingLevel, int? maxOutputTokens,
    String language = 'es', bool highDetail = false,
  }) async {
    try {
      final prompt = GeminiResilienceHelper.buildUserPrompt(
        userContext: userContext, dishwareDiameterCm: dishwareDiameterCm, dishDepthCm: dishDepthCm, dishShape: dishShape, language: language,
      );
      return await _analyzeVisual(
        operation: 'meal_photo', rawFrames: [rawImageBytes], prompt: prompt, userNotes: userContext,
        overrideModel: overrideModel, overrideMasterPrompt: overrideMasterPrompt, dishwareDiameterCm: dishwareDiameterCm,
        dishDepthCm: dishDepthCm, dishShape: dishShape, pantryContext: pantryContext, precomputedDecision: precomputedDecision,
        thinkingLevel: thinkingLevel, maxOutputTokens: maxOutputTokens, language: language, highDetail: highDetail,
      );
    } catch (e) { throw Exception(userFriendlyErrorMessage(e)); }
  }

  @override
  Future<MealAnalysisResult> reanalyzeWithIngredientSubstitution({
    required Uint8List rawImageBytes, required List<FoodItem> currentItems,
    required String oldIngredient, required String newIngredient,
    String? userNotes, double? dishwareDiameterCm, double? dishDepthCm, String? dishShape,
    String? pantryContext, String? overrideModel, String? thinkingLevel, int? maxOutputTokens, String language = 'es',
  }) async {
    try {
      final image = await _prepareImageBytes(rawImageBytes);
      final summary = currentItems.map((i) => '${i.name} (${i.estimatedGrams.toStringAsFixed(0)}g)').toList();
      final prompt = GeminiResilienceHelper.buildSubstitutionUserPrompt(
        currentItemsSummary: summary, oldIngredient: oldIngredient, newIngredient: newIngredient,
        userNotes: userNotes, dishwareDiameterCm: dishwareDiameterCm, dishDepthCm: dishDepthCm,
        dishShape: dishShape, language: language,
      );
      return await _dispatch(
        operation: 'ingredient_substitution', overrideModel: overrideModel, effectiveMasterPrompt: masterPrompt,
        pantryContext: pantryContext, language: language, parts: _buildMediaParts(prompt, [image], 'image/jpeg'),
        thinkingLevel: await _readManualThinking(thinkingLevel) ?? 'MEDIUM',
        maxOutputTokens: maxOutputTokens, mediaResolution: 'MEDIA_RESOLUTION_MEDIUM',
      );
    } catch (e) { throw Exception(userFriendlyErrorMessage(e)); }
  }

  @override
  Future<MealAnalysisResult> analyzeSpeechMeal({
    required Uint8List audioBytes, String mimeType = 'audio/mp3',
    String? userNotes, String? overrideModel, String? pantryContext,
    String? thinkingLevel, int? maxOutputTokens, String language = 'es',
  }) async {
    try {
      final prompt = GeminiResilienceHelper.buildSpeechUserPrompt(userNotes: userNotes, language: language);
      return await _dispatch(
        operation: 'speech_meal', overrideModel: overrideModel, effectiveMasterPrompt: masterPrompt,
        pantryContext: pantryContext, language: language, parts: _buildMediaParts(prompt, [audioBytes], mimeType),
        thinkingLevel: await _readManualThinking(thinkingLevel) ?? 'MEDIUM', maxOutputTokens: maxOutputTokens,
      );
    } catch (e) { throw Exception(userFriendlyErrorMessage(e)); }
  }

  /// Direct text inference without multimodal fake audio payloads.
  Future<MealAnalysisResult> analyzeMealText({
    required String textPrompt, String? overrideModel, String? pantryContext,
    String? thinkingLevel, int? maxOutputTokens, String language = 'es',
  }) async {
    try {
      final initialModel = _effectiveModel(overrideModel);
      final thinking = await _readManualThinking(thinkingLevel) ?? 'MEDIUM';
      final prompt = GeminiResilienceHelper.buildSpeechUserPrompt(userNotes: textPrompt, language: language);
      final cacheKey = AiResponseCache.buildMealKey(
        operation: 'meal_text', model: initialModel, language: language, thinkingLevel: thinking,
        masterPrompt: masterPrompt, pantryContext: pantryContext, userContext: textPrompt,
      );
      return await _dispatch(
        operation: 'meal_text', overrideModel: overrideModel, effectiveMasterPrompt: masterPrompt,
        pantryContext: pantryContext, language: language, parts: [{'text': prompt}],
        thinkingLevel: thinking, maxOutputTokens: maxOutputTokens, cacheKey: cacheKey,
      );
    } catch (e) { throw Exception(userFriendlyErrorMessage(e)); }
  }

  @override
  Future<MealAnalysisResult> analyzeVideoFramesMeal({
    required List<Uint8List> frameBytesList, String? userNotes,
    double? dishwareDiameterCm, double? dishDepthCm, String? dishShape, String? pantryContext,
    String? overrideModel, DecisionGateResult? precomputedDecision,
    String? thinkingLevel, int? maxOutputTokens, String language = 'es', bool highDetail = false,
  }) async {
    if (frameBytesList.isEmpty) throw ArgumentError('frameBytesList must not be empty');
    try {
      final frames = frameBytesList.take(3).toList();
      final prompt = GeminiResilienceHelper.buildVideoFramesUserPrompt(
        framesCount: frames.length, userNotes: userNotes, dishwareDiameterCm: dishwareDiameterCm,
        dishDepthCm: dishDepthCm, dishShape: dishShape, language: language,
      );
      return await _analyzeVisual(
        operation: 'video_frames', rawFrames: frames, prompt: prompt, userNotes: userNotes,
        overrideModel: overrideModel, dishwareDiameterCm: dishwareDiameterCm,
        dishDepthCm: dishDepthCm, dishShape: dishShape, pantryContext: pantryContext,
        precomputedDecision: precomputedDecision, thinkingLevel: thinkingLevel,
        maxOutputTokens: maxOutputTokens, language: language, highDetail: highDetail,
      );
    } catch (e) { throw Exception(userFriendlyErrorMessage(e)); }
  }

  Future<MealAnalysisResult> _executeGenerativeContent({
    required String operation, required List<Map<String, dynamic>> parts, required String systemInstruction,
    required String initialModel, String? thinkingLevel, int maxOutputTokens = 16384,
    String? cachedContent, String? mediaResolution,
    bool decisionGateFailOpen = false, String? decisionGateReason,
  }) async {
    final contents = [{'role': 'user', 'parts': parts}], schema = GeminiResilienceHelper.mealAnalysisSchema.toMap();
    return await GeminiResilienceHelper.executeWithRetry<MealAnalysisResult>(
      primaryModel: initialModel, secondaryModel: GeminiVisionService.fallbackModel,
      action: (attempt, currentModel) async {
        final timeout = resolveTimeout(currentModel), isSwitched = currentModel != initialModel;
        final effectiveCached = isSwitched ? null : cachedContent;
        final systemMap = (effectiveCached != null && effectiveCached.isNotEmpty) ? null : {'parts': [{'text': systemInstruction}]};
        final genConfig = GeminiRestClient.buildGenerationConfig(
          model: currentModel, thinkingLevel: thinkingLevel, temperature: 1.0, maxOutputTokens: maxOutputTokens,
          responseMimeType: 'application/json', responseSchema: schema, mediaResolution: mediaResolution,
        );
        final buffer = StringBuffer();
        try {
          final stream = _restClient.streamGenerateContent(
            apiKey: apiKey, model: currentModel, contents: contents, systemInstruction: systemMap,
            generationConfig: genConfig, cachedContent: effectiveCached, timeout: timeout, operation: operation,
          );
          await for (final chunk in stream.timeout(timeout)) { if (chunk.isNotEmpty) buffer.write(chunk); }
        } catch (streamErr) {
          debugPrint('GeminiVisionService: SSE cut ($streamErr), fallback unary');
          buffer..clear()..write(await _restClient.generateContent(
            apiKey: apiKey, model: currentModel, contents: contents, systemInstruction: systemMap,
            generationConfig: genConfig, cachedContent: effectiveCached, timeout: timeout, operation: operation,
          ));
        }
        final text = buffer.toString().trim();
        if (text.isEmpty) throw Exception('Gemini devolvió una respuesta vacía');
        final result = MealAnalysisResult.fromJsonString(
          text, modelUsed: currentModel, isFallback: isSwitched,
          thinkingLevel: GeminiRestClient.resolveEffectiveThinkingLevel(currentModel, thinkingLevel) ?? thinkingLevel,
          decisionGateFailOpen: decisionGateFailOpen, decisionGateReason: decisionGateReason,
        );
        if (result.items.isEmpty && result.totalCalories == 0) throw FormatException('No se pudieron extraer alimentos del análisis estructurado: $text');
        return result;
      },
    );
  }
}
