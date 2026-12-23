import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';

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
}
