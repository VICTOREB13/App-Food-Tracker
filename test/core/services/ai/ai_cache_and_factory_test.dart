import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';
import 'package:food_tracker/core/services/ai/ai_vision_provider_factory.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

import '../../../support/fake_secure_storage.dart';

void main() {
  group('AiResponseCache Unit Tests', () {
    test('buildMealKey is deterministic across line endings, whitespace, and model prefix', () {
      final bytes = Uint8List.fromList([0xFF, 0xD8, 0x01, 0x02, 0x03]);
      final keyA = AiResponseCache.buildMealKey(
        operation: 'meal_photo',
        model: 'models/gemini-3.8-flash',
        language: 'ES',
        thinkingLevel: 'medium',
        masterPrompt: 'Linea 1\r\nLinea 2  ',
        pantryContext: 'Despensa: Avena',
        userContext: '  Almuerzo  ',
        dishwareDiameterCm: 26.0,
        mediaPayloads: [bytes],
      );
      final keyB = AiResponseCache.buildMealKey(
        operation: 'meal_photo',
        model: 'gemini-3.8-flash',
        language: 'es',
        thinkingLevel: 'MEDIUM',
        masterPrompt: 'Linea 1\nLinea 2',
        pantryContext: 'Despensa: Avena',
        userContext: 'Almuerzo',
        dishwareDiameterCm: 26.0,
        mediaPayloads: [Uint8List.fromList([0xFF, 0xD8, 0x01, 0x02, 0x03])],
      );
      final keyDifferentImage = AiResponseCache.buildMealKey(
        operation: 'meal_photo',
        model: 'gemini-3.8-flash',
        language: 'es',
        thinkingLevel: 'MEDIUM',
        masterPrompt: 'Linea 1\nLinea 2',
        pantryContext: 'Despensa: Avena',
        userContext: 'Almuerzo',
        dishwareDiameterCm: 26.0,
        mediaPayloads: [Uint8List.fromList([0xFF, 0xD8, 0x01, 0x02, 0x04])],
      );

      expect(keyA, equals(keyB));
      expect(keyA, startsWith('meal_photo:'));
      expect(keyA.length, equals('meal_photo:'.length + 64));
      expect(keyA, isNot(equals(keyDifferentImage)));
    });

    test('enforces O(1) LRU eviction on maxEntries', () {
      final cache = AiResponseCache(maxEntries: 2);
      cache.put<String>('a', 'alpha');
      cache.put<String>('b', 'beta');

      // Accessing 'a' makes 'b' the least recently used entry.
      expect(cache.get<String>('a'), equals('alpha'));

      cache.put<String>('c', 'gamma');
      expect(cache.length, equals(2));
      expect(cache.get<String>('b'), isNull);
      expect(cache.get<String>('a'), equals('alpha'));
      expect(cache.get<String>('c'), equals('gamma'));
    });

    test('expires entries deterministically via injected clock without Future.delayed', () {
      var now = DateTime(2026, 12, 22, 12, 0, 0);
      final cache = AiResponseCache(
        defaultTtl: const Duration(minutes: 30),
        clock: () => now,
      );

      cache.put<String>('meal_photo:1', 'cached_meal');
      now = now.add(const Duration(minutes: 30));
      expect(cache.get<String>('meal_photo:1'), equals('cached_meal'));

      now = now.add(const Duration(seconds: 1));
      expect(cache.get<String>('meal_photo:1'), isNull);
      expect(cache.length, equals(0));
    });

    test('guards type mismatch and supports invalidatePrefix and clear', () {
      final cache = AiResponseCache();
      cache.put<String>('meal_photo:1', 'text_value');
      cache.put<String>('diet_advisor:1', 'advisor_value');

      expect(cache.get<int>('meal_photo:1'), isNull);
      expect(cache.get<String>('meal_photo:1'), equals('text_value'));

      cache.invalidatePrefix('meal_photo:');
      expect(cache.get<String>('meal_photo:1'), isNull);
      expect(cache.get<String>('diet_advisor:1'), equals('advisor_value'));

      cache.clear();
      expect(cache.length, equals(0));
    });
  });

  group('AiVisionProviderFactory & SecureStorage Multi-BYOK', () {
    late FakeSecureStorage rawStorage;
    late SecureStorageService storage;
    late AiVisionProviderFactory factory;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      rawStorage = FakeSecureStorage();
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
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('openrouter_selected_model'), equals('openai/gpt-4o-mini'));
      expect(rawStorage.data.containsKey('openrouter_selected_model'), isFalse);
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
