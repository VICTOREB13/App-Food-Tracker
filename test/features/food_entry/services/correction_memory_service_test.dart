import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/features/food_entry/services/correction_memory_service.dart';

void main() {
  group('CorrectionMemoryService Unit Tests', () {
    late SharedPreferences prefs;
    late int tick;
    late CorrectionMemoryService service;
    final baseTime = DateTime.utc(2026, 12, 1, 12, 0, 0);

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      tick = 0;
      service = CorrectionMemoryService(
        prefs: prefs,
        clock: () => baseTime.add(Duration(minutes: tick++)),
      );
    });

    test('normalizeKey folds case, Spanish diacritics, punctuation, and extra spaces', () {
      expect(CorrectionMemoryService.normalizeKey('  Arroz   Blanco  '), equals('arroz blanco'));
      expect(CorrectionMemoryService.normalizeKey('Pollo Fríto, con Órégano!'), equals('pollo frito con oregano'));
      expect(CorrectionMemoryService.normalizeKey('Piña ñandú'), equals('pina nandu'));
      expect(CorrectionMemoryService.normalizeKey('   '), equals(''));
    });

    test('ignores invalid values and tiny edits below 10%, records >= 10%', () async {
      expect(await service.recordCorrection('Arroz', 0, 100), isFalse);
      expect(await service.recordCorrection('Arroz', 100, 0), isFalse);
      expect(await service.recordCorrection('Arroz', -50, 100), isFalse);
      expect(await service.recordCorrection('Arroz', double.nan, 100), isFalse);
      expect(await service.recordCorrection('   ', 100, 150), isFalse);
      expect(await service.recordCorrection('Arroz', 100, 109), isFalse);
      expect(await service.getEntries(), isEmpty);

      expect(await service.recordCorrection('Arroz', 100, 110), isTrue);
      final entries = await service.getEntries();
      expect(entries.length, equals(1));
      expect(entries.single.count, equals(1));
      expect(entries.single.avgGrams, equals(110.0));
    });

    test('updates running average across repeated normalized corrections and builds ES/EN prompt context', () async {
      await service.recordCorrection('Arroz blanco', 100, 160);
      // Single adjustment (count == 1) must NOT appear in prompt context
      expect(await service.buildPromptContext(language: 'es'), isEmpty);

      await service.recordCorrection('  arroz   blánco ', 120, 180);
      await service.recordCorrection('Pollo\nasado', 100, 150);
      await service.recordCorrection('Pollo asado', 100, 150);
      await service.recordCorrection('Pollo asado', 100, 150);

      final entries = await service.getEntries();
      expect(entries.length, equals(2));
      final rice = entries.firstWhere((e) => e.normalizedKey == 'arroz blanco');
      expect(rice.count, equals(2));
      expect(rice.avgGrams, equals(170.0));

      final esPrompt = await service.buildPromptContext(language: 'es', maxItems: 5);
      expect(esPrompt, contains('Referencias previas'));
      expect(esPrompt.indexOf('Pollo asado'), lessThan(esPrompt.indexOf('arroz blánco')));
      expect(esPrompt, contains('~150 g (ajustado 3x)'));
      expect(esPrompt, contains('~170 g (ajustado 2x)'));
      expect(esPrompt, isNot(contains('Pollo\nasado')));

      final enPrompt = await service.buildPromptContext(language: 'en', maxItems: 1);
      expect(enPrompt, contains('Past user portion adjustments'));
      expect(enPrompt, contains('Pollo asado: ~150 g (adjusted 3x)'));
      expect(enPrompt, isNot(contains('170 g')));
    });

    test('caps storage at 20 entries by evicting least recently updated items', () async {
      for (var i = 1; i <= 25; i++) {
        await service.recordCorrection('Food $i', 100, 150);
      }
      final entries = await service.getEntries();
      expect(entries.length, equals(CorrectionMemoryService.maxEntries));
      expect(entries.any((e) => e.normalizedKey == 'food 1'), isFalse);
      expect(entries.any((e) => e.normalizedKey == 'food 5'), isFalse);
      expect(entries.any((e) => e.normalizedKey == 'food 6'), isTrue);
      expect(entries.any((e) => e.normalizedKey == 'food 25'), isTrue);
    });

    test('handles corrupted stored JSON gracefully and clear() wipes entries', () async {
      await prefs.setString(CorrectionMemoryService.storageKey, '{not-valid-json');
      expect(await service.getEntries(), isEmpty);

      await service.recordCorrection('Avena', 50, 80);
      expect((await service.getEntries()).length, equals(1));

      await service.clear();
      expect(await service.getEntries(), isEmpty);
      expect(prefs.getString(CorrectionMemoryService.storageKey), isNull);
    });

    test('rejects correctedGrams < 0.1, preserves 2 decimals under 10g, and strips control chars in fromJson/prompt', () async {
      expect(await service.recordCorrection('Sal', 1.0, 0.05), isFalse);
      expect(await service.recordCorrection('Aceite', 0.5, 0.15), isTrue);
      final oil = (await service.getEntries()).single;
      expect(oil.avgGrams, equals(0.15));

      await prefs.setString(
        CorrectionMemoryService.storageKey,
        '[{"name":"Pollo\\u0000\\u001b\\nasado\\u007f","normalizedKey":"pollo asado","avgGrams":145.5,"count":3,"updatedAtIso":"2026-12-01T12:00:00Z"}]',
      );
      final loaded = (await service.getEntries()).single;
      expect(loaded.name, equals('Pollo asado'));
      final prompt = await service.buildPromptContext(language: 'es');
      expect(prompt, contains('- Pollo asado: ~146 g (ajustado 3x)'));
      expect(prompt, isNot(contains('\u0000')));
      expect(prompt, isNot(contains('\u001b')));
    });
  });
}
