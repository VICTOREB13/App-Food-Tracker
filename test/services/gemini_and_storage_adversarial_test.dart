import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:food_tracker/core/models/gemini_model_info.dart';
import 'package:food_tracker/core/services/ai/gemini_model_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ===========================================================================
  // BATTERY 1: GeminiModelService Adversarial Stress Testing
  // ===========================================================================
  group('Adversarial Battery 1: GeminiModelService', () {
    test('1.1 Empty or whitespace API keys throw GeminiApiException(400) immediately', () async {
      final service = GeminiModelService();
      for (final key in ['', '   ', '\t\n  \r']) {
        expect(
          () => service.fetchAvailableModels(key),
          throwsA(
            isA<GeminiApiException>()
                .having((e) => e.statusCode, 'statusCode', 400)
                .having((e) => e.message, 'message', contains('vacía')),
          ),
        );
      }
    });

    test('1.2 HTTP 400 Bad Request with JSON error details parsed correctly', () async {
      final mockClient = MockClient((req) async {
        return http.Response(
          '{"error": {"code": 400, "message": "API key not valid. Please pass a valid API key.", "status": "INVALID_ARGUMENT"}}',
          400,
        );
      });

      final service = GeminiModelService(client: mockClient);
      expect(
        () => service.fetchAvailableModels('invalid-key'),
        throwsA(
          isA<GeminiApiException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having((e) => e.details, 'details', contains('API key not valid')),
        ),
      );
    });

    test('1.3 HTTP 403 Forbidden parses permission error', () async {
      final mockClient = MockClient((req) async {
        return http.Response(
          '{"error": {"code": 403, "message": "Permission denied on resource", "status": "PERMISSION_DENIED"}}',
          403,
        );
      });

      final service = GeminiModelService(client: mockClient);
      expect(
        () => service.fetchAvailableModels('forbidden-key'),
        throwsA(
          isA<GeminiApiException>()
              .having((e) => e.statusCode, 'statusCode', 403)
              .having((e) => e.message, 'message', contains('Acceso denegado'))
              .having((e) => e.details, 'details', contains('Permission denied')),
        ),
      );
    });

    test('1.4 HTTP 429 Quota Exhausted throws specific error', () async {
      final mockClient = MockClient((req) async {
        return http.Response(
          '{"error": {"code": 429, "message": "Resource has been exhausted (check quota)", "status": "RESOURCE_EXHAUSTED"}}',
          429,
        );
      });

      final service = GeminiModelService(client: mockClient);
      expect(
        () => service.fetchAvailableModels('exhausted-key'),
        throwsA(
          isA<GeminiApiException>()
              .having((e) => e.statusCode, 'statusCode', 429)
              .having((e) => e.message, 'message', contains('HTTP 429'))
              .having((e) => e.details, 'details', contains('Resource has been exhausted')),
        ),
      );
    });

    test('1.5 HTTP 500 Internal Server Error maps to temporary unavailable', () async {
      final mockClient = MockClient((req) async {
        return http.Response(
          '{"error": {"code": 500, "message": "Internal backend error occurred", "status": "INTERNAL"}}',
          500,
        );
      });

      final service = GeminiModelService(client: mockClient);
      expect(
        () => service.fetchAvailableModels('test-key'),
        throwsA(
          isA<GeminiApiException>()
              .having((e) => e.statusCode, 'statusCode', 500)
              .having((e) => e.message, 'message', contains('no disponible temporalmente')),
        ),
      );
    });

    test('1.6 HTTP 503 Service Unavailable maps to temporary unavailable', () async {
      final mockClient = MockClient((req) async {
        return http.Response('Service Unavailable', 503);
      });

      final service = GeminiModelService(client: mockClient);
      expect(
        () => service.fetchAvailableModels('test-key'),
        throwsA(
          isA<GeminiApiException>()
              .having((e) => e.statusCode, 'statusCode', 503)
              .having((e) => e.message, 'message', contains('no disponible temporalmente')),
        ),
      );
    });

    test('1.7 HTTP 502 Proxy error handles non-JSON body gracefully without crash', () async {
      final mockClient = MockClient((req) async {
        return http.Response('<html><body>502 Bad Gateway - Cloudflare</body></html>', 502);
      });

      final service = GeminiModelService(client: mockClient);
      expect(
        () => service.fetchAvailableModels('test-key'),
        throwsA(
          isA<GeminiApiException>()
              .having((e) => e.statusCode, 'statusCode', 502)
              .having((e) => e.details, 'details', isNull),
        ),
      );
    });

    test('1.8 TimeoutException rethrown as GeminiApiException(408)', () async {
      final mockClient = MockClient((req) async {
        throw TimeoutException('Simulated Gemini models timeout');
      });

      final service = GeminiModelService(client: mockClient);
      expect(
        () => service.fetchAvailableModels('key', timeout: const Duration(milliseconds: 5)),
        throwsA(
          isA<GeminiApiException>()
              .having((e) => e.statusCode, 'statusCode', 408)
              .having((e) => e.message, 'message', contains('Tiempo de espera agotado')),
        ),
      );
    });

    test('1.9 Empty response `{"models": []}` returns empty list safely', () {
      final service = GeminiModelService();
      final result = service.parseModelsResponse('{"models": []}');
      expect(result, isEmpty);
    });

    test('1.10 Missing `models` key in response returns empty list safely', () {
      final service = GeminiModelService();
      final result = service.parseModelsResponse('{}');
      expect(result, isEmpty);
    });

    test('1.11 Missing `inputModalities` property falls back to name inspection heuristic', () {
      const jsonStr = '''
      {
        "models": [
          {
            "name": "models/gemini-3.8-flash",
            "displayName": "Gemini 3.8 Flash",
            "supportedGenerationMethods": ["generateContent"]
          },
          {
            "name": "models/text-embedding-004",
            "displayName": "Embedding",
            "supportedGenerationMethods": ["embedContent"]
          },
          {
            "name": "models/gemini-embedding-001",
            "displayName": "Gemini Embedding",
            "supportedGenerationMethods": ["generateContent"]
          },
          {
            "name": "models/gemini-imagen-vision",
            "displayName": "Imagen specialized",
            "supportedGenerationMethods": ["generateContent"]
          }
        ]
      }
      ''';

      final service = GeminiModelService();
      final result = service.parseModelsResponse(jsonStr);

      expect(result.length, equals(1));
      expect(result.first.name, equals('gemini-3.8-flash'));
    });

    test('1.12 Empty `inputModalities: []` falls back to name inspection heuristic', () {
      const jsonStr = '''
      {
        "models": [
          {
            "name": "models/gemini-3.8-flash",
            "displayName": "Gemini 3.8 Flash",
            "inputModalities": [],
            "supportedGenerationMethods": ["generateContent"]
          }
        ]
      }
      ''';

      final service = GeminiModelService();
      final result = service.parseModelsResponse(jsonStr);

      expect(result.length, equals(1));
      expect(result.first.name, equals('gemini-3.8-flash'));
    });

    test('1.13 Lowercase `inputModalities: ["text", "image"]` normalized and accepted', () {
      const jsonStr = '''
      {
        "models": [
          {
            "name": "models/gemini-3.6-flash-lowercase",
            "displayName": "Gemini 3.6 Flash Lowercase",
            "inputModalities": ["text", "image"],
            "supportedGenerationMethods": ["generateContent"]
          }
        ]
      }
      ''';

      final service = GeminiModelService();
      final result = service.parseModelsResponse(jsonStr);

      expect(result.length, equals(1));
      expect(result.first.name, equals('gemini-3.6-flash-lowercase'));
    });

    test('1.14 Future Gemini 3.x models are correctly identified, categorized, and prioritized', () {
      const jsonStr = '''
      {
        "models": [
          {
            "name": "models/gemini-3.0-flash",
            "displayName": "Gemini 3.0 Flash",
            "inputModalities": ["TEXT", "IMAGE"],
            "supportedGenerationMethods": ["generateContent"]
          },
          {
            "name": "models/gemini-3.5-pro",
            "displayName": "Gemini 3.5 Pro",
            "inputModalities": ["TEXT", "IMAGE"],
            "supportedGenerationMethods": ["generateContent"]
          }
        ]
      }
      ''';

      final service = GeminiModelService();
      final result = service.parseModelsResponse(jsonStr);

      expect(result.length, equals(2));

      // gemini-3.0-flash is Tier 1 (rank 1)
      expect(result[0].name, equals('gemini-3.0-flash'));
      expect(result[0].isRecommended, isTrue);
      expect(result[0].recommendationLabel, equals('Fast'));

      // gemini-3.5-pro is Tier 3 (rank 3)
      expect(result[1].name, equals('gemini-3.5-pro'));
      expect(result[1].isRecommended, isTrue);
      expect(result[1].recommendationLabel, equals('Think'));
    });

    test('1.15 Non-gemini model without IMAGE modality rejected', () {
      const jsonStr = '''
      {
        "models": [
          {
            "name": "models/claude-3-text-only",
            "inputModalities": ["TEXT"],
            "supportedGenerationMethods": ["generateContent"]
          }
        ]
      }
      ''';

      final service = GeminiModelService();
      final result = service.parseModelsResponse(jsonStr);
      expect(result, isEmpty);
    });

    test('1.16 Model lacking `generateContent` rejected even if modalities include IMAGE', () {
      const jsonStr = '''
      {
        "models": [
          {
            "name": "models/gemini-image-embedding",
            "inputModalities": ["TEXT", "IMAGE"],
            "supportedGenerationMethods": ["embedContent"]
          }
        ]
      }
      ''';

      final service = GeminiModelService();
      final result = service.parseModelsResponse(jsonStr);
      expect(result, isEmpty);
    });

    test('1.17 resolveEffectiveModel resilience under all edge cases', () {
      final models = [
        const GeminiModelInfo(
          name: 'gemini-2.0-flash',
          displayName: 'Gemini 2.0 Flash',
          description: '',
          isRecommended: true,
        ),
        const GeminiModelInfo(
          name: 'gemini-custom-model',
          displayName: 'Custom Model',
          description: '',
          isRecommended: false,
        ),
      ];

      // Exact match
      expect(
        GeminiModelService.resolveEffectiveModel(availableModels: models, savedSelection: 'gemini-custom-model'),
        equals('gemini-custom-model'),
      );

      // Match with whitespace
      expect(
        GeminiModelService.resolveEffectiveModel(availableModels: models, savedSelection: '  gemini-custom-model  '),
        equals('gemini-custom-model'),
      );

      // Invalid selection falls back to recommended
      expect(
        GeminiModelService.resolveEffectiveModel(availableModels: models, savedSelection: 'non-existent-model'),
        equals('gemini-2.0-flash'),
      );

      // Null selection falls back to recommended
      expect(
        GeminiModelService.resolveEffectiveModel(availableModels: models, savedSelection: null),
        equals('gemini-2.0-flash'),
      );

      // Empty availableModels list falls back to fallbackModels.first
      expect(
        GeminiModelService.resolveEffectiveModel(availableModels: [], savedSelection: 'any'),
        equals(GeminiModelService.fallbackModels.first.name),
      );
    });
  });
}
