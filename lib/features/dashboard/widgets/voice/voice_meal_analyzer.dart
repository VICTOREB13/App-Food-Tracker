import 'dart:convert';
import 'dart:typed_data';
import 'package:food_tracker/core/adapters/gemini_ai_vision_adapter.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/ports/ai_vision_port.dart';
import 'package:food_tracker/core/services/ai/ai_error_mapper.dart';
import 'package:food_tracker/core/services/ai/ai_vision_provider_factory.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';

typedef VoiceVisionFactory = IVisionModelProvider Function({
  required String apiKey,
  required String modelName,
  String? masterPrompt,
});

/// Coordinates BYOK config lookup, provider-aware audio/text analysis via [IAiVisionPort],
/// and meal persistence for the Wavelogs dictation bottom sheet.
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
    IVisionModelProvider? visionService,
    VoiceVisionFactory? visionFactory,
    IAiVisionPort? visionPort,
    AiVisionProviderFactory? providerFactory,
  }) async {
    final trimmedText = text.trim();
    final storage = resolveService<SecureStorageService>(() => SecureStorageService.instance);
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
      final raw = await resolveService<DatabaseService>(() => DatabaseService.instance).getRelevantPantryPromptContext(
        contextHint: trimmedText.isNotEmpty ? trimmedText : null,
      );
      if (raw.trim().isNotEmpty) pantryCtx = raw;
    } catch (_) {}

    final IAiVisionPort port = visionPort ??
        (visionService != null
            ? GeminiAiVisionAdapter(visionModelProvider: visionService)
            : visionFactory != null
                ? GeminiAiVisionAdapter(
                    visionModelProvider: visionFactory(
                      apiKey: config.apiKey,
                      modelName: config.effectiveModel,
                      masterPrompt: config.masterPrompt,
                    ),
                  )
                : GeminiAiVisionAdapter(
                    providerFactory:
                        providerFactory ?? AiVisionProviderFactory(storage: storage),
                  ));

    final MealAnalysisResult analysis;
    if (audioBytes != null && audioBytes.isNotEmpty) {
      try {
        analysis = await port.analyzeSpeechMeal(
          audioBytes: audioBytes,
          mimeType: audioMimeType,
          userNotes: trimmedText.isNotEmpty ? trimmedText : null,
          pantryContext: pantryCtx,
          thinkingLevel: config.thinkingLevel,
          maxOutputTokens: config.maxOutputTokens,
          language: effectiveLanguage,
        );
      } catch (e) {
        if (config.provider.isOpenAiCompatible &&
            (e is UnsupportedError ||
                AiErrorMapper.classify(e) == AiErrorKind.unsupportedAudio)) {
          throw Exception(
            AiErrorMapper.userFriendlyErrorMessage(
              e,
              providerName: config.provider.displayName,
              language: effectiveLanguage,
            ),
          );
        }
        rethrow;
      }
    } else {
      analysis = await port.analyzeMealText(
        textPrompt: trimmedText,
        pantryContext: pantryCtx,
        thinkingLevel: config.thinkingLevel,
        maxOutputTokens: config.maxOutputTokens,
        language: effectiveLanguage,
      );
    }

    final foodEntry = resolveService<FoodEntryController>(() => FoodEntryController.instance);
    final mealDate = foodEntry.selectedDate;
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
    await foodEntry.upsertMeal(meal);
    return meal;
  }
}
