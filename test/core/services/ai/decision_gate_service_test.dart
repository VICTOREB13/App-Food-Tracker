import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:food_tracker/core/services/ai/decision_gate_reason.dart';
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
  final List<int> recordedDimensions = [];
  final List<int> recordedQualities = [];

  @override
  Future<Uint8List> compressAndResizeAsync(
    Uint8List bytes, {
    int targetMaxDimension = 768,
    int quality = 85,
  }) async {
    callCount++;
    recordedDimensions.add(targetMaxDimension);
    recordedQualities.add(quality);
    return bytes;
  }
}

Uint8List _minimalJpeg({required int width, required int height}) => Uint8List.fromList([
      0xFF, 0xD8,
      0xFF, 0xC0, 0x00, 0x0B, 0x08,
      (height >> 8) & 0xFF, height & 0xFF,
      (width >> 8) & 0xFF, width & 0xFF,
      0x01, 0x01, 0x11, 0x00,
      0xFF, 0xDA, 0x00, 0x02,
      0xFF, 0xD9,
    ]);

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
      expect(result.reason, equals(DecisionGateReason.missingApiKey));
    });

    test('Valid photo sends snake_case POST /v1beta/decisions payload and parses answers schema', () async {
      await secureStorageService.setGeminiApiKey('AIzaSyValidKey');

      final mockClient = MockClient((request) async {
        expect(request.method, equals('POST'));
        expect(request.url.path, endsWith('/v1beta/decisions'));
        expect(request.headers['x-goog-api-key'], equals('AIzaSyValidKey'));

        final reqBody = jsonDecode(request.body) as Map<String, dynamic>;
        expect(reqBody['model'], equals('gemini-decision-2'));
        final input = reqBody['input'] as List<dynamic>;
        expect(input.first['type'], equals('image'));
        expect(input.first['mime_type'], equals('image/jpeg'));
        expect(input.first['resolution'], equals('low'));
        expect(input.first.containsKey('mimeType'), isFalse);
        expect(input.last['type'], equals('text'));
        expect(input.last['text'], contains('User context: "Almuerzo completo"'));

        final questions = reqBody['questions'] as Map<String, dynamic>;
        expect(questions['is_food']['type'], equals('noul'));
        expect(questions['image_quality']['type'], equals('choice'));
        expect(questions['dish_complexity']['type'], equals('choice'));
        final complexityCriteria = questions['dish_complexity']['criteria'] as Map<String, dynamic>;
        expect(complexityCriteria['medium'].toString(), contains('3-4 clearly separated ingredients'));
        expect(complexityCriteria['complex'].toString(), contains('filled/occluded foods'));
        expect(complexityCriteria.containsKey('other'), isTrue);
        expect(questions['meal_category']['type'], equals('choice'));
        expect((questions['meal_category']['criteria'] as Map).containsKey('other'), isTrue);

        final response = {
          'answers': {
            'is_food': {'type': 'noul', 'noul': 0.98, 'confidence': 0.98},
            'image_quality': {'type': 'choice', 'choice': 'high', 'confidence': 0.92},
            'dish_complexity': {'type': 'choice', 'choice': 'complex', 'confidence': 0.87},
            'meal_category': {'type': 'choice', 'choice': 'lunch', 'confidence': 0.91},
          },
          'usage': {'total_input_tokens': 258, 'total_cached_tokens': 64, 'total_output_tokens': 0},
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

      expect(dummyImageProcessor.recordedDimensions, equals([512]));
      expect(dummyImageProcessor.recordedQualities, equals([70]));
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

    test('Skips redundant recompression when photoBytes is a compact <=512px JPEG and resizes >512px under 64KB', () async {
      await secureStorageService.setGeminiApiKey('AIzaSyValidKey');
      final compactJpeg = _minimalJpeg(width: 512, height: 384);
      final hugeUnder64k = _minimalJpeg(width: 2048, height: 1536);
      final service = DecisionGateService(
        restClient: GeminiRestClient(client: MockClient((_) async => http.Response(
          jsonEncode({'answers': {
            'is_food': {'noul': 0.95}, 'image_quality': {'choice': 'high'},
            'dish_complexity': {'choice': 'extreme'}, 'meal_category': {'choice': 'dinner'},
          }}), 200,
        ))),
        secureStorage: secureStorageService,
        imageProcessor: dummyImageProcessor,
      );

      final compactResult = await service.evaluatePhoto(photoBytes: compactJpeg);
      expect(dummyImageProcessor.callCount, equals(0));
      expect(compactResult.dishComplexity, equals('extreme'));
      expect(compactResult.recommendedThinkingLevel, equals('XHIGH'));

      await service.evaluatePhoto(photoBytes: hugeUnder64k);
      expect(dummyImageProcessor.callCount, equals(1));
      expect(dummyImageProcessor.recordedDimensions, equals([512]));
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

      const rOther = DecisionGateResult(isFood: true, imageQuality: 'high', dishComplexity: 'other', mealCategory: 'other');
      expect(rOther.recommendedThinkingLevel, equals('MEDIUM'));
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

    test('Timeout exceeding 6000ms activates deterministic fail-open', () async {
      await secureStorageService.setGeminiApiKey('AIzaSyValidKey');

      final mockClient = MockClient((request) async {
        throw TimeoutException('Simulated decision gate timeout >6000ms');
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
      expect(result.reason, equals(DecisionGateReason.timeout));
    });

    test('fromDecisionsAnswers prioritizes official choice/noul and falls back to argmax probabilities', () {
      final official = DecisionGateResult.fromDecisionsAnswers(const {
        'is_food': {'type': 'noul', 'noul': 0.94, 'probability': 0.1},
        'image_quality': {'type': 'choice', 'selected_option': 'HIGH'},
        'dish_complexity': {
          'type': 'choice',
          'probabilities': {'simple': 0.05, 'medium': 0.25, 'complex': 0.65, 'extreme': 0.05},
        },
        'meal_category': {
          'type': 'choice',
          'choice': 'dinner',
          'probabilities': {'breakfast': 0.1, 'lunch': 0.8, 'dinner': 0.1},
        },
      });

      expect(official.isFood, isTrue);
      expect(official.confidence, equals(0.94));
      expect(official.toJson()['confidence'], equals(0.94));
      expect(official.imageQuality, equals('high'));
      expect(official.dishComplexity, equals('complex'));
      expect(official.mealCategory, equals('dinner'));
      expect(official.recommendedThinkingLevel, equals('HIGH'));

      expect(DecisionGateResult.extractScore({'type': 'score', 'score': 0.78}), equals(0.78));
      expect(DecisionGateResult.extractScore({'type': 'score', 'value': '4.5'}), equals(4.5));
      expect(DecisionGateResult.extractScore({'type': 'score'}), isNull);
    });

    test('prompt_feedback block_reason with empty answers fails open as blocked', () async {
      await secureStorageService.setGeminiApiKey('AIzaSyValidKey');
      final mockClient = MockClient((_) async => http.Response(
            jsonEncode({'answers': {}, 'prompt_feedback': {'block_reason': 'SAFETY'}}),
            200,
          ));
      final service = DecisionGateService(
        restClient: GeminiRestClient(client: mockClient),
        secureStorage: secureStorageService,
        imageProcessor: dummyImageProcessor,
      );
      final result = await service.evaluatePhoto(photoBytes: dummyBytes);
      expect(result.failOpen, isTrue);
      expect(result.reason, equals(DecisionGateReason.blocked));
    });

    test('classifies HTTP 400/403/429/503 and SocketException into stable codes without raw JSON', () async {
      await secureStorageService.setGeminiApiKey('AIzaSyValidKey');
      final cases = <({http.Response Function() respond, String expected})>[
        (
          respond: () => http.Response('{"error":{"message":"Unknown parameter \'input[0].mimeType\'.","code":"invalid_request"}}', 400),
          expected: DecisionGateReason.invalidRequest,
        ),
        (respond: () => http.Response('forbidden', 403), expected: DecisionGateReason.authError),
        (respond: () => http.Response('quota exceeded', 429), expected: DecisionGateReason.rateLimited),
        (respond: () => http.Response('unavailable', 503), expected: DecisionGateReason.serviceUnavailable),
      ];
      for (final c in cases) {
        final service = DecisionGateService(
          restClient: GeminiRestClient(client: MockClient((_) async => c.respond())),
          secureStorage: secureStorageService,
          imageProcessor: dummyImageProcessor,
        );
        final res = await service.evaluatePhoto(photoBytes: dummyBytes);
        expect(res.failOpen, isTrue);
        expect(res.reason, equals(c.expected));
        expect(res.reason, isNot(contains('{')));
      }
      final netService = DecisionGateService(
        restClient: GeminiRestClient(client: MockClient((_) async => throw const SocketException('offline'))),
        secureStorage: secureStorageService,
        imageProcessor: dummyImageProcessor,
      );
      expect((await netService.evaluatePhoto(photoBytes: dummyBytes)).reason, equals(DecisionGateReason.networkError));
    });

    test('detects PNG mime_type from magic bytes when compression fails open', () async {
      await secureStorageService.setGeminiApiKey('AIzaSyValidKey');
      final pngBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      final mockClient = MockClient((request) async {
        final input = (jsonDecode(request.body) as Map<String, dynamic>)['input'] as List<dynamic>;
        expect(input.first['mime_type'], equals('image/png'));
        expect(input.first['resolution'], equals('low'));
        return http.Response(jsonEncode({'answers': {'is_food': {'type': 'noul', 'noul': 0.9}}}), 200);
      });
      final service = DecisionGateService(
        restClient: GeminiRestClient(client: mockClient),
        secureStorage: secureStorageService,
        imageProcessor: dummyImageProcessor,
      );
      final res = await service.evaluatePhoto(photoBytes: pngBytes);
      expect(res.failOpen, isFalse);
    });

    test('DecisionGateReason.formatForDisplay sanitizes canonical codes and legacy raw Gemini errors', () {
      const rawProductionError =
          'GeminiApiException (400): {"error":{"message":"Unknown parameter \'input[0].mimeType\'.","code":"invalid_request"}}';
      final es = DecisionGateReason.formatForDisplay(rawProductionError, isEn: false);
      final en = DecisionGateReason.formatForDisplay(rawProductionError, isEn: true);
      expect(es, equals('La evaluación rápida no pudo procesar esta foto.'));
      expect(en, equals('Quick pre-check could not process this photo.'));
      for (final msg in [es!, en!]) {
        expect(msg, isNot(contains('GeminiApiException')));
        expect(msg, isNot(contains('invalid_request')));
        expect(msg, isNot(contains('{')));
      }
      expect(DecisionGateReason.formatForDisplay(DecisionGateReason.missingApiKey, isEn: false),
          equals('Falta configurar tu clave de Gemini en Ajustes.'));
      expect(DecisionGateReason.formatForDisplay(DecisionGateReason.blocked, isEn: true),
          equals('Image filtered by safety checks.'));
      expect(DecisionGateReason.formatForDisplay(DecisionGateReason.quotaExhausted, isEn: false),
          equals('Cuota o tokens de Gemini agotados.'));
      expect(DecisionGateReason.formatForDisplay(DecisionGateReason.quotaExhausted, isEn: true),
          equals('Gemini quota or tokens exhausted.'));
      expect(DecisionGateReason.formatForDisplay('429 per day limit: 0', isEn: false),
          equals('Cuota o tokens de Gemini agotados.'));
      expect(DecisionGateReason.formatForDisplay('   ', isEn: false), isNull);
    });

    test('fromDecisionsAnswers parses numeric string noul and defaults mealCategory to other', () {
      final numericStrFood = DecisionGateResult.fromDecisionsAnswers(const {
        'is_food': {'type': 'noul', 'noul': '0.95'},
      });
      expect(numericStrFood.isFood, isTrue);
      expect(numericStrFood.confidence, equals(0.95));
      expect(numericStrFood.mealCategory, equals('other'));

      final numericStrNonFood = DecisionGateResult.fromDecisionsAnswers(const {
        'is_food': {'type': 'noul', 'noul': '0.12'},
      });
      expect(numericStrNonFood.isFood, isFalse);
      expect(numericStrNonFood.confidence, equals(0.12));

      expect(DecisionGateResult.failOpen().mealCategory, equals('other'));
    });
  });
}
