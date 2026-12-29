import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/ai_persistent_cache.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';
import 'package:food_tracker/core/services/platform/local_telemetry_service.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';

/// Shared L1 (in-memory) + L2 (SQLite `ai_cache`) lookup/store helper for meal vision calls.
class VisionCacheHelper {
  VisionCacheHelper._();

  static const String promptVersion = 'v1';

  static String _norm(String? raw) => (raw ?? '').replaceAll('\r\n', '\n').trim();

  static String buildSpeechKey({
    required String model,
    required String language,
    required String thinkingLevel,
    Uint8List? audioBytes,
    String? userNotes,
    String? pantryContext,
  }) => AiPersistentCache.buildHashKey('speech_meal', [
        model.toLowerCase(),
        language.toLowerCase(),
        thinkingLevel.toUpperCase(),
        _norm(userNotes).toLowerCase(),
        _norm(pantryContext),
        if (audioBytes != null && audioBytes.isNotEmpty) sha256Hex(audioBytes),
      ]);

  static String buildSubstitutionKey({
    required String model,
    required String language,
    required String thinkingLevel,
    required Uint8List imageBytes,
    required List<FoodItem> currentItems,
    required String oldIngredient,
    required String newIngredient,
    String? userNotes,
    String? pantryContext,
    double? diameterCm,
    double? depthCm,
    String? dishShape,
  }) {
    final itemsSig = currentItems
        .map((i) => '${_norm(i.name).toLowerCase()}:${i.estimatedGrams.toStringAsFixed(0)}')
        .toList()
      ..sort();
    return AiPersistentCache.buildHashKey('ingredient_substitution', [
      model.toLowerCase(),
      language.toLowerCase(),
      thinkingLevel.toUpperCase(),
      sha256Hex(imageBytes),
      itemsSig.join(','),
      _norm(oldIngredient).toLowerCase(),
      _norm(newIngredient).toLowerCase(),
      _norm(userNotes),
      _norm(pantryContext),
      diameterCm?.toStringAsFixed(2) ?? '',
      depthCm?.toStringAsFixed(2) ?? '',
      _norm(dishShape).toLowerCase(),
    ]);
  }

  static Duration ttlForOperation(String operation) => switch (operation) {
        'speech_meal' => AiPersistentCache.speechMealTtl,
        'meal_text' => AiPersistentCache.mealTextTtl,
        'ingredient_substitution' => AiPersistentCache.substitutionTtl,
        _ => AiPersistentCache.mealPhotoTtl,
      };

  static Future<MealAnalysisResult?> read({
    required AiResponseCache l1,
    required AiPersistentCache l2,
    required AiCacheTelemetry telemetry,
    required String cacheKey,
    required String model,
    required String operation,
  }) async {
    final sw = Stopwatch()..start();
    final recordLocal = identical(telemetry, AiCacheTelemetry.instance);
    final kind = LocalTelemetryService.kindForOperation(operation);
    final memHit = l1.get<MealAnalysisResult>(cacheKey);
    if (memHit != null) {
      telemetry.recordLocalCacheHit(
        model: model,
        operation: operation,
        emitLocalTelemetry: false,
      );
      if (recordLocal) {
        LocalTelemetryService.instance.record(
          kind: kind,
          source: 'cache_hit_l1',
          latencyMs: sw.elapsedMilliseconds,
          model: model,
        );
      }
      return memHit;
    }
    final raw = await l2.getString(cacheKey);
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final parsed = MealAnalysisResult.fromJsonString(raw);
        if (parsed.items.isNotEmpty || parsed.totalCalories > 0) {
          l1.put<MealAnalysisResult>(cacheKey, parsed);
          telemetry.recordLocalCacheHit(
            model: model,
            operation: operation,
            emitLocalTelemetry: false,
          );
          if (recordLocal) {
            LocalTelemetryService.instance.record(
              kind: kind,
              source: 'cache_hit_l2',
              latencyMs: sw.elapsedMilliseconds,
              model: model,
            );
          }
          return parsed;
        }
      } catch (e) {
        if (recordLocal) {
          LocalTelemetryService.instance.record(
            kind: kind,
            source: 'error',
            latencyMs: sw.elapsedMilliseconds,
            model: model,
            fallbackReason: 'cache_decode_error',
          );
        }
        debugPrint('VisionCacheHelper: failed to decode cached $operation ($e)');
      }
    }
    telemetry.recordLocalCacheMiss();
    return null;
  }

  static Future<void> write({
    required AiResponseCache l1,
    required AiPersistentCache l2,
    required String cacheKey,
    required String operation,
    required String model,
    required MealAnalysisResult result,
  }) async {
    l1.put<MealAnalysisResult>(cacheKey, result);
    await l2.putJson(
      cacheKey: cacheKey,
      namespace: operation,
      value: result.toMap(),
      modelId: model,
      promptVersion: promptVersion,
      ttl: ttlForOperation(operation),
    );
  }
}
