import 'dart:convert';
import 'dart:typed_data';
import 'package:food_tracker/core/interfaces/decision_gate_service_interface.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/ai_error_mapper.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';
import 'package:food_tracker/core/services/ai/gemini_resilience_helper.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_rest_client.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/food_entry/services/jpeg_header_reader.dart';

/// Multimodal vision provider for OpenAI-compatible BYOK APIs (OpenRouter, OpenCode Go, OpenCode API).
/// Intentionally never invokes Google Gemini's Decision Gate service.
class OpenAiCompatibleVisionService implements IVisionModelProvider {
  final AiInferenceProvider provider;
  final String apiKey, modelName;
  final String? masterPrompt;
  final OpenAiCompatibleRestClient _restClient;
  final AiResponseCache _responseCache;
  final AiCacheTelemetry _telemetry;
  final ImageProcessingService _imageProcessor;

  OpenAiCompatibleVisionService({
    required this.provider,
    required this.apiKey,
    String? modelName,
    this.masterPrompt,
    OpenAiCompatibleRestClient? restClient,
    AiResponseCache? responseCache,
    AiCacheTelemetry? telemetry,
    ImageProcessingService? imageProcessor,
  })  : modelName = (modelName != null && modelName.trim().isNotEmpty) ? modelName.trim() : provider.defaultModel,
        _restClient = restClient ?? OpenAiCompatibleRestClient.instance,
        _responseCache = responseCache ?? AiResponseCache.instance,
        _telemetry = telemetry ?? AiCacheTelemetry.instance,
        _imageProcessor = imageProcessor ?? ImageProcessingService.instance;

  String _effectiveModel(String? override) =>
      (override != null && override.trim().isNotEmpty) ? override.trim() : modelName;

  Future<int> _resolveMaxOutputTokens([int? overrideTokens]) async =>
      (overrideTokens != null && overrideTokens > 0)
          ? overrideTokens
          : await SecureStorageService.instance.getMaxOutputTokens() ?? 4096;

  Future<Uint8List> _prepareImageBytes(Uint8List rawBytes, {bool highDetail = false}) async {
    final maxDim = ImageProcessingService.resolveDimension(highDetail: highDetail);
    if (JpegHeaderReader.isCompactUprightJpeg(
      rawBytes,
      maxDimension: maxDim,
      maxBytes: ImageProcessingService.compactJpegBytesLimit,
    )) {
      return rawBytes;
    }
    return _imageProcessor.compressAndResizeAsync(
      rawBytes,
      targetMaxDimension: maxDim,
      quality: 85,
    );
  }

  List<Map<String, dynamic>> _buildImageMessages(
    String system,
    String prompt,
    List<Uint8List> frames, {
    bool labelAngles = false,
    String language = 'es',
  }) => [
        {'role': 'system', 'content': system},
        {
          'role': 'user',
          'content': [
            {'type': 'text', 'text': prompt},
            for (var i = 0; i < frames.length; i++) ...[
              if (labelAngles && frames.length >= 2)
                {'type': 'text', 'text': GeminiResilienceHelper.multiAngleFrameLabel(i, language: language)},
              {
                'type': 'image_url',
                'image_url': {'url': 'data:image/jpeg;base64,${base64Encode(frames[i])}'},
              },
            ],
          ],
        },
      ];

  String _mapAudioFormat(String mimeType) {
    final lower = mimeType.toLowerCase();
    if (lower.contains('wav')) return 'wav';
    if (lower.contains('mp3') || lower.contains('mpeg')) return 'mp3';
    return 'm4a';
  }

  String _systemPrompt(String? pantryContext, String language) =>
      GeminiResilienceHelper.buildSystemPrompt(
        pantryContext: pantryContext,
        language: language,
      );

  Future<MealAnalysisResult> _dispatch({
    required String operation,
    required String? overrideModel,
    required List<Map<String, dynamic>> messages,
    int? maxOutputTokens,
    String? cacheKey,
  }) async {
    final model = _effectiveModel(overrideModel);
    if (cacheKey != null) {
      final cached = _responseCache.get<MealAnalysisResult>(cacheKey);
      if (cached != null) {
        _telemetry.recordLocalCacheHit(model: model, operation: operation);
        return cached;
      }
      _telemetry.recordLocalCacheMiss();
    }

    final resolvedMaxTokens = await _resolveMaxOutputTokens(maxOutputTokens);
    final result = await GeminiResilienceHelper.executeWithRetry<MealAnalysisResult>(
      primaryModel: model,
      secondaryModel: model,
      action: (_, currentModel) async {
        final rawText = await _restClient.chatCompletions(
          provider: provider,
          apiKey: apiKey,
          model: currentModel,
          messages: messages,
          responseFormat: const {'type': 'json_object'},
          temperature: 0.4,
          maxOutputTokens: resolvedMaxTokens,
          operation: '${provider.storageValue}_$operation',
        );
        final text = rawText.trim();
        if (text.isEmpty) throw Exception('${provider.displayName} devolvió una respuesta vacía');
        final parsed = MealAnalysisResult.fromJsonString(text, modelUsed: currentModel);
        if (parsed.items.isEmpty && parsed.totalCalories == 0) {
          throw FormatException('No se pudieron extraer alimentos del análisis estructurado: $text');
        }
        return parsed;
      },
    );

    if (cacheKey != null) _responseCache.put<MealAnalysisResult>(cacheKey, result);
    return result;
  }

  @override
  Future<MealAnalysisResult> analyzeMealPhoto({
    required Uint8List rawImageBytes,
    String? userContext, String? overrideModel, String? overrideMasterPrompt,
    double? dishwareDiameterCm, double? dishDepthCm, String? dishShape, String? pantryContext,
    DecisionGateResult? precomputedDecision, bool skipDecisionGate = false, String? thinkingLevel, int? maxOutputTokens,
    String language = 'es', bool highDetail = false,
  }) async {
    try {
      final image = await _prepareImageBytes(rawImageBytes, highDetail: highDetail);
      final prompt = GeminiResilienceHelper.buildUserPrompt(
        userContext: userContext, dishwareDiameterCm: dishwareDiameterCm,
        dishDepthCm: dishDepthCm, dishShape: dishShape, language: language,
      );
      final cacheKey = AiResponseCache.buildMealKey(
        operation: '${provider.storageValue}_meal_photo', model: _effectiveModel(overrideModel),
        language: language, pantryContext: pantryContext,
        userContext: userContext, dishwareDiameterCm: dishwareDiameterCm,
        dishDepthCm: dishDepthCm, dishShape: dishShape, mediaPayloads: [image],
      );
      return await _dispatch(
        operation: 'meal_photo', overrideModel: overrideModel,
        messages: _buildImageMessages(_systemPrompt(pantryContext, language), prompt, [image]),
        maxOutputTokens: maxOutputTokens, cacheKey: cacheKey,
      );
    } catch (e) {
      throw Exception(AiErrorMapper.userFriendlyErrorMessage(e, providerName: provider.displayName, language: language));
    }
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
        userNotes: userNotes, dishwareDiameterCm: dishwareDiameterCm,
        dishDepthCm: dishDepthCm, dishShape: dishShape, language: language,
      );
      return await _dispatch(
        operation: 'ingredient_substitution', overrideModel: overrideModel,
        messages: _buildImageMessages(_systemPrompt(pantryContext, language), prompt, [image]),
        maxOutputTokens: maxOutputTokens,
      );
    } catch (e) {
      throw Exception(AiErrorMapper.userFriendlyErrorMessage(e, providerName: provider.displayName, language: language));
    }
  }

  @override
  Future<MealAnalysisResult> analyzeSpeechMeal({
    required Uint8List audioBytes, String mimeType = 'audio/m4a',
    String? userNotes, String? overrideModel, String? pantryContext,
    String? thinkingLevel, int? maxOutputTokens, String language = 'es',
  }) async {
    try {
      final prompt = GeminiResilienceHelper.buildSpeechUserPrompt(userNotes: userNotes, language: language);
      final messages = <Map<String, dynamic>>[
        {'role': 'system', 'content': _systemPrompt(pantryContext, language)},
        {
          'role': 'user',
          'content': [
            {'type': 'text', 'text': prompt},
            {
              'type': 'input_audio',
              'input_audio': {'data': base64Encode(audioBytes), 'format': _mapAudioFormat(mimeType)},
            },
          ],
        },
      ];
      return await _dispatch(
        operation: 'speech_meal', overrideModel: overrideModel,
        messages: messages, maxOutputTokens: maxOutputTokens,
      );
    } catch (e) {
      throw Exception(AiErrorMapper.userFriendlyErrorMessage(e, providerName: provider.displayName, language: language));
    }
  }

  /// Direct text meal analysis using Chat Completions without fake audio payloads.
  @override
  Future<MealAnalysisResult> analyzeMealText({
    required String textPrompt, String? overrideModel, String? pantryContext,
    String? thinkingLevel, int? maxOutputTokens, String language = 'es',
  }) async {
    try {
      final prompt = GeminiResilienceHelper.buildSpeechUserPrompt(userNotes: textPrompt, language: language);
      final cacheKey = AiResponseCache.buildMealKey(
        operation: '${provider.storageValue}_meal_text', model: _effectiveModel(overrideModel),
        language: language, pantryContext: pantryContext, userContext: textPrompt,
      );
      return await _dispatch(
        operation: 'meal_text', overrideModel: overrideModel,
        messages: [
          {'role': 'system', 'content': _systemPrompt(pantryContext, language)},
          {'role': 'user', 'content': prompt},
        ],
        maxOutputTokens: maxOutputTokens, cacheKey: cacheKey,
      );
    } catch (e) {
      throw Exception(AiErrorMapper.userFriendlyErrorMessage(e, providerName: provider.displayName, language: language));
    }
  }

  @override
  Future<MealAnalysisResult> analyzeVideoFramesMeal({
    required List<Uint8List> frameBytesList, String? userNotes,
    double? dishwareDiameterCm, double? dishDepthCm, String? dishShape, String? pantryContext,
    String? overrideModel, DecisionGateResult? precomputedDecision, bool skipDecisionGate = false,
    String? thinkingLevel, int? maxOutputTokens, String language = 'es', bool highDetail = false,
  }) async {
    if (frameBytesList.isEmpty) throw ArgumentError('frameBytesList must not be empty');
    try {
      final rawFrames = frameBytesList.take(3).toList();
      final frames = await Future.wait([
        _prepareImageBytes(rawFrames.first, highDetail: highDetail),
        ...rawFrames.skip(1).map((b) => _prepareImageBytes(b)),
      ]);
      final prompt = GeminiResilienceHelper.buildVideoFramesUserPrompt(
        framesCount: frames.length, userNotes: userNotes, dishwareDiameterCm: dishwareDiameterCm,
        dishDepthCm: dishDepthCm, dishShape: dishShape, language: language,
      );
      final cacheKey = AiResponseCache.buildMealKey(
        operation: '${provider.storageValue}_video_frames', model: _effectiveModel(overrideModel),
        language: language, pantryContext: pantryContext,
        userContext: userNotes, dishwareDiameterCm: dishwareDiameterCm,
        dishDepthCm: dishDepthCm, dishShape: dishShape, mediaPayloads: frames,
      );
      return await _dispatch(
        operation: 'video_frames', overrideModel: overrideModel,
        messages: _buildImageMessages(
          _systemPrompt(pantryContext, language),
          prompt,
          frames,
          labelAngles: true,
          language: language,
        ),
        maxOutputTokens: maxOutputTokens, cacheKey: cacheKey,
      );
    } catch (e) {
      throw Exception(AiErrorMapper.userFriendlyErrorMessage(e, providerName: provider.displayName, language: language));
    }
  }
}
