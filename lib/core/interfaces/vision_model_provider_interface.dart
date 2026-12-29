import 'dart:typed_data';
import 'package:food_tracker/core/interfaces/decision_gate_service_interface.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';

/// Contract for AI Vision models analyzing meal images, speech, and video frames.
/// Enables seamless plug-and-play decoupling for Gemini, OpenRouter, and future LLM providers.
abstract class IVisionModelProvider {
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
    bool skipDecisionGate = false,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
    bool highDetail = false,
  });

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
  });

  Future<MealAnalysisResult> analyzeSpeechMeal({
    required Uint8List audioBytes,
    String mimeType,
    String? userNotes,
    String? overrideModel,
    String? pantryContext,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
  });

  Future<MealAnalysisResult> analyzeMealText({
    required String textPrompt,
    String? overrideModel,
    String? pantryContext,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
  });

  Future<MealAnalysisResult> analyzeVideoFramesMeal({
    required List<Uint8List> frameBytesList,
    String? userNotes,
    double? dishwareDiameterCm,
    double? dishDepthCm,
    String? dishShape,
    String? pantryContext,
    String? overrideModel,
    DecisionGateResult? precomputedDecision,
    bool skipDecisionGate = false,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
    bool highDetail = false,
  });
}
