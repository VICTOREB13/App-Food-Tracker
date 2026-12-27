import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:food_tracker/core/errors/gemini_api_exception.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_model_service.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_rest_client.dart';

void main() {
  group('OpenAiCompatibleRestClient', () {
    test('OpenRouter sends Bearer auth, extra headers, multimodal body, and records cached_tokens telemetry', () async {
      final telemetry = AiCacheTelemetry();
      late http.Request captured;

      final mockHttp = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': [
                    {'type': 'text', 'text': '{"plato":"Avena","items":[]}'},
                  ],
                },
              },
            ],
            'usage': {
              'prompt_tokens': 1200,
              'completion_tokens': 300,
              'total_tokens': 1500,
              'prompt_tokens_details': {'cached_tokens': 800},
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final client = OpenAiCompatibleRestClient(client: mockHttp, telemetry: telemetry);
      final text = await client.chatCompletions(
        provider: AiInferenceProvider.openRouter,
        apiKey: '  sk-or-test-key  ',
        model: 'google/gemini-2.5-flash',
        messages: [
          {'role': 'system', 'content': 'Nutricionista'},
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': 'Analiza'},
              {
                'type': 'image_url',
                'image_url': {'url': 'data:image/jpeg;base64,AAAA'},
              },
            ],
          },
        ],
        temperature: 0.3,
        maxOutputTokens: 2048,
        operation: 'openrouter_meal_photo',
      );

      expect(text, equals('{"plato":"Avena","items":[]}'));
      expect(captured.url.toString(), equals('https://openrouter.ai/api/v1/chat/completions'));
      expect(captured.headers['Authorization'], equals('Bearer sk-or-test-key'));
      expect(captured.headers['HTTP-Referer'], equals('https://github.com/VICTOREB13/App-Food-Tracker'));
      expect(captured.headers['X-OpenRouter-Title'], equals('Food Tracker'));

      final payload = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(payload['model'], equals('google/gemini-2.5-flash'));
      expect(payload['max_tokens'], equals(2048));
      expect(payload['temperature'], equals(0.3));
      expect(payload['response_format'], equals({'type': 'json_object'}));

      expect(telemetry.totalPromptTokens, equals(1200));
      expect(telemetry.totalCachedPromptTokens, equals(800));
      expect(telemetry.totalCandidatesTokens, equals(300));
      expect(telemetry.recentSamples.single.operation, equals('openrouter_meal_photo'));
    });

    test('OpenCode Go and OpenCode API route to distinct verified URLs without OpenRouter headers', () async {
      final urls = <String>[];
      final openRouterHeadersSeen = <bool>[];

      final mockHttp = MockClient((request) async {
        urls.add(request.url.toString());
        openRouterHeadersSeen.add(request.headers.containsKey('HTTP-Referer'));
        return http.Response(
          jsonEncode({
            'choices': [
              {'message': {'content': '{"ok":true}'}},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final client = OpenAiCompatibleRestClient(client: mockHttp, telemetry: AiCacheTelemetry());

      await client.chatCompletions(
        provider: AiInferenceProvider.openCodeGo,
        apiKey: 'oc-go-key',
        model: 'gpt-4o-mini',
        messages: [
          {'role': 'user', 'content': 'hi'},
        ],
      );
      await client.chatCompletions(
        provider: AiInferenceProvider.openCodeApi,
        apiKey: 'oc-api-key',
        model: 'gpt-4o',
        messages: [
          {'role': 'user', 'content': 'hi'},
        ],
      );

      expect(
        urls,
        equals([
          'https://opencode.ai/inference/go/openai/v1/chat/completions',
          'https://opencode.ai/inference/openai/v1/chat/completions',
        ]),
      );
      expect(openRouterHeadersSeen, equals([false, false]));
    });

    test('rejects Gemini provider and throws typed GeminiApiException on HTTP errors', () async {
      final mockHttp = MockClient((request) async {
        return http.Response('{"error":"Unauthorized"}', 401);
      });
      final client = OpenAiCompatibleRestClient(client: mockHttp, telemetry: AiCacheTelemetry());

      await expectLater(
        () => client.chatCompletions(
          provider: AiInferenceProvider.gemini,
          apiKey: 'key',
          model: 'gemini-3.8-flash',
          messages: const [],
        ),
        throwsA(isA<ArgumentError>()),
      );

      await expectLater(
        () => client.chatCompletions(
          provider: AiInferenceProvider.openRouter,
          apiKey: 'bad-key',
          model: 'openai/gpt-4o-mini',
          messages: const [],
        ),
        throwsA(
          isA<GeminiApiException>().having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
    });

    test('listModels returns parsed entries and model service filters vision models with offline fallback', () async {
      final mockHttp = MockClient((request) async {
        expect(request.url.toString(), equals('https://openrouter.ai/api/v1/models'));
        expect(request.headers['Authorization'], equals('Bearer key-123'));
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 'text/only-model',
                'name': 'Text Only',
                'architecture': {'input_modalities': ['text']},
              },
              {
                'id': 'openai/gpt-4o-mini',
                'name': 'GPT-4o Mini',
                'context_length': 128000,
                'architecture': {'input_modalities': ['text', 'image']},
              },
              {
                'id': 'acme/vision-model',
                'name': 'Acme Vision',
                'architecture': {'input_modalities': ['text', 'image']},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final client = OpenAiCompatibleRestClient(client: mockHttp, telemetry: AiCacheTelemetry());
      final raw = await client.listModels(provider: AiInferenceProvider.openRouter, apiKey: 'key-123');
      expect(raw, hasLength(3));

      final modelService = OpenAiCompatibleModelService(restClient: client);
      final models = await modelService.fetchAvailableModels(
        provider: AiInferenceProvider.openRouter,
        apiKey: 'key-123',
      );
      expect(models.map((m) => m.name).toList(), equals(['openai/gpt-4o-mini', 'acme/vision-model']));
      expect(models.first.isRecommended, isTrue);

      final failingClient = OpenAiCompatibleRestClient(
        client: MockClient((_) async => http.Response('error', 503)),
        telemetry: AiCacheTelemetry(),
      );
      final fallback = await OpenAiCompatibleModelService(restClient: failingClient).fetchAvailableModels(
        provider: AiInferenceProvider.openCodeGo,
      );
      expect(fallback.first.name, equals('gpt-4o-mini'));
    });

    test('surfaces length/content_filter as 422 and preserves typed network errors', () async {
      final lengthClient = OpenAiCompatibleRestClient(
        client: MockClient((_) async => http.Response(
              jsonEncode({'choices': [{'finish_reason': 'length', 'message': {'content': ''}}]}),
              200,
            )),
        telemetry: AiCacheTelemetry(),
      );
      await expectLater(
        lengthClient.chatCompletions(
          provider: AiInferenceProvider.openRouter,
          apiKey: 'sk-test',
          model: 'openai/gpt-4o-mini',
          messages: const [],
        ),
        throwsA(isA<GeminiApiException>()
            .having((e) => e.statusCode, 'statusCode', 422)
            .having((e) => e.message, 'message', contains('MAX_TOKENS'))),
      );

      final filterClient = OpenAiCompatibleRestClient(
        client: MockClient((_) async => http.Response(
              jsonEncode({'choices': [{'finish_reason': 'content_filter', 'message': {'content': ''}}]}),
              200,
            )),
        telemetry: AiCacheTelemetry(),
      );
      await expectLater(
        filterClient.chatCompletions(
          provider: AiInferenceProvider.openRouter,
          apiKey: 'sk-test',
          model: 'openai/gpt-4o-mini',
          messages: const [],
        ),
        throwsA(isA<GeminiApiException>()
            .having((e) => e.statusCode, 'statusCode', 422)
            .having((e) => e.message, 'message', contains('SAFETY'))),
      );

      final netClient = OpenAiCompatibleRestClient(
        client: MockClient((_) async => throw const SocketException('offline')),
        telemetry: AiCacheTelemetry(),
      );
      await expectLater(
        netClient.chatCompletions(
          provider: AiInferenceProvider.openRouter,
          apiKey: 'sk-test',
          model: 'openai/gpt-4o-mini',
          messages: const [],
        ),
        throwsA(isA<SocketException>()),
      );

      final timeoutClient = OpenAiCompatibleRestClient(
        client: MockClient((_) async => throw TimeoutException('timeout')),
        telemetry: AiCacheTelemetry(),
      );
      await expectLater(
        timeoutClient.chatCompletions(
          provider: AiInferenceProvider.openRouter,
          apiKey: 'sk-test',
          model: 'openai/gpt-4o-mini',
          messages: const [],
        ),
        throwsA(isA<TimeoutException>()),
      );
    });
  });
}
