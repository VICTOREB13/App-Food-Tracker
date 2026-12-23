import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/ai/ai_vision_provider_factory.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

class _MapSecureStorage extends Fake implements FlutterSecureStorage {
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
  group('AiVisionProviderFactory & SecureStorage Multi-BYOK', () {
    late _MapSecureStorage rawStorage;
    late SecureStorageService storage;
    late AiVisionProviderFactory factory;

    setUp(() {
      rawStorage = _MapSecureStorage();
      storage = SecureStorageService.withStorage(rawStorage);
      SecureStorageService.setMockInstance(storage);
      factory = AiVisionProviderFactory(storage: storage);
    });

    tearDown(() {
      SecureStorageService.resetInstance();
    });

    test('shouldRunDecisionGate returns true only for Gemini', () {
      expect(AiVisionProviderFactory.shouldRunDecisionGate(AiInferenceProvider.gemini), isTrue);
      expect(AiVisionProviderFactory.shouldRunDecisionGate(AiInferenceProvider.openRouter), isFalse);
      expect(AiVisionProviderFactory.shouldRunDecisionGate(AiInferenceProvider.openCodeGo), isFalse);
      expect(AiVisionProviderFactory.shouldRunDecisionGate(AiInferenceProvider.openCodeApi), isFalse);
    });

    test('AiInferenceProvider.fromString parses case-insensitively with Gemini fallback', () {
      expect(AiInferenceProvider.fromString('OPENROUTER'), equals(AiInferenceProvider.openRouter));
      expect(AiInferenceProvider.fromString(' opencode_go '), equals(AiInferenceProvider.openCodeGo));
      expect(AiInferenceProvider.fromString('opencode_api'), equals(AiInferenceProvider.openCodeApi));
      expect(AiInferenceProvider.fromString('unknown'), equals(AiInferenceProvider.gemini));
      expect(AiInferenceProvider.fromString(null), equals(AiInferenceProvider.gemini));
    });

    test('SecureStorageService isolates per-provider keys/models and preserves Gemini legacy keys', () async {
      await storage.setGeminiApiKey('AIzaLegacy');
      await storage.setSelectedGeminiModel('gemini-3.8-flash');

      expect(await storage.getApiKeyForProvider(AiInferenceProvider.gemini), equals('AIzaLegacy'));
      expect(await storage.getModelForProvider(AiInferenceProvider.gemini), equals('gemini-3.8-flash'));

      await storage.setApiKeyForProvider(AiInferenceProvider.openRouter, '  sk-or-123  ');
      await storage.setModelForProvider(AiInferenceProvider.openRouter, 'openai/gpt-4o-mini');
      await storage.setApiKeyForProvider(AiInferenceProvider.openCodeGo, 'oc-go-456');
      await storage.setApiKeyForProvider(AiInferenceProvider.openCodeApi, 'oc-api-789');

      expect(rawStorage.data['gemini_api_key'], equals('AIzaLegacy'));
      expect(rawStorage.data['openrouter_api_key'], equals('sk-or-123'));
      expect(rawStorage.data['openrouter_selected_model'], equals('openai/gpt-4o-mini'));
      expect(await storage.getApiKeyForProvider(AiInferenceProvider.openCodeGo), equals('oc-go-456'));
      expect(await storage.getApiKeyForProvider(AiInferenceProvider.openCodeApi), equals('oc-api-789'));

      await storage.deleteApiKeyForProvider(AiInferenceProvider.openRouter);
      await storage.deleteModelForProvider(AiInferenceProvider.openRouter);
      expect(await storage.getApiKeyForProvider(AiInferenceProvider.openRouter), isNull);
      expect(await storage.getModelForProvider(AiInferenceProvider.openRouter), isNull);
      expect(await storage.getApiKeyForProvider(AiInferenceProvider.gemini), equals('AIzaLegacy'));
    });

    test('resolveActiveProvider resolves all four providers and throws descriptive StateError when key missing', () async {
      await storage.setAiInferenceProvider(AiInferenceProvider.openRouter);
      await expectLater(
        () => factory.resolveActiveProvider(),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('OpenRouter'))),
      );

      for (final provider in AiInferenceProvider.values) {
        await storage.setAiInferenceProvider(provider);
        await storage.setApiKeyForProvider(provider, 'key-${provider.storageValue}');
        final resolved = await factory.resolveActiveProvider();

        if (provider == AiInferenceProvider.gemini) {
          expect(resolved, isA<GeminiVisionService>());
          expect((resolved as GeminiVisionService).modelName, equals(provider.defaultModel));
        } else {
          expect(resolved, isA<OpenAiCompatibleVisionService>());
          final openAi = resolved as OpenAiCompatibleVisionService;
          expect(openAi.provider, equals(provider));
          expect(openAi.modelName, equals(provider.defaultModel));
        }
      }
    });
  });
}
