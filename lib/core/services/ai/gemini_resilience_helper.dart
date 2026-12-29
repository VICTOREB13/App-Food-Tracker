import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/services/ai/meal_vision_prompts.dart';

export 'package:food_tracker/core/services/ai/meal_vision_prompts.dart' show MealVisionSchema;

typedef GeminiSchema = MealVisionSchema;
typedef Schema = MealVisionSchema;

/// Helper utility managing exponential backoff, jitter, thinkingConfig, and causal schemas for Gemini Vision.
class GeminiResilienceHelper {
  static const String fallbackModel = 'gemini-3.6-flash';
  static const String secondaryFallbackModel = 'gemini-3.5-flash-lite';

  static final RegExp _nonRetriableStatus = RegExp(r'\b(?:400|401|402|403|404)\b');

  static bool isRetriableError(dynamic error) {
    if (error == null) return false;
    final s = error.toString().toLowerCase();
    const nonRetriable = [
      'payment_required', 'insufficient_quota', 'insufficient credits',
      'per day', 'per_day', 'limit: 0', 'billing', 'daily quota',
      'quota exceeded for metric', 'context_length_exceeded', 'max_tokens',
      'safety', 'recitation', 'prohibited_content', 'content_filter',
    ];
    if (_nonRetriableStatus.hasMatch(s) || nonRetriable.any(s.contains)) return false;
    if (error is SocketException || error is TimeoutException ||
        error is HttpException || error is HandshakeException || error is FormatException) {
      return true;
    }
    const patterns = ['429', 'resource_exhausted', 'quota', 'rate limit', '500', '502', '503', '504',
      'bad gateway', 'gateway timeout', 'unavailable', 'overloaded', 'socketexception', 'timeoutexception',
      'clientexception', 'handshakeexception', 'httpexception', 'formatexception', 'unexpected character',
      'syntaxerror', 'network', 'timed out', 'respuesta vacía', 'empty response',
      'connection closed', 'connection reset', 'broken pipe', 'os error: 104', 'os error: 10054',
      'software caused connection abort', 'connection aborted', 'stream was reset', 'stream closed',
      'remotely closed', 'transport is closing', 'socket cut'];
    return patterns.any(s.contains);
  }

  static Future<void> _defaultTimerDelay(Duration duration) {
    if (duration <= Duration.zero) return Future<void>.value();
    final completer = Completer<void>();
    Timer(duration, completer.complete);
    return completer.future;
  }

  static Future<T> executeWithRetry<T>({
    required Future<T> Function(int attempt, String currentModel) action,
    required String primaryModel,
    String secondaryModel = fallbackModel,
    int maxAttempts = 3,
    List<Duration>? customDelays,
    void Function(Object error, String fromModel, String toModel)? onFallback,
    Future<void> Function(Duration duration)? delayFn,
    @visibleForTesting bool addJitter = true,
  }) async {
    final delays = customDelays ?? const [Duration(seconds: 2), Duration(seconds: 5), Duration(seconds: 10)];
    final wait = delayFn ?? _defaultTimerDelay;
    dynamic lastError;
    String currentModel = primaryModel;
    final random = Random();

    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        return await action(attempt, currentModel);
      } catch (e) {
        lastError = e;
        if (!isRetriableError(e) || attempt == maxAttempts - 1) rethrow;

        if ((attempt >= 1 || attempt + 1 >= maxAttempts - 1) && currentModel != secondaryModel) {
          final fromModel = currentModel;
          currentModel = secondaryModel;
          onFallback?.call(e, fromModel, currentModel);
          debugPrint('GeminiResilienceHelper: Falling back from $fromModel to $currentModel');
        }

        final baseDelay = attempt < delays.length ? delays[attempt] : delays.last;
        final jitterMs = addJitter ? random.nextInt(500) : 0;
        final waitDuration = baseDelay + Duration(milliseconds: jitterMs);

        debugPrint('GeminiResilienceHelper: Retrying in ${waitDuration.inMilliseconds}ms (Attempt ${attempt + 1}/$maxAttempts) due to: $e');
        await wait(waitDuration);
      }
    }
    throw lastError ?? Exception('Operación fallida tras $maxAttempts reintentos');
  }

  /// Resolves thinking config for Gemini 3.x/4.x models using thinkingLevel (never thinkingBudget)
  static Map<String, dynamic>? resolveThinkingConfig(String model, {String? customThinkingLevel}) {
    final clean = model.replaceFirst(RegExp(r'^models/'), '').trim().toLowerCase();
    final isReasoning = !clean.contains('lite') &&
        (clean.startsWith('gemini-3') || clean.startsWith('gemini-4') || clean.contains('pro') || clean.contains('thinking'));
    if (!isReasoning) return null;
    final normalized = customThinkingLevel?.toUpperCase().trim();
    if (normalized == 'OFF') return null;
    return {'thinkingLevel': (normalized == 'AUTO' || normalized == null) ? 'MEDIUM' : normalized};
  }

  static const Schema mealAnalysisSchema = MealVisionPrompts.mealAnalysisSchema;
  static const String baseSystemInstruction = MealVisionPrompts.baseSystemInstruction;
  static const String baseSystemInstructionEn = MealVisionPrompts.baseSystemInstructionEn;

  /// Builds the objective meal-vision system prompt.
  /// [masterPrompt] is intentionally ignored here so dietary goal bias stays in `DietAdvisorService`.
  static String buildSystemPrompt({String? masterPrompt, String? pantryContext, String language = 'es'}) =>
      MealVisionPrompts.buildSystemPrompt(pantryContext: pantryContext, language: language);

  static String buildUserPrompt({
    String? userContext,
    double? dishwareDiameterCm,
    double? dishDepthCm,
    String? dishShape,
    String language = 'es',
  }) =>
      MealVisionPrompts.buildUserPrompt(
        userContext: userContext,
        dishwareDiameterCm: dishwareDiameterCm,
        dishDepthCm: dishDepthCm,
        dishShape: dishShape,
        language: language,
      );

  static String buildSubstitutionUserPrompt({
    required List<String> currentItemsSummary,
    required String oldIngredient,
    required String newIngredient,
    String? userNotes,
    double? dishwareDiameterCm,
    double? dishDepthCm,
    String? dishShape,
    String language = 'es',
  }) =>
      MealVisionPrompts.buildSubstitutionUserPrompt(
        currentItemsSummary: currentItemsSummary,
        oldIngredient: oldIngredient,
        newIngredient: newIngredient,
        userNotes: userNotes,
        dishwareDiameterCm: dishwareDiameterCm,
        dishDepthCm: dishDepthCm,
        dishShape: dishShape,
        language: language,
      );

  static String buildSpeechUserPrompt({String? userNotes, String language = 'es'}) =>
      MealVisionPrompts.buildSpeechUserPrompt(userNotes: userNotes, language: language);

  static String multiAngleFrameLabel(int index, {String language = 'es'}) =>
      MealVisionPrompts.multiAngleFrameLabel(index, language: language);

  static String buildVideoFramesUserPrompt({
    required int framesCount,
    String? userNotes,
    double? dishwareDiameterCm,
    double? dishDepthCm,
    String? dishShape,
    String language = 'es',
  }) =>
      MealVisionPrompts.buildVideoFramesUserPrompt(
        framesCount: framesCount,
        userNotes: userNotes,
        dishwareDiameterCm: dishwareDiameterCm,
        dishDepthCm: dishDepthCm,
        dishShape: dishShape,
        language: language,
      );
}
