import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:food_tracker/core/models/gemini_model_info.dart';
import 'package:food_tracker/core/services/ai/gemini_model_service.dart';

const String mockSuccessResponseJson = '''
{
  "models": [
    {
      "name": "models/gemini-4-hydrogem",
      "version": "4.0",
      "displayName": "Gemini 4 Hydrogem",
      "description": "Next-gen multimodal model.",
      "inputTokenLimit": 2097152,
      "outputTokenLimit": 16384,
      "supportedGenerationMethods": ["generateContent", "countTokens"],
      "inputModalities": ["TEXT", "IMAGE"]
    },
    {
      "name": "models/gemini-3.8-flash",
      "version": "3.8",
      "displayName": "Gemini 3.8 Flash",
      "description": "Daily fast and cost-effective vision model.",
      "inputTokenLimit": 1048576,
      "outputTokenLimit": 16384,
      "supportedGenerationMethods": ["generateContent", "countTokens"],
      "inputModalities": ["TEXT", "IMAGE"]
    },
    {
      "name": "models/gemini-3.6-flash",
      "version": "3.6",
      "displayName": "Gemini 3.6 Flash",
      "description": "Resilient vision model.",
      "inputTokenLimit": 1048576,
      "outputTokenLimit": 16384,
      "supportedGenerationMethods": ["generateContent", "countTokens"],
      "inputModalities": ["TEXT", "IMAGE"]
    },
    {
      "name": "models/gemini-3.1-pro",
      "version": "3.1",
      "displayName": "Gemini 3.1 Pro",
      "description": "Clinical deep reasoning high-precision model.",
      "inputTokenLimit": 2097152,
      "outputTokenLimit": 16384,
      "supportedGenerationMethods": ["generateContent", "countTokens"],
      "inputModalities": ["TEXT", "IMAGE"]
    },
    {
      "name": "models/gemini-3.5-flash-lite",
      "version": "3.5",
      "displayName": "Gemini 3.5 Flash Lite",
      "description": "Lightweight fallback model.",
      "inputTokenLimit": 1048576,
      "outputTokenLimit": 8192,
      "supportedGenerationMethods": ["generateContent"],
      "inputModalities": ["TEXT", "IMAGE"]
    },
    {
      "name": "models/gemini-2.0-flash",
      "version": "2.0",
      "displayName": "Gemini 2.0 Flash",
      "description": "Retired legacy model.",
      "inputTokenLimit": 1048576,
      "outputTokenLimit": 8192,
      "supportedGenerationMethods": ["generateContent"],
      "inputModalities": ["TEXT", "IMAGE"]
    },
    {
      "name": "models/text-embedding-004",
      "version": "004",
      "displayName": "Text Embedding 004",
      "description": "Embeddings model.",
      "inputTokenLimit": 2048,
      "outputTokenLimit": 1,
      "supportedGenerationMethods": ["embedContent"],
      "inputModalities": ["TEXT"]
    }
  ]
}
''';

const String mockMissingModalitiesJson = '''
{
  "models": [
    {
      "name": "models/gemini-3.8-flash",
      "displayName": "Gemini 3.8 Flash",
      "description": "Model with omitted modalities array.",
      "supportedGenerationMethods": ["generateContent"]
    },
    {
      "name": "models/text-embedding-004",
      "displayName": "Text Embedding",
      "supportedGenerationMethods": ["embedContent"]
    }
  ]
}
''';

void main() {
  group('GeminiModelService Unit Tests', () {
    test('fetchAvailableModels successfully parses, ranks, and prioritizes vision models', () async {
      final mockClient = MockClient((request) async {
        expect(request.headers['x-goog-api-key'], equals('test-api-key'));
        expect(request.url.queryParameters.containsKey('key'), isFalse);
        expect(request.url.queryParameters['pageSize'], equals('100'));
        return http.Response(mockSuccessResponseJson, 200);
      });

      final service = GeminiModelService(client: mockClient);
      final models = await service.fetchAvailableModels('test-api-key');

      expect(models.length, equals(5));

      // 1. gemini-4-hydrogem (rank 1, Next-Gen)
      expect(models[0].name, equals('gemini-4-hydrogem'));
      expect(models[0].recommendationLabel, equals('Next-Gen'));

      // 2. gemini-3.6-flash (rank 2, Fast)
      expect(models[1].name, equals('gemini-3.6-flash'));
      expect(models[1].recommendationLabel, equals('Fast'));

      // 3. gemini-3.8-flash (rank 2, recommended default)
      expect(models[2].name, equals('gemini-3.8-flash'));
      expect(models[2].isRecommended, isTrue);
      expect(models[2].recommendationLabel, equals('Fast'));

      // 4. gemini-3.1-pro (rank 3, recommended clinical)
      expect(models[3].name, equals('gemini-3.1-pro'));
      expect(models[3].isRecommended, isTrue);
      expect(models[3].recommendationLabel, equals('Think'));

      // 5. gemini-3.5-flash-lite (rank 4, Lite)
      expect(models[4].name, equals('gemini-3.5-flash-lite'));
      expect(models[4].isRecommended, isFalse);
      expect(models[4].recommendationLabel, equals('Lite'));
    });

    test('supportsThinking and resolveThinkingBudget configure thinkingLevel MEDIUM for gemini-3 and exclude for lite', () {
      expect(GeminiModelService.supportsThinking('gemini-3.1-pro'), isTrue);
      expect(GeminiModelService.resolveThinkingBudget('gemini-3.1-pro'), isNull);
      expect(GeminiModelService.resolveThinkingLevel('gemini-3.1-pro'), equals('MEDIUM'));

      expect(GeminiModelService.supportsThinking('gemini-3.8-flash'), isTrue);
      expect(GeminiModelService.resolveThinkingBudget('gemini-3.8-flash'), isNull);
      expect(GeminiModelService.resolveThinkingLevel('gemini-3.8-flash'), equals('MEDIUM'));

      expect(GeminiModelService.supportsThinking('gemini-3.5-flash-lite'), isFalse);
      expect(GeminiModelService.resolveThinkingBudget('gemini-3.5-flash-lite'), isNull);
      expect(GeminiModelService.resolveThinkingLevel('gemini-3.5-flash-lite'), isNull);

      expect(GeminiModelService.supportsThinking('gemini-2.0-flash-thinking'), isTrue);
      expect(GeminiModelService.resolveThinkingBudget('gemini-2.0-flash-thinking'), equals(1024));
      expect(GeminiModelService.resolveThinkingLevel('gemini-2.0-flash-thinking'), isNull);

      expect(GeminiModelService.supportsThinking('gemini-2.5-flash'), isFalse);
      expect(GeminiModelService.resolveThinkingBudget('gemini-2.5-flash'), isNull);
      expect(GeminiModelService.resolveThinkingLevel('gemini-2.5-flash'), isNull);

      final gen3Config = GeminiModelService.buildCallConfig(modelName: 'gemini-3.8-flash');
      expect(gen3Config.containsKey('thinking_budget'), isFalse);
      expect(gen3Config['thinking_level'], equals('MEDIUM'));
      expect(gen3Config['thinking_config'], equals({'thinking_level': 'MEDIUM'}));

      final gen3ProConfig = GeminiModelService.buildCallConfig(modelName: 'gemini-3.1-pro');
      expect(gen3ProConfig['model'], equals('gemini-3.1-pro-preview'));
      expect(gen3ProConfig.containsKey('thinking_budget'), isFalse);
      expect(gen3ProConfig['thinking_level'], equals('MEDIUM'));
      expect(gen3ProConfig['thinking_config'], equals({'thinking_level': 'MEDIUM'}));

      final xhighG3Config = GeminiModelService.buildCallConfig(
        modelName: 'gemini-3.8-flash',
        customThinkingLevel: 'XHIGH',
      );
      expect(xhighG3Config['thinking_level'], equals('HIGH'));

      final xhighG4Config = GeminiModelService.buildCallConfig(
        modelName: 'gemini-4-hydrogem',
        customThinkingLevel: 'XHIGH',
      );
      expect(xhighG4Config['thinking_level'], equals('XHIGH'));

      final liteConfig = GeminiModelService.buildCallConfig(modelName: 'gemini-3.5-flash-lite');
      expect(liteConfig.containsKey('thinking_budget'), isFalse);
      expect(liteConfig.containsKey('thinking_level'), isFalse);
      expect(liteConfig.containsKey('thinking_config'), isFalse);

      final thinkingConfig = GeminiModelService.buildCallConfig(modelName: 'gemini-2.0-flash-thinking');
      expect(thinkingConfig['thinking_budget'], equals(1024));

      final flashConfig = GeminiModelService.buildCallConfig(modelName: 'gemini-2.5-flash');
      expect(flashConfig.containsKey('thinking_budget'), isFalse);
      expect(flashConfig.containsKey('thinking_level'), isFalse);
      expect(flashConfig.containsKey('thinking_config'), isFalse);

      final customConfig = GeminiModelService.buildCallConfig(
        modelName: 'gemini-3.8-flash',
        customThinkingLevel: 'HIGH',
      );
      expect(customConfig['thinking_level'], equals('HIGH'));
      expect(customConfig['thinking_config'], equals({'thinking_level': 'HIGH'}));

      final customLiteConfig = GeminiModelService.buildCallConfig(
        modelName: 'gemini-3.5-flash-lite',
        customThinkingLevel: 'HIGH',
      );
      expect(customLiteConfig.containsKey('thinking_level'), isFalse);
      expect(customLiteConfig.containsKey('thinking_config'), isFalse);

      final gen3WithPrefix = GeminiModelService.buildCallConfig(modelName: 'models/gemini-3.8-flash');
      expect(gen3WithPrefix['model'], equals('gemini-3.8-flash'));
      expect(gen3WithPrefix['thinking_level'], equals('MEDIUM'));
      expect(GeminiModelService.supportsThinking('models/gemini-3.8-flash'), isTrue);
      expect(GeminiModelService.resolveThinkingLevel('models/gemini-3.8-flash'), equals('MEDIUM'));

      final configOff = GeminiModelService.buildCallConfig(
        modelName: 'gemini-3.8-flash',
        customThinkingLevel: 'OFF',
      );
      expect(configOff.containsKey('thinking_level'), isFalse);
      expect(configOff.containsKey('thinking_config'), isFalse);

      final configAuto = GeminiModelService.buildCallConfig(
        modelName: 'gemini-3.8-flash',
        customThinkingLevel: 'AUTO',
      );
      expect(configAuto['thinking_level'], equals('MEDIUM'));
    });

    test('isVisionCapableModel fallback heuristic filters non-vision when inputModalities is absent', () {
      final service = GeminiModelService();
      final models = service.parseModelsResponse(mockMissingModalitiesJson);

      expect(models.length, equals(1));
      expect(models.first.name, equals('gemini-3.8-flash'));
    });

    test('Throws GeminiApiException with 400 when API key is empty', () async {
      final service = GeminiModelService();
      expect(
        () => service.fetchAvailableModels('   '),
        throwsA(isA<GeminiApiException>().having((e) => e.statusCode, 'statusCode', 400)),
      );
    });

    test('Throws GeminiApiException with 403 on forbidden response', () async {
      final mockClient = MockClient((request) async {
        return http.Response('{"error": {"code": 403, "message": "Method not allowed for key"}}', 403);
      });

      final service = GeminiModelService(client: mockClient);
      expect(
        () => service.fetchAvailableModels('invalid-key'),
        throwsA(isA<GeminiApiException>().having((e) => e.statusCode, 'statusCode', 403)),
      );
    });

    test('Throws GeminiApiException with 429 on quota limit reached', () async {
      final mockClient = MockClient((request) async {
        return http.Response('{"error": {"code": 429, "message": "Resource has been exhausted"}}', 429);
      });

      final service = GeminiModelService(client: mockClient);
      expect(
        () => service.fetchAvailableModels('rate-limited-key'),
        throwsA(isA<GeminiApiException>().having((e) => e.statusCode, 'statusCode', 429)),
      );
    });

    test('Throws GeminiApiException with 408 on timeout', () async {
      final mockClient = MockClient((request) async {
        throw TimeoutException('Simulated Gemini models timeout');
      });

      final service = GeminiModelService(client: mockClient);
      expect(
        () => service.fetchAvailableModels('key', timeout: const Duration(milliseconds: 10)),
        throwsA(isA<GeminiApiException>().having((e) => e.statusCode, 'statusCode', 408)),
      );
    });

    test('resolveEffectiveModel returns saved selection if valid in list', () {
      final available = [
        const GeminiModelInfo(name: 'gemini-3.8-flash', displayName: 'Gemini 3.8 Flash', description: '', isRecommended: true),
        const GeminiModelInfo(name: 'gemini-3.1-pro', displayName: 'Gemini 3.1 Pro', description: '', isRecommended: true),
      ];

      final resolved = GeminiModelService.resolveEffectiveModel(
        availableModels: available,
        savedSelection: 'gemini-3.1-pro',
      );
      expect(resolved, equals('gemini-3.1-pro'));

      final previewOnly = [
        const GeminiModelInfo(name: 'gemini-3.1-pro-preview', displayName: 'Gemini 3.1 Pro', description: '', isRecommended: true),
      ];
      expect(
        GeminiModelService.resolveEffectiveModel(
          availableModels: previewOnly,
          savedSelection: 'gemini-3.1-pro',
        ),
        equals('gemini-3.1-pro-preview'),
      );
    });

    test('resolveEffectiveModel falls back to recommended model if saved is invalid or null', () {
      final available = [
        const GeminiModelInfo(name: 'gemini-3.8-flash', displayName: 'Gemini 3.8 Flash', description: '', isRecommended: true),
      ];

      final resolvedNull = GeminiModelService.resolveEffectiveModel(availableModels: available, savedSelection: null);
      expect(resolvedNull, equals('gemini-3.8-flash'));

      final resolvedMissing = GeminiModelService.resolveEffectiveModel(availableModels: available, savedSelection: 'deprecated-model-xyz');
      expect(resolvedMissing, equals('gemini-3.8-flash'));
    });

    test('GeminiModelInfo serialization and sentinel copyWith', () {
      const model = GeminiModelInfo(
        name: 'gemini-3.8-flash',
        displayName: 'Gemini 3.8 Flash',
        description: 'Test description',
        isRecommended: true,
        recommendationLabel: 'Fast',
        inputTokenLimit: 1000,
        outputTokenLimit: 500,
      );

      final json = model.toJson();
      final fromJson = GeminiModelInfo.fromJson(json);

      expect(fromJson, equals(model));
      expect(fromJson.name, equals('gemini-3.8-flash'));

      final copied = model.copyWith(recommendationLabel: null);
      expect(copied.recommendationLabel, isNull);

      const redundantPeriod = GeminiModelInfo(
        name: 'models/gemini-2.5-flash',
        displayName: 'Gemini 2.5 Flash',
        description: 'Gemini 2.5 Flash.',
        isRecommended: false,
      );
      expect(redundantPeriod.hasUsefulDescription, isFalse);

      const redundantId = GeminiModelInfo(
        name: 'models/gemini-2.5-flash',
        displayName: 'Gemini 2.5 Flash',
        description: 'gemini-2.5-flash',
        isRecommended: false,
      );
      expect(redundantId.hasUsefulDescription, isFalse);

      const usefulModel = GeminiModelInfo(
        name: 'models/gemini-2.5-flash',
        displayName: 'Gemini 2.5 Flash',
        description: 'Modelo de alta velocidad optimizado para análisis fotográfico.',
        isRecommended: false,
      );
      expect(usefulModel.hasUsefulDescription, isTrue);
    });
  });
}
