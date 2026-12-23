import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_rest_client.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';

class _PassThroughImageProcessor extends Fake implements ImageProcessingService {
  final List<int> recordedDimensions = [];

  @override
  Future<Uint8List> compressAndResizeAsync(
    Uint8List rawBytes, {
    int targetMaxDimension = 768,
    int quality = 85,
  }) async {
    recordedDimensions.add(targetMaxDimension);
    return rawBytes;
  }
}

class _InMemorySecureStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> _data = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _data[key];
}

void main() {
  const sampleMealJson = '''
{
  "razonamiento_volumetrico": "Plato mediano con porción de pollo y arroz.",
  "plato": "Pollo con arroz",
  "porcentaje_certeza": 88,
  "margen_error_kcal": 40,
  "items": [
    {
      "alimento": "Pechuga de pollo",
      "gramos_estimados": 150,
      "calorias": 240,
      "proteinas_g": 45,
      "carbohidratos_g": 0,
      "grasas_g": 5
    }
  ]
}
''';

  setUp(() {
    SecureStorageService.setMockInstance(SecureStorageService.withStorage(_InMemorySecureStorage()));
  });

  tearDown(() {
    SecureStorageService.resetInstance();
  });

  group('OpenAiCompatibleVisionService', () {
    test('analyzeMealPhoto sends image_url data URI, caches response, and never hits Decision Gate', () async {
      var httpCalls = 0;
      final requestedUrls = <String>[];
      final cache = AiResponseCache();
      final telemetry = AiCacheTelemetry();

      final mockHttp = MockClient((request) async {
        httpCalls++;
        requestedUrls.add(request.url.toString());
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final messages = body['messages'] as List<dynamic>;
        final userContent = (messages[1] as Map<String, dynamic>)['content'] as List<dynamic>;
        final imageBlock = userContent[1] as Map<String, dynamic>;
        expect(imageBlock['type'], equals('image_url'));
        expect((imageBlock['image_url'] as Map<String, dynamic>)['url'].toString(), startsWith('data:image/jpeg;base64,'));

        return http.Response(
          jsonEncode({
            'choices': [
              {'message': {'content': sampleMealJson}},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = OpenAiCompatibleVisionService(
        provider: AiInferenceProvider.openRouter,
        apiKey: 'sk-or-key',
        modelName: 'google/gemini-2.5-flash',
        restClient: OpenAiCompatibleRestClient(client: mockHttp, telemetry: telemetry),
        responseCache: cache,
        telemetry: telemetry,
        imageProcessor: _PassThroughImageProcessor(),
      );

      final image = Uint8List.fromList([1, 2, 3, 4]);
      final first = await service.analyzeMealPhoto(rawImageBytes: image, userContext: 'Almuerzo');
      final second = await service.analyzeMealPhoto(rawImageBytes: image, userContext: 'Almuerzo');

      expect(first.dishName, equals('Pollo con arroz'));
      expect(first.items.single.name, equals('Pechuga de pollo'));
      expect(identical(first, second), isTrue);
      expect(httpCalls, equals(1));
      expect(requestedUrls.every((u) => !u.contains('/decisions')), isTrue);
      expect(telemetry.localCacheHits, equals(1));
    });

    test('supports multi-angle video frames (capped at 3), text, speech input_audio, and substitution', () async {
      final capturedBodies = <Map<String, dynamic>>[];

      final mockHttp = MockClient((request) async {
        capturedBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({
            'choices': [
              {'message': {'content': sampleMealJson}},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = OpenAiCompatibleVisionService(
        provider: AiInferenceProvider.openCodeGo,
        apiKey: 'oc-go-key',
        restClient: OpenAiCompatibleRestClient(client: mockHttp, telemetry: AiCacheTelemetry()),
        responseCache: AiResponseCache(),
        telemetry: AiCacheTelemetry(),
        imageProcessor: _PassThroughImageProcessor(),
      );

      await service.analyzeVideoFramesMeal(
        frameBytesList: [
          Uint8List.fromList([1]),
          Uint8List.fromList([2]),
          Uint8List.fromList([3]),
          Uint8List.fromList([4]),
        ],
      );
      final multiContent = ((capturedBodies.last['messages'] as List)[1] as Map)['content'] as List;
      expect(multiContent.where((p) => (p as Map)['type'] == 'image_url').length, equals(3));

      await service.analyzeMealText(textPrompt: '2 huevos y avena');
      final textUser = (capturedBodies.last['messages'] as List)[1] as Map;
      expect(textUser['content'], isA<String>());

      await service.analyzeSpeechMeal(
        audioBytes: Uint8List.fromList([9, 8, 7]),
        mimeType: 'audio/wav',
      );
      final speechContent = ((capturedBodies.last['messages'] as List)[1] as Map)['content'] as List;
      final audioPart = speechContent[1] as Map<String, dynamic>;
      expect(audioPart['type'], equals('input_audio'));
      expect((audioPart['input_audio'] as Map<String, dynamic>)['format'], equals('wav'));

      await service.reanalyzeWithIngredientSubstitution(
        rawImageBytes: Uint8List.fromList([5, 6]),
        currentItems: [
          FoodItem(name: 'Arroz blanco', estimatedGrams: 150, calories: 195, protein: 4, carbs: 42, fat: 0.5),
        ],
        oldIngredient: 'Arroz blanco',
        newIngredient: 'Quinoa',
      );
      expect(capturedBodies, hasLength(4));
    });

    test('highDetail resizes primary photo/frame to 1024px while secondary frames stay 768px', () async {
      final processor = _PassThroughImageProcessor();
      final mockHttp = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'choices': [
              {'message': {'content': sampleMealJson}},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = OpenAiCompatibleVisionService(
        provider: AiInferenceProvider.openRouter,
        apiKey: 'sk-or-key',
        restClient: OpenAiCompatibleRestClient(client: mockHttp, telemetry: AiCacheTelemetry()),
        responseCache: AiResponseCache(),
        telemetry: AiCacheTelemetry(),
        imageProcessor: processor,
      );

      await service.analyzeMealPhoto(
        rawImageBytes: Uint8List.fromList([1, 2, 3]),
        highDetail: true,
      );
      expect(processor.recordedDimensions, equals([1024]));

      processor.recordedDimensions.clear();
      await service.analyzeVideoFramesMeal(
        frameBytesList: [
          Uint8List.fromList([1]),
          Uint8List.fromList([2]),
          Uint8List.fromList([3]),
        ],
        highDetail: true,
      );
      expect(processor.recordedDimensions, equals([1024, 768, 768]));
    });

    test('interleaves localized ES/EN angle labels for >=2 frames and omits for 1 frame', () async {
      final capturedBodies = <Map<String, dynamic>>[];
      final mockHttp = MockClient((request) async {
        capturedBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({
            'choices': [
              {'message': {'content': sampleMealJson}},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = OpenAiCompatibleVisionService(
        provider: AiInferenceProvider.openRouter,
        apiKey: 'sk-or-key',
        restClient: OpenAiCompatibleRestClient(client: mockHttp, telemetry: AiCacheTelemetry()),
        responseCache: AiResponseCache(),
        telemetry: AiCacheTelemetry(),
        imageProcessor: _PassThroughImageProcessor(),
      );

      final frames = [Uint8List.fromList([1]), Uint8List.fromList([2]), Uint8List.fromList([3])];
      await service.analyzeVideoFramesMeal(frameBytesList: frames, language: 'es');
      var content = ((capturedBodies.last['messages'] as List)[1] as Map)['content'] as List;
      expect(content.length, equals(7));
      expect((content[1] as Map)['text'], equals('[Ángulo 1: vista cenital principal]'));
      expect((content[2] as Map)['type'], equals('image_url'));
      expect((content[3] as Map)['text'], equals('[Ángulo 2: vista lateral / altura]'));
      expect((content[4] as Map)['type'], equals('image_url'));
      expect((content[5] as Map)['text'], equals('[Ángulo 3: detalle cercano]'));
      expect((content[6] as Map)['type'], equals('image_url'));

      await service.analyzeVideoFramesMeal(frameBytesList: frames, language: 'en');
      content = ((capturedBodies.last['messages'] as List)[1] as Map)['content'] as List;
      expect((content[1] as Map)['text'], equals('[Angle 1: primary top-down view]'));
      expect((content[3] as Map)['text'], equals('[Angle 2: side view / height]'));
      expect((content[5] as Map)['text'], equals('[Angle 3: close-up detail]'));

      await service.analyzeVideoFramesMeal(frameBytesList: [Uint8List.fromList([1])], language: 'es');
      content = ((capturedBodies.last['messages'] as List)[1] as Map)['content'] as List;
      expect(content.length, equals(2));
      expect((content[1] as Map)['type'], equals('image_url'));
    });
  });
}
