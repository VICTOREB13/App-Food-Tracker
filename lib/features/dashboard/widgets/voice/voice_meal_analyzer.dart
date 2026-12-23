import 'dart:convert';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';

typedef VoiceVisionFactory = GeminiVisionService Function({
  required String apiKey,
  required String modelName,
  String? masterPrompt,
});

/// Coordinates BYOK config lookup, Gemini text analysis, and meal persistence
/// for the Wavelogs dictation bottom sheet.
class VoiceMealAnalyzer {
  VoiceMealAnalyzer._();

  static Future<Meal> analyzeAndSave({
    required String text,
    required String mealType,
    required String effectiveLanguage,
    required String voiceDictationLabel,
    required String missingApiKeyMessage,
    GeminiVisionService? visionService,
    VoiceVisionFactory? visionFactory,
  }) async {
    final storage = SecureStorageService.instance;
    final apiKey = await storage.getGeminiApiKey();
    if (apiKey == null || apiKey.trim().isEmpty) {
      throw Exception(missingApiKeyMessage);
    }

    final selectedModel = await storage.getSelectedGeminiModel();
    final masterPrompt = await storage.getMasterPrompt();
    final thinkingLevel = await storage.getThinkingLevel();
    final maxOutputTokens = await storage.getMaxOutputTokens();
    String? pantryCtx;
    try {
      final raw = await DatabaseService.instance.pantryDao.getPantryPromptContext();
      if (raw.trim().isNotEmpty) pantryCtx = raw;
    } catch (_) {}

    final model = (selectedModel != null && selectedModel.trim().isNotEmpty)
        ? selectedModel.trim()
        : GeminiVisionService.defaultModel;
    final service = visionService ??
        (visionFactory != null
            ? visionFactory(apiKey: apiKey, modelName: model, masterPrompt: masterPrompt)
            : GeminiVisionService(apiKey: apiKey, modelName: model, masterPrompt: masterPrompt));

    final analysis = await service.analyzeMealText(
      textPrompt: text,
      pantryContext: pantryCtx,
      thinkingLevel: thinkingLevel,
      maxOutputTokens: maxOutputTokens,
      language: effectiveLanguage,
    );

    final mealDate = MealController.instance.selectedDate;
    final baseMeal = Meal(
      name: analysis.dishName,
      mealType: mealType,
      date: mealDate,
      calories: analysis.totalCalories,
      protein: analysis.totalProtein,
      carbs: analysis.totalCarbs,
      fat: analysis.totalFat,
      notes: '$voiceDictationLabel: "$text"',
      items: analysis.items,
      aiBreakdownJson: json.encode(analysis.toMap()),
    );
    final meal = analysis.items.isNotEmpty
        ? baseMeal.recalculateFromItems(analysis.items)
        : baseMeal;
    await MealController.instance.addMeal(meal);
    return meal;
  }
}
