import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/ports/ai_vision_port.dart';
import 'package:food_tracker/core/services/ai/ai_vision_provider_factory.dart';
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
  Uint8List? lastAudioBytes;
  String? lastAudioMimeType;
  String? lastUserNotes;

  @override
  Future<MealAnalysisResult> analyzeSpeechMeal({
    required Uint8List audioBytes,
    String mimeType = 'audio/mp3',
    String? userNotes,
    String? overrideModel,
    String? pantryContext,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
  }) async {
    lastAudioBytes = audioBytes;
    lastAudioMimeType = mimeType;
    lastUserNotes = userNotes;
    return MealAnalysisResult(
      dishName: 'Avena con plátano',
      items: [FoodItem(name: 'Avena', estimatedGrams: 80, calories: 300, protein: 10, carbs: 54, fat: 5)],
      totalCalories: 300,
      totalProtein: 10,
      totalCarbs: 54,
      totalFat: 5,
      rawJson: '{}',
    );
  }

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

class _RecordingFactory extends Fake implements AiVisionProviderFactory {
  final IVisionModelProvider providerToReturn;
  AiInferenceProvider? lastProvider;
  String? lastApiKey;
  String? lastModelName;

  _RecordingFactory(this.providerToReturn);

  @override
  Future<IVisionModelProvider> resolveActiveProvider({
    String? overrideModel,
    String? overrideMasterPrompt,
  }) async {
    final storage = SecureStorageService.instance;
    final provider = await storage.getAiInferenceProvider();
    final key = await storage.getApiKeyForProvider(provider) ?? '';
    final model = overrideModel ?? await storage.getModelForProvider(provider);
    return createProvider(
      provider: provider,
      apiKey: key,
      modelName: model,
      masterPrompt: overrideMasterPrompt,
    );
  }

  @override
  IVisionModelProvider createProvider({
    required AiInferenceProvider provider,
    required String apiKey,
    String? modelName,
    String? masterPrompt,
  }) {
    lastProvider = provider;
    lastApiKey = apiKey;
    lastModelName = modelName;
    return providerToReturn;
  }
}

class _UnsupportedAudioPort extends Fake implements IAiVisionPort {
  int speechCalls = 0;

  @override
  Future<MealAnalysisResult> analyzeSpeechMeal({
    required Uint8List audioBytes,
    String mimeType = 'audio/m4a',
    String? userNotes,
    String? overrideModel,
    String? pantryContext,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
  }) async {
    speechCalls++;
    throw UnsupportedError('input_audio is not supported by this model');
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

    test('routes recorded audio bytes to analyzeSpeechMeal with audio/m4a mime type', () async {
      final store = _FakeSecureStore()
        ..values['ai_inference_provider'] = AiInferenceProvider.gemini.storageValue
        ..values['gemini_api_key'] = 'gem-key-123';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(store));
      final mealCtrl = _FakeMealController();
      MealController.setMockInstance(mealCtrl);
      final vision = _FakeTextVision();
      final bytes = Uint8List.fromList([0, 1, 2, 3, 4]);

      final saved = await VoiceMealAnalyzer.analyzeAndSave(
        text: '',
        mealType: 'Desayuno',
        effectiveLanguage: 'es',
        voiceDictationLabel: 'Voz',
        missingApiKeyMessage: 'Gemini missing',
        audioBytes: bytes,
        visionService: vision,
      );

      expect(vision.lastAudioBytes, equals(bytes));
      expect(vision.lastAudioMimeType, equals('audio/m4a'));
      expect(vision.lastUserNotes, isNull);
      expect(vision.lastPrompt, isNull);
      expect(saved.name, equals('Avena con plátano'));
      expect(saved.notes, equals('Voz'));
    });

    test('empty audio bytes edge case falls back to text analysis', () async {
      final store = _FakeSecureStore()
        ..values['ai_inference_provider'] = AiInferenceProvider.gemini.storageValue
        ..values['gemini_api_key'] = 'gem-key-123';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(store));
      final mealCtrl = _FakeMealController();
      MealController.setMockInstance(mealCtrl);
      final vision = _FakeTextVision();

      final saved = await VoiceMealAnalyzer.analyzeAndSave(
        text: 'Tostada integral',
        mealType: 'Desayuno',
        effectiveLanguage: 'es',
        voiceDictationLabel: 'Voz',
        missingApiKeyMessage: 'Gemini missing',
        audioBytes: Uint8List(0),
        visionService: vision,
      );

      expect(vision.lastAudioBytes, isNull);
      expect(vision.lastPrompt, equals('Tostada integral'));
      expect(saved.name, equals('Huevos revueltos'));
    });

    test('routes text analysis through AiVisionProviderFactory for OpenAI-compatible provider', () async {
      final store = _FakeSecureStore()
        ..values['ai_inference_provider'] = AiInferenceProvider.openRouter.storageValue
        ..values['openrouter_api_key'] = 'or-key-text';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(store));
      final mealCtrl = _FakeMealController();
      MealController.setMockInstance(mealCtrl);
      final fakeProvider = _FakeTextVision();
      final factory = _RecordingFactory(fakeProvider);

      final saved = await VoiceMealAnalyzer.analyzeAndSave(
        text: 'Arroz con pollo',
        mealType: 'Almuerzo',
        effectiveLanguage: 'en',
        voiceDictationLabel: 'Voice',
        missingApiKeyMessage: 'Gemini missing',
        providerFactory: factory,
      );

      expect(factory.lastProvider, equals(AiInferenceProvider.openRouter));
      expect(factory.lastApiKey, equals('or-key-text'));
      expect(fakeProvider.lastPrompt, equals('Arroz con pollo'));
      expect(saved.name, equals('Huevos revueltos'));
    });

    test('routes audio analysis through AiVisionProviderFactory for OpenAI-compatible provider', () async {
      final store = _FakeSecureStore()
        ..values['ai_inference_provider'] = AiInferenceProvider.openRouter.storageValue
        ..values['openrouter_api_key'] = 'or-key-audio';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(store));
      final mealCtrl = _FakeMealController();
      MealController.setMockInstance(mealCtrl);
      final fakeProvider = _FakeTextVision();
      final factory = _RecordingFactory(fakeProvider);
      final audio = Uint8List.fromList([7, 8, 9]);

      final saved = await VoiceMealAnalyzer.analyzeAndSave(
        text: '',
        mealType: 'Desayuno',
        effectiveLanguage: 'es',
        voiceDictationLabel: 'Voz',
        missingApiKeyMessage: 'Gemini missing',
        audioBytes: audio,
        providerFactory: factory,
      );

      expect(factory.lastProvider, equals(AiInferenceProvider.openRouter));
      expect(fakeProvider.lastAudioBytes, equals(audio));
      expect(saved.name, equals('Avena con plátano'));
    });

    test('fails cleanly with localized error when OpenAI-compatible audio is unsupported', () async {
      final store = _FakeSecureStore()
        ..values['ai_inference_provider'] = AiInferenceProvider.openRouter.storageValue
        ..values['openrouter_api_key'] = 'or-key-audio';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(store));
      final mealCtrl = _FakeMealController();
      MealController.setMockInstance(mealCtrl);
      final unsupportedPort = _UnsupportedAudioPort();

      await expectLater(
        () => VoiceMealAnalyzer.analyzeAndSave(
          text: '',
          mealType: 'Desayuno',
          effectiveLanguage: 'en',
          voiceDictationLabel: 'Voice',
          missingApiKeyMessage: 'Gemini missing',
          audioBytes: Uint8List.fromList([1, 2, 3]),
          visionPort: unsupportedPort,
        ),
        throwsA(predicate((e) {
          final msg = e.toString();
          return msg.contains('OpenRouter') && msg.contains('does not support audio input');
        })),
      );
      expect(unsupportedPort.speechCalls, equals(1));
      expect(mealCtrl.savedMeal, isNull);
    });
  });
}
