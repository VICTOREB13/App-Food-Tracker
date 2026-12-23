import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:food_tracker/core/services/ai/gemini_cache_service.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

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
  }) async =>
      data[key];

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
  }) async =>
      data.remove(key);
}

void main() {
  group('GeminiCacheService Unit Tests', () {
    late _FakeSecureStorage fakeStorage;
    late SecureStorageService secureStorage;

    setUp(() async {
      fakeStorage = _FakeSecureStorage();
      secureStorage = SecureStorageService.withStorage(fakeStorage);
      await secureStorage.setGeminiApiKey('AIzaSyCacheKey');
    });

    test('resolveMinTokenThreshold maps thresholds per Gemini model family', () {
      expect(GeminiCacheService.resolveMinTokenThreshold('gemini-3.8-flash'), equals(4096));
      expect(GeminiCacheService.resolveMinTokenThreshold('gemini-4-hydrogen'), equals(4096));
      expect(GeminiCacheService.resolveMinTokenThreshold('models/gemini-3.1-pro'), equals(4096));
      expect(GeminiCacheService.resolveMinTokenThreshold('gemini-2.5-flash'), equals(2048));
      expect(GeminiCacheService.resolveMinTokenThreshold('gemini-1.5-pro'), equals(32768));
    });

    test('canonicalizeContext normalizes CRLF and trims surrounding whitespace', () {
      expect(
        GeminiCacheService.canonicalizeContext('  Linea 1\r\nLinea 2  '),
        equals('Linea 1\nLinea 2'),
      );
      expect(GeminiCacheService.canonicalizeContext(null), isEmpty);
    });

    test('skips remote cache creation when estimated tokens are below threshold', () async {
      var httpCalls = 0;
      final mockClient = MockClient((request) async {
        httpCalls++;
        return http.Response(jsonEncode({'name': 'cachedContents/unused'}), 200);
      });

      final service = GeminiCacheService(
        restClient: GeminiRestClient(client: mockClient),
        secureStorage: secureStorage,
      );

      final result = await service.getOrCreateCachedContext(
        model: 'gemini-3.8-flash',
        systemInstruction: 'Regla clinica',
        masterPrompt: 'Contexto corto',
      );

      expect(result, isNull);
      expect(httpCalls, equals(0));
    });

    test('preserves systemInstruction, reuses canonical signature, and deletes stale cache', () async {
      var createCount = 0;
      final deletedNames = <String>[];
      final deleteCompleter = Completer<void>();
      Map<String, dynamic>? lastCreatePayload;

      final mockClient = MockClient((request) async {
        if (request.method == 'POST' && request.url.path.endsWith('/cachedContents')) {
          createCount++;
          lastCreatePayload = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({'name': 'cachedContents/cache_$createCount'}),
            200,
          );
        }
        if (request.method == 'DELETE') {
          deletedNames.add(request.url.path);
          if (!deleteCompleter.isCompleted) deleteCompleter.complete();
          return http.Response('', 200);
        }
        return http.Response('Not found', 404);
      });

      final service = GeminiCacheService(
        restClient: GeminiRestClient(client: mockClient),
        secureStorage: secureStorage,
        minTokensForCache: 10,
      );

      final first = await service.getOrCreateCachedContext(
        model: 'models/gemini-3.1-pro',
        systemInstruction: 'Reglas base\r\nVolumetricas',
        masterPrompt: 'Usuario: Victor\r\nMeta: 2000 kcal',
        pantryContext: 'Avena Quaker',
        language: 'es',
      );

      expect(first, equals('cachedContents/cache_1'));
      expect(lastCreatePayload?['model'], equals('models/gemini-3.1-pro-preview'));
      expect(
        lastCreatePayload?['systemInstruction'],
        equals({
          'parts': [
            {'text': 'Reglas base\nVolumetricas'}
          ],
        }),
      );
      expect(
        lastCreatePayload?['contents'],
        equals([
          {
            'role': 'user',
            'parts': [
              {'text': 'Usuario: Victor\nMeta: 2000 kcal\nAvena Quaker'}
            ],
          }
        ]),
      );

      // Identical canonical content (LF vs CRLF) reuses active cache without extra POST.
      final reused = await service.getOrCreateCachedContext(
        model: 'gemini-3.1-pro-preview',
        systemInstruction: '  Reglas base\nVolumetricas  ',
        masterPrompt: 'Usuario: Victor\nMeta: 2000 kcal',
        pantryContext: 'Avena Quaker',
        language: 'es',
      );
      expect(reused, equals('cachedContents/cache_1'));
      expect(createCount, equals(1));

      // Changing pantry context creates a new cache and deletes the superseded one.
      final replaced = await service.getOrCreateCachedContext(
        model: 'gemini-3.1-pro-preview',
        systemInstruction: 'Reglas base\nVolumetricas',
        masterPrompt: 'Usuario: Victor\nMeta: 2000 kcal',
        pantryContext: 'Harina PAN',
        language: 'es',
      );
      expect(replaced, equals('cachedContents/cache_2'));
      expect(createCount, equals(2));

      await deleteCompleter.future.timeout(const Duration(seconds: 2));
      expect(deletedNames.any((p) => p.endsWith('/cachedContents/cache_1')), isTrue);
    });

    test('returns null without HTTP call when masterPrompt and pantryContext are empty', () async {
      var httpCalls = 0;
      final client = MockClient((_) async {
        httpCalls++;
        return http.Response('{}', 200);
      });
      final service = GeminiCacheService(
        restClient: GeminiRestClient(client: client),
        secureStorage: secureStorage,
        minTokensForCache: 5,
      );

      final result = await service.getOrCreateCachedContext(
        model: 'gemini-3.1-pro-preview',
        systemInstruction: 'A' * 200,
        masterPrompt: '   ',
        pantryContext: '',
      );

      expect(result, isNull);
      expect(httpCalls, equals(0));
    });
  });
}
