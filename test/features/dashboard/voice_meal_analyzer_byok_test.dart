import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/ports/ai_vision_port.dart';
import 'package:food_tracker/core/services/ai/ai_vision_provider_factory.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/dashboard/widgets/voice/voice_meal_analyzer.dart';
import 'package:food_tracker/features/food_entry/food_entry.controller.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';

class _Store extends Fake implements FlutterSecureStorage {
  final Map<String, String> values = {};
  @override
  Future<String?> read({
    required String key, AppleOptions? iOptions, AndroidOptions? aOptions,
    LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions,
  }) async => values[key];
}

class _FakeProvider extends Fake implements IVisionModelProvider {
  String? lastPrompt;
  Uint8List? lastAudioBytes;

  @override
  Future<MealAnalysisResult> analyzeSpeechMeal({
    required Uint8List audioBytes, String mimeType = 'audio/mp3', String? userNotes,
    String? overrideModel, String? pantryContext, String? thinkingLevel,
    int? maxOutputTokens, String language = 'es',
  }) async {
    lastAudioBytes = audioBytes;
    return MealAnalysisResult(
      dishName: 'Avena con plátano',
      items: [FoodItem(name: 'Avena', estimatedGrams: 80, calories: 300, protein: 10, carbs: 54, fat: 5)],
      totalCalories: 300, totalProtein: 10, totalCarbs: 54, totalFat: 5, rawJson: '{}',
    );
  }

  @override
  Future<MealAnalysisResult> analyzeMealText({
    required String textPrompt, String? overrideModel, String? pantryContext,
    String? thinkingLevel, int? maxOutputTokens, String language = 'es',
  }) async {
    lastPrompt = textPrompt;
    return MealAnalysisResult(
      dishName: 'Huevos revueltos',
      items: [FoodItem(name: 'Huevo', estimatedGrams: 120, calories: 180, protein: 14, carbs: 1, fat: 13)],
      totalCalories: 180, totalProtein: 14, totalCarbs: 1, totalFat: 13, rawJson: '{}',
    );
  }
}

class _Factory extends Fake implements AiVisionProviderFactory {
  final IVisionModelProvider target;
  AiInferenceProvider? lastProvider;
  String? lastApiKey;
  _Factory(this.target);

  @override
  Future<IVisionModelProvider> resolveActiveProvider({String? overrideModel, String? overrideMasterPrompt}) async {
    final s = SecureStorageService.instance;
    final p = await s.getAiInferenceProvider();
    return createProvider(provider: p, apiKey: await s.getApiKeyForProvider(p) ?? '');
  }

  @override
  IVisionModelProvider createProvider({
    required AiInferenceProvider provider, required String apiKey, String? modelName, String? masterPrompt,
  }) {
    lastProvider = provider;
    lastApiKey = apiKey;
    return target;
  }
}

class _UnsupportedAudioPort extends Fake implements IAiVisionPort {
  int speechCalls = 0;
  @override
  Future<MealAnalysisResult> analyzeSpeechMeal({
    required Uint8List audioBytes, String mimeType = 'audio/m4a', String? userNotes,
    String? overrideModel, String? pantryContext, String? thinkingLevel,
    int? maxOutputTokens, String language = 'es',
  }) async {
    speechCalls++;
    throw UnsupportedError('input_audio is not supported by this model');
  }
}

class _MealCtrl extends Fake implements FoodEntryController {
  Meal? savedMeal;
  @override
  DateTime get selectedDate => DateTime(2026, 12, 27);
  @override
  Future<void> upsertMeal(Meal meal) async => savedMeal = meal;
}

void main() {
  group('VoiceMealAnalyzer BYOK routing tests', () {
    tearDown(() {
      SecureStorageService.resetInstance();
      FoodEntryController.resetInstance();
    });

    test('routes text via AiVisionProviderFactory for OpenAI-compatible provider', () async {
      final store = _Store()
        ..values['ai_inference_provider'] = AiInferenceProvider.openRouter.storageValue
        ..values['openrouter_api_key'] = 'or-key-text';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(store));
      final ctrl = _MealCtrl();
      FoodEntryController.setMockInstance(ctrl);
      final provider = _FakeProvider();
      final factory = _Factory(provider);

      final saved = await VoiceMealAnalyzer.analyzeAndSave(
        text: 'Arroz con pollo', mealType: 'Almuerzo', effectiveLanguage: 'en',
        voiceDictationLabel: 'Voice', missingApiKeyMessage: 'Gemini missing',
        providerFactory: factory,
      );
      expect(factory.lastProvider, equals(AiInferenceProvider.openRouter));
      expect(factory.lastApiKey, equals('or-key-text'));
      expect(provider.lastPrompt, equals('Arroz con pollo'));
      expect(saved.name, equals('Huevos revueltos'));
    });

    test('routes audio via AiVisionProviderFactory for OpenAI-compatible provider', () async {
      final store = _Store()
        ..values['ai_inference_provider'] = AiInferenceProvider.openRouter.storageValue
        ..values['openrouter_api_key'] = 'or-key-audio';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(store));
      FoodEntryController.setMockInstance(_MealCtrl());
      final provider = _FakeProvider();
      final factory = _Factory(provider);
      final audio = Uint8List.fromList([7, 8, 9]);

      final saved = await VoiceMealAnalyzer.analyzeAndSave(
        text: '', mealType: 'Desayuno', effectiveLanguage: 'es',
        voiceDictationLabel: 'Voz', missingApiKeyMessage: 'Gemini missing',
        audioBytes: audio, providerFactory: factory,
      );
      expect(factory.lastProvider, equals(AiInferenceProvider.openRouter));
      expect(provider.lastAudioBytes, equals(audio));
      expect(saved.name, equals('Avena con plátano'));
    });

    test('fails cleanly when OpenAI-compatible audio is unsupported', () async {
      final store = _Store()
        ..values['ai_inference_provider'] = AiInferenceProvider.openRouter.storageValue
        ..values['openrouter_api_key'] = 'or-key-audio';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(store));
      final ctrl = _MealCtrl();
      FoodEntryController.setMockInstance(ctrl);
      final port = _UnsupportedAudioPort();

      await expectLater(
        () => VoiceMealAnalyzer.analyzeAndSave(
          text: '', mealType: 'Desayuno', effectiveLanguage: 'en',
          voiceDictationLabel: 'Voice', missingApiKeyMessage: 'Gemini missing',
          audioBytes: Uint8List.fromList([1, 2, 3]), visionPort: port,
        ),
        throwsA(predicate((e) => e.toString().contains('OpenRouter') && e.toString().contains('does not support audio input'))),
      );
      expect(port.speechCalls, equals(1));
      expect(ctrl.savedMeal, isNull);
    });

    test('boundary validation and invariant: empty transcript with missing key never saves', () async {
      final store = _Store()
        ..values['ai_inference_provider'] = AiInferenceProvider.openRouter.storageValue;
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(store));
      final ctrl = _MealCtrl();
      FoodEntryController.setMockInstance(ctrl);
      final invalid = '   ';
      final invariant = ctrl.savedMeal;

      await expectLater(
        () => VoiceMealAnalyzer.analyzeAndSave(
          text: invalid,
          mealType: 'Snack',
          effectiveLanguage: 'en',
          voiceDictationLabel: 'Voice',
          missingApiKeyMessage: 'Missing key',
        ),
        throwsA(isA<Exception>()),
      );
      expect(invariant, isNull);
      expect(ctrl.savedMeal, isNull);
    });
  });
}
