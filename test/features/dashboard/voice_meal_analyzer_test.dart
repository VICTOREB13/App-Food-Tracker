import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/dashboard/widgets/voice/voice_meal_analyzer.dart';
import 'package:food_tracker/features/food_entry/meal_controller.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';

class _FakeSecureStore extends Fake implements FlutterSecureStorage {
  final Map<String, String> values = {};

  @override
  Future<String?> read({
    required String key, AppleOptions? iOptions, AndroidOptions? aOptions,
    LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions,
  }) async => values[key];
}

class _FakeTextVision extends Fake implements GeminiVisionService {
  String? lastPrompt;

  @override
  Future<MealAnalysisResult> analyzeMealText({
    required String textPrompt,
    String? overrideModel,
    String? pantryContext,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
  }) async {
    lastPrompt = textPrompt;
    return MealAnalysisResult(
      dishName: 'Huevos revueltos',
      items: [FoodItem(name: 'Huevo', estimatedGrams: 120, calories: 180, protein: 14, carbs: 1, fat: 13)],
      totalCalories: 180,
      totalProtein: 14,
      totalCarbs: 1,
      totalFat: 13,
      rawJson: '{}',
    );
  }
}

class _FakeMealController extends Fake implements MealController {
  Meal? savedMeal;
  @override
  DateTime get selectedDate => DateTime(2026, 12, 27);
  @override
  Future<void> addMeal(Meal meal) async => savedMeal = meal;
}

void main() {
  group('VoiceMealAnalyzer provider parity tests', () {
    tearDown(() {
      SecureStorageService.resetInstance();
      MealController.resetInstance();
    });

    test('throws provider-specific error when OpenRouter key is missing', () async {
      final store = _FakeSecureStore()
        ..values['ai_inference_provider'] = AiInferenceProvider.openRouter.storageValue;
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(store));

      await expectLater(
        () => VoiceMealAnalyzer.analyzeAndSave(
          text: 'Dos huevos',
          mealType: 'Desayuno',
          effectiveLanguage: 'en',
          voiceDictationLabel: 'Voice',
          missingApiKeyMessage: 'Gemini missing',
        ),
        throwsA(predicate((e) => e.toString().contains('OpenRouter'))),
      );
    });

    test('uses configured non-Gemini provider key when resolving config', () async {
      final store = _FakeSecureStore()
        ..values['ai_inference_provider'] = AiInferenceProvider.openRouter.storageValue
        ..values['openrouter_api_key'] = 'or-key-123';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(store));
      final mealCtrl = _FakeMealController();
      MealController.setMockInstance(mealCtrl);
      final vision = _FakeTextVision();

      final saved = await VoiceMealAnalyzer.analyzeAndSave(
        text: 'Dos huevos',
        mealType: 'Desayuno',
        effectiveLanguage: 'es',
        voiceDictationLabel: 'Voz',
        missingApiKeyMessage: 'Gemini missing',
        visionService: vision,
      );

      expect(vision.lastPrompt, equals('Dos huevos'));
      expect(saved.name, equals('Huevos revueltos'));
      expect(mealCtrl.savedMeal?.name, equals('Huevos revueltos'));
    });
  });
}
