import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

void main() {
  const bannedSlopTerms = <String>[
    'holístico',
    'holistico',
    'holistic',
    'sinergia',
    'synergy',
    'paradigma',
    'paradigm',
    'vanguardia',
    'viaje digital',
    'desbloquea el potencial',
    'solución integral',
    'catalizador',
    'experiencia transformadora',
    'empoderamiento',
    'revolucionario',
  ];

  Map<String, String> collectV18Values(AppLocalizations l10n) => <String, String>{
        'queueQueued': l10n.queueQueued,
        'queueOptimizingPhoto': l10n.queueOptimizingPhoto,
        'queueOptimizingAngles': l10n.queueOptimizingAngles(3),
        'queueCompressingImage': l10n.queueCompressingImage,
        'queueSavingPhoto': l10n.queueSavingPhoto,
        'queueEvaluatingImage': l10n.queueEvaluatingImage,
        'queueNotFood': l10n.queueNotFood,
        'queueLowQuality': l10n.queueLowQuality,
        'queueQueryingModel': l10n.queueQueryingModel('gemini-2.5-flash'),
        'queueSavingResult': l10n.queueSavingResult,
        'queueCompleted': l10n.queueCompleted,
        'queueFailed': l10n.queueFailed,
        'queueResuming': l10n.queueResuming,
        'queueRetrying': l10n.queueRetrying,
        'queueUnclassifiedMeal': l10n.queueUnclassifiedMeal,
        'queueImageMissingError': l10n.queueImageMissingError,
        'queueRetryImageMissingError': l10n.queueRetryImageMissingError,
        'photoCounterBadge': l10n.photoCounterBadge(2, 3),
        'aiVolumetricReasoningTitle': l10n.aiVolumetricReasoningTitle,
        'aiErrorMarginLabel': l10n.aiErrorMarginLabel(45),
        'aiDecisionGateFallbackChip': l10n.aiDecisionGateFallbackChip,
        'aiAtwaterWarningTitle': l10n.aiAtwaterWarningTitle,
        'aiAtwaterWarningSummary': l10n.aiAtwaterWarningSummary(2),
      };

  group('v1.8 ES/EN L10n keys', () {
    test('all ES and EN getters return non-empty, plain-language strings', () {
      final es = collectV18Values(AppLocalizationsEs());
      final en = collectV18Values(AppLocalizationsEn());

      expect(es.keys, equals(en.keys));
      expect(es.length, equals(23));

      for (final entry in es.entries) {
        final value = entry.value.trim();
        expect(value, isNotEmpty, reason: 'ES ${entry.key} must not be empty');
        final lower = value.toLowerCase();
        for (final term in bannedSlopTerms) {
          expect(lower.contains(term), isFalse, reason: 'ES ${entry.key} contains "$term"');
        }
      }

      for (final entry in en.entries) {
        final value = entry.value.trim();
        expect(value, isNotEmpty, reason: 'EN ${entry.key} must not be empty');
        final lower = value.toLowerCase();
        for (final term in bannedSlopTerms) {
          expect(lower.contains(term), isFalse, reason: 'EN ${entry.key} contains "$term"');
        }
      }
    });

    test('parameterized getters interpolate arguments accurately', () {
      final es = AppLocalizationsEs();
      final en = AppLocalizationsEn();

      expect(es.queueOptimizingAngles(3), contains('3'));
      expect(en.queueOptimizingAngles(3), contains('3'));
      expect(es.queueQueryingModel('gemini-2.5-pro'), contains('gemini-2.5-pro'));
      expect(en.queueQueryingModel('gemini-2.5-pro'), contains('gemini-2.5-pro'));
      expect(es.photoCounterBadge(1, 3), equals('1/3'));
      expect(en.photoCounterBadge(2, 3), equals('2/3'));
      expect(es.aiErrorMarginLabel(60), equals('±60 kcal'));
      expect(en.aiErrorMarginLabel(60), equals('±60 kcal'));
      expect(es.aiAtwaterWarningSummary(2), contains('2'));
      expect(en.aiAtwaterWarningSummary(2), contains('2'));
    });

    test('queue labels and warning strings stay distinct within each locale', () {
      final esQueue = <String>[
        AppLocalizationsEs().queueQueued,
        AppLocalizationsEs().queueOptimizingPhoto,
        AppLocalizationsEs().queueCompressingImage,
        AppLocalizationsEs().queueSavingPhoto,
        AppLocalizationsEs().queueEvaluatingImage,
        AppLocalizationsEs().queueNotFood,
        AppLocalizationsEs().queueLowQuality,
        AppLocalizationsEs().queueSavingResult,
        AppLocalizationsEs().queueCompleted,
        AppLocalizationsEs().queueFailed,
        AppLocalizationsEs().queueResuming,
        AppLocalizationsEs().queueRetrying,
        AppLocalizationsEs().queueUnclassifiedMeal,
        AppLocalizationsEs().queueImageMissingError,
        AppLocalizationsEs().queueRetryImageMissingError,
      ];
      final enQueue = <String>[
        AppLocalizationsEn().queueQueued,
        AppLocalizationsEn().queueOptimizingPhoto,
        AppLocalizationsEn().queueCompressingImage,
        AppLocalizationsEn().queueSavingPhoto,
        AppLocalizationsEn().queueEvaluatingImage,
        AppLocalizationsEn().queueNotFood,
        AppLocalizationsEn().queueLowQuality,
        AppLocalizationsEn().queueSavingResult,
        AppLocalizationsEn().queueCompleted,
        AppLocalizationsEn().queueFailed,
        AppLocalizationsEn().queueResuming,
        AppLocalizationsEn().queueRetrying,
        AppLocalizationsEn().queueUnclassifiedMeal,
        AppLocalizationsEn().queueImageMissingError,
        AppLocalizationsEn().queueRetryImageMissingError,
      ];

      expect(esQueue.toSet().length, equals(esQueue.length));
      expect(enQueue.toSet().length, equals(enQueue.length));
    });
  });
}
