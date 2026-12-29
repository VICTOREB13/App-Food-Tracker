import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/ai_cache_dao.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/ai_persistent_cache.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/core/services/ai/gemini_cache_service.dart';
import 'package:food_tracker/core/services/ai/gemini_model_service.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_model_service.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_rest_client.dart';
import 'package:food_tracker/core/services/nutrition/ml_kit_service.dart';
import 'package:food_tracker/core/services/nutrition/nutrition_label_scanner_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import '../../../support/fake_secure_storage.dart';

class _PassImg extends Fake implements ImageProcessingService {
  @override
  Future<Uint8List> compressAndResizeAsync(Uint8List rawBytes, {int targetMaxDimension = 768, int quality = 74}) async => rawBytes;
}

class _NullMlKit extends Fake implements MlKitService {
  @override
  Future<MlKitOcrResult?> ocrFromBytes(Uint8List bytes) async => null;
}

class _SpyGate extends Fake implements DecisionGateService {
  int callCount = 0;
  @override
  Future<DecisionGateResult> evaluatePhoto({required Uint8List photoBytes, String? userNotes, Uint8List? gateImageBytes, String? gateImagePath}) async {
    callCount++;
    return const DecisionGateResult(isFood: true, imageQuality: 'high', dishComplexity: 'simple', mealCategory: 'lunch');
  }
}

String _mealJsonResponse(String dish) => jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {
                'text': jsonEncode({
                  'razonamiento_volumetrico': 'Test',
                  'plato': dish,
                  'items': [
                    {'alimento': dish, 'gramos_estimados': 150, 'calorias': 250, 'proteinas_g': 25, 'carbohidratos_g': 10, 'grasas_g': 8}
                  ],
                })
              }
            ]
          }
        }
      ]
    });

void main() {
  late Database db;
  late AiPersistentCache persistentCache;
  late SecureStorageService secureStorage;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await databaseFactoryFfiNoIsolate.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: 1, singleInstance: false, onCreate: (d, _) => DatabaseSchema.createAllTables(d)),
    );
    DatabaseService.instance.setDatabaseForTesting(db);
    persistentCache = AiPersistentCache(dao: AiCacheDao(() async => db));
    AiPersistentCache.setMockInstance(persistentCache);
    final raw = FakeSecureStorage()..data['gemini_api_key'] = 'AIzaKey';
    secureStorage = SecureStorageService.withStorage(raw);
    SecureStorageService.setMockInstance(secureStorage);
  });

  tearDown(() async {
    AiPersistentCache.setMockInstance(null);
    AiResponseCache.instance.clear();
    SecureStorageService.resetInstance();
    await DatabaseService.instance.closeForTesting();
  });

  test('GeminiCacheService persists signature & cache name in SharedPreferences across instances', () async {
    var postCalls = 0;
    var deleteCalls = 0;
    final client = MockClient((req) async {
      if (req.method == 'POST') {
        postCalls++;
        return http.Response(jsonEncode({'name': 'cachedContents/persisted_1'}), 200);
      }
      deleteCalls++;
      return http.Response('', 200);
    });
    final rest = GeminiRestClient(client: client);
    final firstInstance = GeminiCacheService(restClient: rest, secureStorage: secureStorage, minTokensForCache: 5);
    final name1 = await firstInstance.getOrCreateCachedContext(
      model: 'gemini-3.8-flash', systemInstruction: 'Rules', masterPrompt: 'User goals', pantryContext: 'Oats',
    );
    expect(name1, equals('cachedContents/persisted_1'));
    expect(postCalls, equals(1));

    // Simulate cold app restart with a brand new GeminiCacheService instance.
    final restartedInstance = GeminiCacheService(restClient: rest, secureStorage: secureStorage, minTokensForCache: 5);
    final name2 = await restartedInstance.getOrCreateCachedContext(
      model: 'gemini-3.8-flash', systemInstruction: 'Rules', masterPrompt: 'User goals', pantryContext: 'Oats',
    );
    expect(name2, equals('cachedContents/persisted_1'));
    expect(postCalls, equals(1));

    await restartedInstance.purgeActiveCache();
    expect(deleteCalls, equals(1));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('gemini_ctx_cache_name'), isNull);
  });

  test('DecisionGateService caches non-failOpen results in ai_cache and skips failOpen caching', () async {
    var httpCalls = 0;
    final client = MockClient((_) async {
      httpCalls++;
      if (httpCalls == 1) return http.Response('error', 500);
      return http.Response(jsonEncode({
        'answers': {
          'is_food': {'noul': 0.96},
          'image_quality': {'choice': 'high'},
          'dish_complexity': {'choice': 'simple'},
          'meal_category': {'choice': 'lunch'},
        }
      }), 200);
    });
    final gate = DecisionGateService(
      restClient: GeminiRestClient(client: client),
      secureStorage: secureStorage,
      imageProcessor: _PassImg(),
      persistentCache: persistentCache,
    );
    final photo = Uint8List.fromList([0xFF, 0xD8, 1, 2, 3, 4]);

    final failOpen = await gate.evaluatePhoto(photoBytes: photo);
    expect(failOpen.failOpen, isTrue);

    final fresh = await gate.evaluatePhoto(photoBytes: photo);
    expect(fresh.failOpen, isFalse);
    expect(httpCalls, equals(2));

    final cached = await gate.evaluatePhoto(photoBytes: photo);
    expect(cached.isFood, isTrue);
    expect(httpCalls, equals(2));
  });

  test('GeminiVisionService caches speech, text, substitution in ai_cache and tunes lightweight calls', () async {
    var httpCalls = 0;
    final capturedConfigs = <Map<String, dynamic>>[];
    final client = MockClient((req) async {
      httpCalls++;
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      capturedConfigs.add(body['generationConfig'] as Map<String, dynamic>);
      return http.Response(_mealJsonResponse('Pollo'), 200);
    });
    final rest = GeminiRestClient(client: client);
    final v1 = GeminiVisionService(
      apiKey: 'k', restClient: rest, responseCache: AiResponseCache(),
      persistentCache: persistentCache, telemetry: AiCacheTelemetry(), imageProcessor: _PassImg(),
    );
    final v2 = GeminiVisionService(
      apiKey: 'k', restClient: rest, responseCache: AiResponseCache(),
      persistentCache: persistentCache, telemetry: AiCacheTelemetry(), imageProcessor: _PassImg(),
    );

    await v1.analyzeMealText(textPrompt: 'Dos huevos revueltos');
    await v2.analyzeMealText(textPrompt: 'Dos huevos revueltos');
    expect(httpCalls, equals(1));
    expect(capturedConfigs.first['maxOutputTokens'], equals(2048));
    expect(capturedConfigs.first['thinkingConfig'], equals({'thinkingLevel': 'LOW'}));

    final audio = Uint8List.fromList([9, 8, 7, 6]);
    await v1.analyzeSpeechMeal(audioBytes: audio, userNotes: 'Almuerzo');
    await v2.analyzeSpeechMeal(audioBytes: audio, userNotes: 'Almuerzo');
    expect(httpCalls, equals(2));

    final img = Uint8List.fromList([0xFF, 0xD8, 5, 6, 7]);
    final items = [FoodItem(name: 'Arroz', estimatedGrams: 120, calories: 160, protein: 3, carbs: 35, fat: 0.5)];
    await v1.reanalyzeWithIngredientSubstitution(rawImageBytes: img, currentItems: items, oldIngredient: 'Arroz', newIngredient: 'Quinoa');
    await v2.reanalyzeWithIngredientSubstitution(rawImageBytes: img, currentItems: items, oldIngredient: 'Arroz', newIngredient: 'Quinoa');
    expect(httpCalls, equals(3));
    expect(capturedConfigs.last['maxOutputTokens'], equals(2048));
    expect(capturedConfigs.last['thinkingConfig'], equals({'thinkingLevel': 'LOW'}));
  });

  test('NutritionLabelScannerService caches scanned label in persistent ai_cache', () async {
    var httpCalls = 0;
    final client = MockClient((_) async {
      httpCalls++;
      return http.Response(jsonEncode({
        'candidates': [
          {'content': {'parts': [{'text': jsonEncode({
            'nombre_producto': 'Avena', 'calorias': 150, 'proteinas': 5, 'carbohidratos': 27, 'grasas': 3,
          })}]}}
        ]
      }), 200);
    });
    final scanner = NutritionLabelScannerService(
      apiKey: 'k', restClient: GeminiRestClient(client: client),
      mlKitService: _NullMlKit(), persistentCache: persistentCache,
    );
    final img = Uint8List.fromList([0xFF, 0xD8, 42, 43]);
    final first = await scanner.scanNutritionLabel(imageBytes: img);
    final second = await scanner.scanNutritionLabel(imageBytes: img);
    expect(first?.name, equals('Avena'));
    expect(second?.name, equals('Avena'));
    expect(httpCalls, equals(1));
  });

  test('Gemini and OpenRouter /models catalogs hit 24h persistent ai_cache and respect forceRefresh', () async {
    var geminiCalls = 0;
    final geminiClient = MockClient((_) async {
      geminiCalls++;
      return http.Response(jsonEncode({
        'models': [{'name': 'models/gemini-3.8-flash', 'displayName': 'Gemini 3.8 Flash', 'supportedGenerationMethods': ['generateContent'], 'inputModalities': ['TEXT', 'IMAGE']}]
      }), 200);
    });
    final geminiSvc = GeminiModelService(client: geminiClient, persistentCache: persistentCache);
    expect(await geminiSvc.fetchAvailableModels('key-1'), hasLength(1));
    expect(await geminiSvc.fetchAvailableModels('key-1'), hasLength(1));
    expect(geminiCalls, equals(1));
    await geminiSvc.fetchAvailableModels('key-1', forceRefresh: true);
    expect(geminiCalls, equals(2));

    var orCalls = 0;
    final orClient = MockClient((_) async {
      orCalls++;
      return http.Response(jsonEncode({
        'data': [{'id': 'openai/gpt-4o-mini', 'name': 'GPT-4o Mini', 'architecture': {'input_modalities': ['text', 'image']}}]
      }), 200);
    });
    final orSvc = OpenAiCompatibleModelService(restClient: OpenAiCompatibleRestClient(client: orClient), persistentCache: persistentCache);
    expect(await orSvc.fetchAvailableModels(provider: AiInferenceProvider.openRouter, apiKey: 'or-k'), hasLength(1));
    expect(await orSvc.fetchAvailableModels(provider: AiInferenceProvider.openRouter, apiKey: 'or-k'), hasLength(1));
    expect(orCalls, equals(1));
  });

  test('GeminiVisionService skipDecisionGate: true bypasses DecisionGate even with null precomputedDecision', () async {
    final spyGate = _SpyGate();
    final client = MockClient((_) async => http.Response(_mealJsonResponse('Arepa'), 200));
    final service = GeminiVisionService(
      apiKey: 'k', restClient: GeminiRestClient(client: client),
      decisionGate: spyGate, responseCache: AiResponseCache(),
      persistentCache: persistentCache, telemetry: AiCacheTelemetry(), imageProcessor: _PassImg(),
    );
    final photo = Uint8List.fromList([0xFF, 0xD8, 99, 100]);

    final single = await service.analyzeMealPhoto(rawImageBytes: photo, precomputedDecision: null, skipDecisionGate: true);
    expect(spyGate.callCount, equals(0));
    expect(single.dishName, equals('Arepa'));
    expect(single.decisionGateFailOpen, isFalse);

    await service.analyzeVideoFramesMeal(frameBytesList: [photo, Uint8List.fromList([8, 9])], precomputedDecision: null, skipDecisionGate: true);
    expect(spyGate.callCount, equals(0));
  });
}
