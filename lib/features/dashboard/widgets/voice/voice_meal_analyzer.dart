import 'dart:convert';
import 'dart:typed_data';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/features/food_entry/services/analysis_provider_helper.dart';

typedef VoiceVisionFactory = GeminiVisionService Function({
  required String apiKey,
  required String modelName,
  String? masterPrompt,
});

/// Coordinates BYOK config lookup, provider-aware audio/text analysis, and meal persistence
/// for the Wavelogs dictation bottom sheet.
class VoiceMealAnalyzer {
  VoiceMealAnalyzer._();

  static Future<Meal> analyzeAndSave({
    required String text,
    required String mealType,
    required String effectiveLanguage,
    required String voiceDictationLabel,
    required String missingApiKeyMessage,
    Uint8List? audioBytes,
    String audioMimeType = 'audio/m4a',
    GeminiVisionService? visionService,
    VoiceVisionFactory? visionFactory,
  }) async {
    final trimmedText = text.trim();
    final storage = SecureStorageService.instance;
    final activeProvider = await storage.getAiInferenceProvider();
    final apiKey = await storage.getApiKeyForProvider(activeProvider);
    if (apiKey == null || apiKey.trim().isEmpty) {
      if (activeProvider == AiInferenceProvider.gemini) {
        throw Exception(missingApiKeyMessage);
      }
      final isEn = effectiveLanguage.toLowerCase().startsWith('en');
      throw Exception(
        isEn
            ? 'Configure your ${activeProvider.displayName} API key in Settings.'
            : 'Configura tu API Key de ${activeProvider.displayName} en Ajustes.',
      );
    }

    final config = await AnalysisProviderHelper.resolve(storage: storage);
    String? pantryCtx;
    try {
      final raw = await DatabaseService.instance.getRelevantPantryPromptContext(
        contextHint: trimmedText.isNotEmpty ? trimmedText : null,
      );
      if (raw.trim().isNotEmpty) pantryCtx = raw;
    } catch (_) {}

    final MealAnalysisResult analysis;
    if (audioBytes != null && audioBytes.isNotEmpty) {
      final notes = trimmedText.isNotEmpty ? trimmedText : null;
      if (visionService != null) {
        analysis = await visionService.analyzeSpeechMeal(
          audioBytes: audioBytes,
          mimeType: audioMimeType,
          userNotes: notes,
          pantryContext: pantryCtx,
          thinkingLevel: config.thinkingLevel,
          maxOutputTokens: config.maxOutputTokens,
          language: effectiveLanguage,
        );
      } else if (visionFactory != null) {
        final service = visionFactory(
          apiKey: config.apiKey,
          modelName: config.effectiveModel,
          masterPrompt: config.masterPrompt,
        );
        analysis = await service.analyzeSpeechMeal(
          audioBytes: audioBytes,
          mimeType: audioMimeType,
          userNotes: notes,
          pantryContext: pantryCtx,
          thinkingLevel: config.thinkingLevel,
          maxOutputTokens: config.maxOutputTokens,
          language: effectiveLanguage,
        );
      } else if (config.provider.isOpenAiCompatible) {
        final provider = OpenAiCompatibleVisionService(
          provider: config.provider,
          apiKey: config.apiKey,
          modelName: config.effectiveModel,
          masterPrompt: config.masterPrompt,
        );
        analysis = await provider.analyzeSpeechMeal(
          audioBytes: audioBytes,
          mimeType: audioMimeType,
          userNotes: notes,
          pantryContext: pantryCtx,
          thinkingLevel: config.thinkingLevel,
          maxOutputTokens: config.maxOutputTokens,
          language: effectiveLanguage,
        );
      } else {
        final service = GeminiVisionService(
          apiKey: config.apiKey,
          modelName: config.effectiveModel,
          masterPrompt: config.masterPrompt,
        );
        analysis = await service.analyzeSpeechMeal(
          audioBytes: audioBytes,
          mimeType: audioMimeType,
          userNotes: notes,
          pantryContext: pantryCtx,
          thinkingLevel: config.thinkingLevel,
          maxOutputTokens: config.maxOutputTokens,
          language: effectiveLanguage,
        );
      }
    } else if (visionService != null) {
      analysis = await visionService.analyzeMealText(
        textPrompt: trimmedText,
        pantryContext: pantryCtx,
        thinkingLevel: config.thinkingLevel,
        maxOutputTokens: config.maxOutputTokens,
        language: effectiveLanguage,
      );
    } else if (visionFactory != null) {
      final service = visionFactory(
        apiKey: config.apiKey,
        modelName: config.effectiveModel,
        masterPrompt: config.masterPrompt,
      );
      analysis = await service.analyzeMealText(
        textPrompt: trimmedText,
        pantryContext: pantryCtx,
        thinkingLevel: config.thinkingLevel,
        maxOutputTokens: config.maxOutputTokens,
        language: effectiveLanguage,
      );
    } else if (config.provider.isOpenAiCompatible) {
      final provider = OpenAiCompatibleVisionService(
        provider: config.provider,
        apiKey: config.apiKey,
        modelName: config.effectiveModel,
        masterPrompt: config.masterPrompt,
      );
      analysis = await provider.analyzeMealText(
        textPrompt: trimmedText,
        pantryContext: pantryCtx,
        thinkingLevel: config.thinkingLevel,
        maxOutputTokens: config.maxOutputTokens,
        language: effectiveLanguage,
      );
    } else {
      final service = GeminiVisionService(
        apiKey: config.apiKey,
        modelName: config.effectiveModel,
        masterPrompt: config.masterPrompt,
      );
      analysis = await service.analyzeMealText(
        textPrompt: trimmedText,
        pantryContext: pantryCtx,
        thinkingLevel: config.thinkingLevel,
        maxOutputTokens: config.maxOutputTokens,
        language: effectiveLanguage,
      );
    }

    final mealDate = MealController.instance.selectedDate;
    final mealNotes = trimmedText.isNotEmpty
        ? '$voiceDictationLabel: "$trimmedText"'
        : voiceDictationLabel;
    final rawBreakdown = json.encode(analysis.toMap());
    final baseMeal = Meal(
      name: analysis.dishName,
      mealType: mealType,
      date: mealDate,
      calories: analysis.totalCalories,
      protein: analysis.totalProtein,
      carbs: analysis.totalCarbs,
      fat: analysis.totalFat,
      notes: mealNotes,
      aiBreakdownJson: rawBreakdown,
    );
    final meal = analysis.items.isNotEmpty
        ? baseMeal.recalculateFromItems(analysis.items)
        : baseMeal;
    await MealController.instance.addMeal(meal);
    return meal;
  }
}
