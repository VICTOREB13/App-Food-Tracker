import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';

class _FakeSecureStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> data = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => data[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value != null) {
      data[key] = value;
    } else {
      data.remove(key);
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => data.remove(key);
}

class _DummyImageProcessor extends Fake implements ImageProcessingService {
  int callCount = 0;

  @override
  Future<Uint8List> compressAndResizeAsync(
    Uint8List bytes, {
    int targetMaxDimension = 768,
    int quality = 85,
  }) async {
    callCount++;
    return bytes;
  }
}

void main() {
  group('DecisionGateService Unit Tests', () {
    late _FakeSecureStorage fakeStorage;
    late SecureStorageService secureStorageService;
    late _DummyImageProcessor dummyImageProcessor;
    final dummyBytes = Uint8List.fromList([1, 2, 3, 4]);

    setUp(() {
      fakeStorage = _FakeSecureStorage();
      secureStorageService = SecureStorageService.withStorage(fakeStorage);
      dummyImageProcessor = _DummyImageProcessor();
    });

    test('Missing BYOK API Key triggers immediate fail-open', () async {
      final service = DecisionGateService(
        secureStorage: secureStorageService,
        imageProcessor: dummyImageProcessor,
      );

      final result = await service.evaluatePhoto(photoBytes: dummyBytes);

      expect(result.failOpen, isTrue);
      expect(result.isFood, isTrue);
      expect(result.reason, contains('API Key de Gemini no configurada'));
    });

    test('Valid photo sends POST /v1beta/decisions payload and parses answers schema', () async {
      await secureStorageService.setGeminiApiKey('AIzaSyValidKey');

      final mockClient = MockClient((request) async {
        expect(request.method, equals('POST'));
        expect(request.url.path, endsWith('/v1beta/decisions'));
        expect(request.headers['x-goog-api-key'], equals('AIzaSyValidKey'));

        final reqBody = jsonDecode(request.body) as Map<String, dynamic>;
        expect(reqBody['model'], equals('gemini-decision-2'));
        final input = reqBody['input'] as List<dynamic>;
        expect(input.first['type'], equals('image'));
        expect(input.first['mimeType'], equals('image/jpeg'));
        expect(input.last['type'], equals('text'));
        expect(input.last['text'], contains('Almuerzo completo'));

        final questions = reqBody['questions'] as Map<String, dynamic>;
        expect(questions['is_food']['type'], equals('noul'));
        expect(questions['image_quality']['type'], equals('choice'));
        expect(questions['dish_complexity']['type'], equals('choice'));
        expect(questions['meal_category']['type'], equals('choice'));

        final response = {
          'answers': {
            'is_food': {'type': 'noul', 'noul': 0.98, 'confidence': 0.98},
            'image_quality': {'type': 'choice', 'choice': 'high', 'confidence': 0.92},
            'dish_complexity': {'type': 'choice', 'choice': 'complex', 'confidence': 0.87},
            'meal_category': {'type': 'choice', 'choice': 'lunch', 'confidence': 0.91},
          },
          'usage': {'total_input_tokens': 258, 'total_output_tokens': 0},
        };
        return http.Response(jsonEncode(response), 200);
      });

      final restClient = GeminiRestClient(client: mockClient);
      final service = DecisionGateService(
        restClient: restClient,
        secureStorage: secureStorageService,
        imageProcessor: dummyImageProcessor,
      );

      final result = await service.evaluatePhoto(photoBytes: dummyBytes, userNotes: 'Almuerzo completo');

      expect(result.failOpen, isFalse);
      expect(result.isFood, isTrue);
      expect(result.imageQuality, equals('high'));
      expect(result.dishComplexity, equals('complex'));
      expect(result.mealCategory, equals('lunch'));
      expect(result.isPass, isTrue);
      expect(result.shouldWarn, isFalse);
      expect(result.recommendedThinkingLevel, equals('HIGH'));
    });

    test('Non-food noul (<0.5) in /v1beta/decisions marks shouldWarn and isPass false', () async {
      await secureStorageService.setGeminiApiKey('AIzaSyValidKey');

      final mockClient = MockClient((request) async {
        final response = {
          'answers': {
            'is_food': {'type': 'noul', 'noul': 0.12, 'confidence': 0.88},
            'image_quality': {'type': 'choice', 'choice': 'high', 'confidence': 0.9},
            'dish_complexity': {'type': 'choice', 'choice': 'simple', 'confidence': 0.8},
            'meal_category': {'type': 'choice', 'choice': 'snack', 'confidence': 0.6},
          },
        };
        return http.Response(jsonEncode(response), 200);
      });

      final service = DecisionGateService(
        restClient: GeminiRestClient(client: mockClient),
        secureStorage: secureStorageService,
        imageProcessor: dummyImageProcessor,
      );

      final result = await service.evaluatePhoto(photoBytes: dummyBytes);

      expect(result.failOpen, isFalse);
      expect(result.isFood, isFalse);
      expect(result.isPass, isFalse);
      expect(result.shouldWarn, isTrue);
      expect(result.recommendedThinkingLevel, equals('LOW'));
    });

    test('Skips redundant recompression when photoBytes is already a compact JPEG', () async {
      await secureStorageService.setGeminiApiKey('AIzaSyValidKey');
      final compactJpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);

      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'answers': {
              'is_food': {'noul': 0.95},
              'image_quality': {'choice': 'high'},
              'dish_complexity': {'choice': 'extreme'},
              'meal_category': {'choice': 'dinner'},
            },
          }),
          200,
        );
      });

      final service = DecisionGateService(
        restClient: GeminiRestClient(client: mockClient),
        secureStorage: secureStorageService,
        imageProcessor: dummyImageProcessor,
      );

      final result = await service.evaluatePhoto(photoBytes: compactJpeg);

      expect(dummyImageProcessor.callCount, equals(0));
      expect(result.dishComplexity, equals('extreme'));
      expect(result.recommendedThinkingLevel, equals('XHIGH'));
    });

    test('Candidate text with explanatory text surrounding json is parsed cleanly', () async {
      await secureStorageService.setGeminiApiKey('AIzaSyValidKey');

      final mockClient = MockClient((request) async {
        final response = {
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': 'Aquí tienes la evaluación del plato:\n```json\n{"is_food": true, "image_quality": "high", "dish_complexity": "extreme", "meal_category": "dinner"}\n```\nEspero que te sirva.'
                  }
                ]
              }
            }
          ]
        };
        return http.Response(jsonEncode(response), 200);
      });

      final service = DecisionGateService(
        restClient: GeminiRestClient(client: mockClient),
        secureStorage: secureStorageService,
        imageProcessor: dummyImageProcessor,
      );

      final result = await service.evaluatePhoto(photoBytes: dummyBytes);

      expect(result.failOpen, isFalse);
      expect(result.isFood, isTrue);
      expect(result.dishComplexity, equals('extreme'));
      expect(result.recommendedThinkingLevel, equals('XHIGH'));
    });

    test('recommendedThinkingLevel maps simple -> LOW, medium -> MEDIUM, complex -> HIGH, extreme -> XHIGH', () {
      const rSimple = DecisionGateResult(isFood: true, imageQuality: 'high', dishComplexity: 'simple', mealCategory: 'lunch');
      expect(rSimple.recommendedThinkingLevel, equals('LOW'));

      const rMed = DecisionGateResult(isFood: true, imageQuality: 'high', dishComplexity: 'medium', mealCategory: 'lunch');
      expect(rMed.recommendedThinkingLevel, equals('MEDIUM'));

      const rComp = DecisionGateResult(isFood: true, imageQuality: 'high', dishComplexity: 'complex', mealCategory: 'lunch');
      expect(rComp.recommendedThinkingLevel, equals('HIGH'));

      const rExt = DecisionGateResult(isFood: true, imageQuality: 'high', dishComplexity: 'extreme', mealCategory: 'lunch');
      expect(rExt.recommendedThinkingLevel, equals('XHIGH'));
    });

    test('Low image quality triggers warning even when is_food is true', () async {
      await secureStorageService.setGeminiApiKey('AIzaSyValidKey');

      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'is_food': true,
            'image_quality': 'low',
            'dish_complexity': 'simple',
            'meal_category': 'dinner',
          }),
          200,
        );
      });

      final service = DecisionGateService(
        restClient: GeminiRestClient(client: mockClient),
        secureStorage: secureStorageService,
        imageProcessor: dummyImageProcessor,
      );

      final result = await service.evaluatePhoto(photoBytes: dummyBytes);

      expect(result.isFood, isTrue);
      expect(result.imageQuality, equals('low'));
      expect(result.isPass, isFalse);
      expect(result.shouldWarn, isTrue);
    });

    test('Timeout exceeding 5000ms activates deterministic fail-open', () async {
      await secureStorageService.setGeminiApiKey('AIzaSyValidKey');

      final mockClient = MockClient((request) async {
        throw TimeoutException('Simulated decision gate timeout >5000ms');
      });

      final service = DecisionGateService(
        restClient: GeminiRestClient(client: mockClient),
        secureStorage: secureStorageService,
        imageProcessor: dummyImageProcessor,
      );

      final result = await service.evaluatePhoto(photoBytes: dummyBytes);

      expect(result.failOpen, isTrue);
      expect(result.isFood, isTrue);
      expect(result.isPass, isTrue);
      expect(result.reason, contains('excedido'));
    });

    test('fromDecisionsAnswers parses official probability, selected_option, argmax probabilities, and score', () {
      final official = DecisionGateResult.fromDecisionsAnswers(const {
        'is_food': {'type': 'noul', 'probability': 0.94},
        'image_quality': {'type': 'choice', 'selected_option': 'HIGH'},
        'dish_complexity': {
          'type': 'choice',
          'probabilities': {'simple': 0.05, 'medium': 0.25, 'complex': 0.65, 'extreme': 0.05},
        },
        'meal_category': {
          'type': 'choice',
          'probabilities': {'breakfast': 0.1, 'lunch': 0.8, 'dinner': 0.1},
          'choice': 'dinner',
        },
      });

      expect(official.isFood, isTrue);
      expect(official.confidence, equals(0.94));
      expect(official.toJson()['confidence'], equals(0.94));
      expect(official.imageQuality, equals('high'));
      expect(official.dishComplexity, equals('complex'));
      expect(official.mealCategory, equals('lunch'));
      expect(official.recommendedThinkingLevel, equals('HIGH'));

      expect(DecisionGateResult.extractScore({'type': 'score', 'score': 0.78}), equals(0.78));
      expect(DecisionGateResult.extractScore({'type': 'score', 'value': '4.5'}), equals(4.5));
      expect(DecisionGateResult.extractScore({'type': 'score'}), isNull);
    });
  });
}
