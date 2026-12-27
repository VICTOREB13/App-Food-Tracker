import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:food_tracker/core/errors/gemini_api_exception.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/ai_error_mapper.dart';
import 'package:food_tracker/core/services/ai/ai_fallback_reason.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/platform/notification_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';

class _FakeNotificationsPlugin extends Fake implements FlutterLocalNotificationsPlugin {
  int? lastId;
  String? lastTitle;
  String? lastBody;

  @override
  Future<void> show(
    int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails, {
    String? payload,
  }) async {
    lastId = id;
    lastTitle = title;
    lastBody = body;
  }
}

class _PassThroughImageProcessor extends Fake implements ImageProcessingService {
  @override
  Future<Uint8List> compressAndResizeAsync(
    Uint8List bytes, {
    int targetMaxDimension = 768,
    int quality = 85,
  }) async => bytes;
}

void main() {
  group('AiErrorMapper ES/EN parity, quota detection, and double-wrap idempotency', () {
    test('classifies daily quota / billing / credits / MAX_TOKENS separately from RPM rate limit', () {
      const quotaErrors = <Object>[
        GeminiApiException(statusCode: 402, message: 'payment_required'),
        'insufficient_quota',
        'insufficient credits on account',
        '429 quota exceeded for metric requests per day',
        '429 RESOURCE_EXHAUSTED: limit: 0',
        'billing not enabled',
        'daily quota reached',
      ];
      for (final err in quotaErrors) {
        expect(AiErrorMapper.classify(err), equals(AiErrorKind.quotaExhausted), reason: '$err');
        expect(AiErrorMapper.isQuotaOrTokenError(err), isTrue, reason: '$err');
        expect(AiErrorMapper.isTransientNetworkError(err), isFalse, reason: '$err');
      }

      const maxTokenErrors = <Object>[
        'MAX_TOKENS: output exhausted by token limit',
        'finish_reason: length',
        'context_length_exceeded',
        'tokens exhausted',
      ];
      for (final err in maxTokenErrors) {
        expect(AiErrorMapper.classify(err), equals(AiErrorKind.maxTokens), reason: '$err');
        expect(AiErrorMapper.isQuotaOrTokenError(err), isTrue, reason: '$err');
      }

      expect(AiErrorMapper.classify('429 rate limit exceeded'), equals(AiErrorKind.rateLimited));
      expect(AiErrorMapper.isQuotaOrTokenError('429 rate limit exceeded'), isFalse);
      expect(AiErrorMapper.classify(TimeoutException('slow')), equals(AiErrorKind.timeout));
      expect(AiErrorMapper.isTransientNetworkError(const SocketException('offline')), isTrue);
      expect(AiErrorMapper.classify('SAFETY: RECITATION'), equals(AiErrorKind.safetyBlocked));
    });

    test('preserves mapped ES and EN messages when re-wrapped in Exception', () {
      final esQuota = AiErrorMapper.userFriendlyErrorMessage(
        const GeminiApiException(statusCode: 402, message: 'payment_required'),
        providerName: 'OpenRouter',
        language: 'es',
      );
      expect(
        esQuota,
        equals('Te has quedado sin cuota o tokens disponibles en OpenRouter. Revisa tu plan o clave en Ajustes.'),
      );
      expect(AiErrorMapper.userFriendlyErrorMessage(Exception(esQuota)), equals(esQuota));
      expect(AiErrorMapper.isQuotaOrTokenError(Exception(esQuota)), isTrue);

      final enQuota = AiErrorMapper.userFriendlyErrorMessage(
        'insufficient credits',
        providerName: 'OpenRouter',
        language: 'en',
      );
      expect(
        enQuota,
        equals('You have run out of quota or available tokens on OpenRouter. Check your plan or key in Settings.'),
      );
      expect(AiErrorMapper.userFriendlyErrorMessage(Exception(enQuota)), equals(enQuota));
      expect(AiErrorMapper.isQuotaOrTokenError(Exception(enQuota)), isTrue);

      final enRate = AiErrorMapper.userFriendlyErrorMessage(
        '429 too many requests',
        providerName: 'Gemini',
        language: 'en',
      );
      expect(
        enRate,
        equals('Temporary request limit reached on Gemini. Wait a few seconds and try again.'),
      );
      expect(AiErrorMapper.userFriendlyErrorMessage(Exception(enRate)), equals(enRate));
    });
  });

  group('AiFallbackReason classification and formatting', () {
    test('maps errors to stable codes and formats ES/EN labels', () {
      expect(AiFallbackReason.classify(const FormatException('bad')), equals(AiFallbackReason.parseError));
      expect(AiFallbackReason.classify('Gemini devolvió una respuesta vacía'), equals(AiFallbackReason.emptyResponse));
      expect(AiFallbackReason.classify('429 too many requests'), equals(AiFallbackReason.rateLimited));
      expect(AiFallbackReason.classify('402 insufficient credits'), equals(AiFallbackReason.quotaExhausted));
      expect(AiFallbackReason.classify('503 Service Unavailable'), equals(AiFallbackReason.serviceUnavailable));
      expect(AiFallbackReason.classify(const SocketException('down')), equals(AiFallbackReason.networkError));
      expect(AiFallbackReason.classify(TimeoutException('late')), equals(AiFallbackReason.timeout));

      expect(
        AiFallbackReason.formatForDisplay(AiFallbackReason.quotaExhausted, isEn: false),
        equals('Cuota o límite de tokens alcanzado.'),
      );
      expect(
        AiFallbackReason.formatForDisplay(AiFallbackReason.rateLimited, isEn: true),
        equals('Temporary request limit reached.'),
      );
      expect(AiFallbackReason.formatForDisplay('   ', isEn: true), isNull);
    });
  });

  group('GeminiVisionService single-shot unary non-retriable failure', () {
    test('does not retry or fall back on 402 quota exhaustion and preserves EN message', () async {
      var calls = 0;
      final mockClient = MockClient((request) async {
        calls++;
        expect(request.url.path, endsWith(':generateContent'));
        return http.Response('{"error":{"message":"insufficient credits"}}', 402);
      });
      final service = GeminiVisionService(
        apiKey: 'AIzaSyTest',
        restClient: GeminiRestClient(client: mockClient, telemetry: AiCacheTelemetry()),
        responseCache: AiResponseCache(),
        telemetry: AiCacheTelemetry(),
        imageProcessor: _PassThroughImageProcessor(),
      );

      await expectLater(
        service.analyzeMealPhoto(
          rawImageBytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2]),
          thinkingLevel: 'HIGH',
          maxOutputTokens: 16384,
          language: 'en',
        ),
        throwsA(isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('You have run out of quota or available tokens on Gemini'),
        )),
      );
      expect(calls, equals(1));
    });
  });

  group('NotificationService quota-aware failure title', () {
    test('uses dedicated quota title for quota/token exhaustion and generic title otherwise', () async {
      final fakePlugin = _FakeNotificationsPlugin();
      final service = NotificationService(plugin: fakePlugin);

      await service.showMealAnalysisFailed(
        error: 'Te has quedado sin cuota o tokens disponibles en Gemini. Revisa tu plan o clave en Ajustes.',
      );
      expect(fakePlugin.lastId, equals(NotificationService.mealFailedNotificationId));
      expect(fakePlugin.lastTitle, equals('Cuota de tokens agotada'));
      expect(fakePlugin.lastBody, contains('sin cuota o tokens'));

      await service.showMealAnalysisFailed(error: 'Se perdió la conexión a internet.');
      expect(fakePlugin.lastTitle, equals('Falló el análisis del alimento'));
      expect(fakePlugin.lastBody, contains('conexión'));
    });
  });
}
