import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:food_tracker/core/errors/gemini_api_exception.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';

void main() {
  group('GeminiRestClient Unit Tests', () {
    const testApiKey = '  test-secret-key-123  ';
    const cleanApiKey = 'test-secret-key-123';

    test('buildGenerationConfig injects thinkingConfig for Gemini 3.x and 4.x', () {
      final configG4 = GeminiRestClient.buildGenerationConfig(model: 'gemini-4-hydrogem');
      expect(configG4['temperature'], equals(1.0));
      expect(configG4['maxOutputTokens'], equals(16384));
      expect(configG4['thinkingConfig'], equals({'thinkingLevel': 'MEDIUM'}));

      final configG3 = GeminiRestClient.buildGenerationConfig(
        model: 'gemini-3.8-flash',
        thinkingLevel: 'HIGH',
      );
      expect(configG3['thinkingConfig'], equals({'thinkingLevel': 'HIGH'}));

      final configLite = GeminiRestClient.buildGenerationConfig(model: 'gemini-3.5-flash-lite');
      expect(configLite.containsKey('thinkingConfig'), isFalse);

      final configOff = GeminiRestClient.buildGenerationConfig(
        model: 'gemini-3.8-flash',
        thinkingLevel: 'OFF',
      );
      expect(configOff.containsKey('thinkingConfig'), isFalse);

      final configCustomTokens = GeminiRestClient.buildGenerationConfig(
        model: 'gemini-3.8-flash',
        maxOutputTokens: 8192,
      );
      expect(configCustomTokens['maxOutputTokens'], equals(8192));

      final configAuto = GeminiRestClient.buildGenerationConfig(
        model: 'gemini-3.8-flash',
        thinkingLevel: 'AUTO',
      );
      expect(configAuto['thinkingConfig'], equals({'thinkingLevel': 'MEDIUM'}));

      final configPrefixed = GeminiRestClient.buildGenerationConfig(
        model: 'models/gemini-3.8-flash',
        thinkingLevel: 'HIGH',
      );
      expect(configPrefixed['thinkingConfig'], equals({'thinkingLevel': 'HIGH'}));

      // Clamping XHIGH -> HIGH on Gemini 3.x while preserving XHIGH on Gemini 4.x
      final configG3Xhigh = GeminiRestClient.buildGenerationConfig(
        model: 'gemini-3.8-flash',
        thinkingLevel: 'XHIGH',
      );
      expect(configG3Xhigh['thinkingConfig'], equals({'thinkingLevel': 'HIGH'}));

      final configG4Xhigh = GeminiRestClient.buildGenerationConfig(
        model: 'gemini-4-hydrogem',
        thinkingLevel: 'XHIGH',
      );
      expect(configG4Xhigh['thinkingConfig'], equals({'thinkingLevel': 'XHIGH'}));

      // Clamping MINIMAL -> LOW on 3.8-flash & pro, preserved on 3.6-flash & lite
      final config38Minimal = GeminiRestClient.buildGenerationConfig(
        model: 'gemini-3.8-flash',
        thinkingLevel: 'MINIMAL',
      );
      expect(config38Minimal['thinkingConfig'], equals({'thinkingLevel': 'LOW'}));

      final config36Minimal = GeminiRestClient.buildGenerationConfig(
        model: 'gemini-3.6-flash',
        thinkingLevel: 'MINIMAL',
      );
      expect(config36Minimal['thinkingConfig'], equals({'thinkingLevel': 'MINIMAL'}));

      final configLiteExplicit = GeminiRestClient.buildGenerationConfig(
        model: 'gemini-3.5-flash-lite',
        thinkingLevel: 'LOW',
      );
      expect(configLiteExplicit.containsKey('thinkingConfig'), isFalse);

      expect(GeminiRestClient.normalizeModelId('models/gemini-3.1-pro'), equals('gemini-3.1-pro-preview'));

      final configWithRes = GeminiRestClient.buildGenerationConfig(
        model: 'gemini-3.8-flash',
        mediaResolution: 'MEDIA_RESOLUTION_MEDIUM',
      );
      expect(configWithRes['mediaResolution'], equals('MEDIA_RESOLUTION_MEDIUM'));

      final configG2Res = GeminiRestClient.buildGenerationConfig(
        model: 'gemini-2.5-flash',
        mediaResolution: 'MEDIA_RESOLUTION_HIGH',
      );
      expect(configG2Res.containsKey('mediaResolution'), isFalse);
    });

    test('generateContent sends valid headers and extracts candidate text', () async {
      final mockClient = MockClient((request) async {
        expect(request.headers['x-goog-api-key'], equals(cleanApiKey));
        expect(request.headers['Content-Type'], equals('application/json'));
        expect(request.url.toString(), contains('/models/gemini-3.8-flash:generateContent'));

        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['contents'], isNotEmpty);

        final responsePayload = {
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': '{"plato": "Pollo al horno"}'}
                ]
              }
            }
          ]
        };
        return http.Response(jsonEncode(responsePayload), 200);
      });

      final client = GeminiRestClient(client: mockClient);
      final text = await client.generateContent(
        apiKey: testApiKey,
        model: 'gemini-3.8-flash',
        contents: [
          {
            'parts': [
              {'text': 'Analiza este plato'}
            ]
          }
        ],
      );

      expect(text, equals('{"plato": "Pollo al horno"}'));
    });

    test('generateContent throws GeminiApiException on HTTP error', () async {
      final mockClient = MockClient((request) async {
        return http.Response('{"error": {"message": "Invalid API key"}}', 400);
      });

      final client = GeminiRestClient(client: mockClient);
      expect(
        () => client.generateContent(
          apiKey: testApiKey,
          model: 'gemini-3.8-flash',
          contents: [],
        ),
        throwsA(isA<GeminiApiException>().having((e) => e.statusCode, 'statusCode', 400)),
      );
    });

    test('streamGenerateContent yields SSE chunks and ignores [DONE]', () async {
      final mockClient = MockClient.streaming((request, bodyStream) async {
        expect(request.headers['x-goog-api-key'], equals(cleanApiKey));
        expect(request.headers['Accept'], equals('text/event-stream'));
        expect(request.headers['Cache-Control'], equals('no-cache'));
        expect(request.url.toString(), contains('streamGenerateContent?alt=sse'));

        final sseData = 'data: {"candidates":[{"content":{"parts":[{"text":"Parte 1"}]}}]}\n\n'
            'data: {"candidates":[{"content":{"parts":[{"text":" y Parte 2"}]}}]}\n\n'
            'data: [DONE]\n\n';

        final stream = Stream<List<int>>.fromIterable([utf8.encode(sseData)]);
        return http.StreamedResponse(stream, 200);
      });

      final client = GeminiRestClient(client: mockClient);
      final stream = client.streamGenerateContent(
        apiKey: testApiKey,
        model: 'gemini-3.8-flash',
        contents: [],
      );

      final chunks = await stream.toList();
      expect(chunks, equals(['Parte 1', ' y Parte 2']));
    });

    test('streamGenerateContent triggers silent unary fallback on SSE stream cut', () async {
      int requestCount = 0;
      final mockClient = MockClient.streaming((request, bodyStream) async {
        requestCount++;
        if (request.url.toString().contains('streamGenerateContent')) {
          // Socket cut / broken stream
          final controller = StreamController<List<int>>();
          controller.addError(http.ClientException('SSE stream interrupted'));
          return http.StreamedResponse(controller.stream, 200);
        } else {
          // Unary fallback
          final responsePayload = {
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'Resultado desde Unary Fallback'}
                  ]
                }
              }
            ]
          };
          final stream = Stream<List<int>>.fromIterable([utf8.encode(jsonEncode(responsePayload))]);
          return http.StreamedResponse(stream, 200);
        }
      });

      final client = GeminiRestClient(client: mockClient);
      final chunks = await client.streamGenerateContent(
        apiKey: testApiKey,
        model: 'gemini-3.8-flash',
        contents: [],
      ).toList();

      expect(chunks, equals(['Resultado desde Unary Fallback']));
      expect(requestCount, equals(2));
    });

    test('streamGenerateContent rethrows GeminiApiException when SSE stream cut happens mid-transfer', () async {
      final mockClient = MockClient.streaming((request, bodyStream) async {
        final controller = StreamController<List<int>>();
        final sseData = 'data: {"candidates":[{"content":{"parts":[{"text":"Primer chunk"}]}}]}\n\n';
        controller.add(utf8.encode(sseData));
        scheduleMicrotask(() {
          controller.addError(http.ClientException('TCP reset mid-stream'));
          controller.close();
        });
        return http.StreamedResponse(controller.stream, 200);
      });

      final client = GeminiRestClient(client: mockClient);
      final stream = client.streamGenerateContent(
        apiKey: testApiKey,
        model: 'gemini-3.8-flash',
        contents: [],
      );

      expect(
        () async {
          await for (final _ in stream) {}
        },
        throwsA(isA<GeminiApiException>().having((e) => e.message, 'message', contains('SSE stream cut mid-transfer'))),
      );
    });

    test('postDecision posts to /v1beta/decisions with gemini-decision-2 and normalizes body model', () async {
      final mockClient = MockClient((request) async {
        expect(request.method, equals('POST'));
        expect(request.url.path, endsWith('/v1beta/decisions'));
        expect(request.headers['x-goog-api-key'], equals(cleanApiKey));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['model'], equals('gemini-decision-2'));
        return http.Response(
          jsonEncode({
            'answers': {
              'is_food': {'type': 'noul', 'noul': 0.99},
              'meal_category': {'type': 'choice', 'choice': 'lunch'},
            },
            'usage': {'total_input_tokens': 258, 'total_cached_tokens': 128, 'total_output_tokens': 0},
          }),
          200,
        );
      });

      final telemetry = AiCacheTelemetry();
      final client = GeminiRestClient(client: mockClient, telemetry: telemetry);
      final decision = await client.postDecision(
        apiKey: testApiKey,
        body: {'model': 'models/gemini-decision-2', 'input': 'lunch photo', 'questions': {}},
      );

      final answers = decision['answers'] as Map<String, dynamic>;
      expect(answers['is_food']['noul'], equals(0.99));
      expect(answers['meal_category']['choice'], equals('lunch'));
      expect(telemetry.totalPromptTokens, equals(258));
      expect(telemetry.totalCachedPromptTokens, equals(128));
      expect(telemetry.recentSamples.single.operation, equals('decision_gate'));
    });

    test('records usageMetadata once on unary, SSE stream, and SSE fallback without double counting', () async {
      final telemetry = AiCacheTelemetry();
      final unaryClient = GeminiRestClient(
        telemetry: telemetry,
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'candidates': [
                {'content': {'parts': [{'text': 'ok'}]}}
              ],
              'usageMetadata': {
                'promptTokenCount': 1000,
                'cachedContentTokenCount': 400,
                'candidatesTokenCount': 200,
                'thoughtsTokenCount': 50,
                'totalTokenCount': 1250,
              },
            }),
            200,
          );
        }),
      );
      await unaryClient.generateContent(
        apiKey: testApiKey,
        model: 'gemini-3.8-flash',
        contents: [],
        operation: 'meal_photo',
      );
      expect(telemetry.recentSamples, hasLength(1));
      expect(telemetry.totalCachedPromptTokens, equals(400));

      final sseTelemetry = AiCacheTelemetry();
      final sseClient = GeminiRestClient(
        telemetry: sseTelemetry,
        client: MockClient.streaming((request, bodyStream) async {
          final sseData =
              'data: {"candidates":[{"content":{"parts":[{"text":"A"}]}}],"usageMetadata":{"promptTokenCount":500,"cachedContentTokenCount":100}}\n\n'
              'data: {"candidates":[{"content":{"parts":[{"text":"B"}]}}],"usageMetadata":{"promptTokenCount":500,"cachedContentTokenCount":300,"candidatesTokenCount":50}}\n\n'
              'data: [DONE]\n\n';
          return http.StreamedResponse(Stream.fromIterable([utf8.encode(sseData)]), 200);
        }),
      );
      final chunks = await sseClient.streamGenerateContent(
        apiKey: testApiKey,
        model: 'gemini-3.8-flash',
        contents: [],
      ).toList();
      expect(chunks, equals(['A', 'B']));
      expect(sseTelemetry.recentSamples, hasLength(1));
      expect(sseTelemetry.totalCachedPromptTokens, equals(300));

      final fallbackTelemetry = AiCacheTelemetry();
      final fallbackClient = GeminiRestClient(
        telemetry: fallbackTelemetry,
        client: MockClient.streaming((request, bodyStream) async {
          if (request.url.toString().contains('streamGenerateContent')) {
            final controller = StreamController<List<int>>();
            controller.addError(http.ClientException('reset before first chunk'));
            return http.StreamedResponse(controller.stream, 200);
          }
          final body = jsonEncode({
            'candidates': [
              {'content': {'parts': [{'text': 'fallback'}]}}
            ],
            'usageMetadata': {'promptTokenCount': 600, 'cachedContentTokenCount': 200},
          });
          return http.StreamedResponse(Stream.fromIterable([utf8.encode(body)]), 200);
        }),
      );
      final fbChunks = await fallbackClient.streamGenerateContent(
        apiKey: testApiKey,
        model: 'gemini-3.8-flash',
        contents: [],
      ).toList();
      expect(fbChunks, equals(['fallback']));
      expect(fallbackTelemetry.recentSamples, hasLength(1));
      expect(fallbackTelemetry.totalPromptTokens, equals(600));
    });

    test('createCachedContent, getCachedContent, and deleteCachedContent execute properly', () async {
      final mockClient = MockClient((request) async {
        expect(request.headers['x-goog-api-key'], equals(cleanApiKey));
        if (request.method == 'POST' && request.url.path.endsWith('/cachedContents')) {
          return http.Response(jsonEncode({'name': 'cachedContents/12345'}), 200);
        }
        if (request.method == 'GET' && request.url.path.endsWith('/cachedContents/12345')) {
          return http.Response(jsonEncode({'name': 'cachedContents/12345', 'model': 'gemini-3.8-flash'}), 200);
        }
        if (request.method == 'DELETE' && request.url.path.endsWith('/cachedContents/12345')) {
          return http.Response('', 200);
        }
        return http.Response('Not Found', 404);
      });

      final client = GeminiRestClient(client: mockClient);
      final created = await client.createCachedContent(apiKey: testApiKey, body: {'test': true});
      expect(created['name'], equals('cachedContents/12345'));

      final retrieved = await client.getCachedContent(apiKey: testApiKey, name: 'cachedContents/12345');
      expect(retrieved['model'], equals('gemini-3.8-flash'));

      await expectLater(
        client.deleteCachedContent(apiKey: testApiKey, name: 'cachedContents/12345'),
        completes,
      );
    });

    test('streamGenerateContent rethrows 4xx/429 without unary fallback', () async {
      for (final status in [400, 401, 402, 403, 404, 422, 429]) {
        var calls = 0;
        final mockClient = MockClient.streaming((request, bodyStream) async {
          calls++;
          return http.StreamedResponse(
            Stream.fromIterable([utf8.encode('{"error":"status $status"}')]),
            status,
          );
        });
        final client = GeminiRestClient(client: mockClient);
        await expectLater(
          client.streamGenerateContent(
            apiKey: testApiKey,
            model: 'gemini-3.8-flash',
            contents: const [],
          ).toList(),
          throwsA(isA<GeminiApiException>().having((e) => e.statusCode, 'statusCode', status)),
        );
        expect(calls, equals(1));
      }
    });

    test('generateContent surfaces MAX_TOKENS and SAFETY as 422 and preserves typed network errors', () async {
      final maxTokensClient = GeminiRestClient(
        client: MockClient((_) async => http.Response(
              jsonEncode({'candidates': [{'finishReason': 'MAX_TOKENS', 'content': {'parts': []}}]}),
              200,
            )),
      );
      await expectLater(
        maxTokensClient.generateContent(apiKey: testApiKey, model: 'gemini-3.8-flash', contents: const []),
        throwsA(isA<GeminiApiException>()
            .having((e) => e.statusCode, 'statusCode', 422)
            .having((e) => e.message, 'message', contains('MAX_TOKENS'))),
      );

      final safetyClient = GeminiRestClient(
        client: MockClient((_) async => http.Response(
              jsonEncode({'promptFeedback': {'blockReason': 'SAFETY'}, 'candidates': []}),
              200,
            )),
      );
      await expectLater(
        safetyClient.generateContent(apiKey: testApiKey, model: 'gemini-3.8-flash', contents: const []),
        throwsA(isA<GeminiApiException>()
            .having((e) => e.statusCode, 'statusCode', 422)
            .having((e) => e.message, 'message', contains('SAFETY'))),
      );

      final socketClient = GeminiRestClient(
        client: MockClient((_) async => throw const SocketException('offline')),
      );
      await expectLater(
        socketClient.generateContent(apiKey: testApiKey, model: 'gemini-3.8-flash', contents: const []),
        throwsA(isA<SocketException>()),
      );

      final timeoutClient = GeminiRestClient(
        client: MockClient((_) async => throw TimeoutException('slow')),
      );
      await expectLater(
        timeoutClient.generateContent(apiKey: testApiKey, model: 'gemini-3.8-flash', contents: const []),
        throwsA(isA<TimeoutException>()),
      );
    });
  });
}
