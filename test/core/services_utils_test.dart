import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/gemini_resilience_helper.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';
import 'package:food_tracker/features/food_entry/services/food_search_coordinator.dart';
import 'package:food_tracker/features/food_entry/services/meal_image_file_namer.dart';

void main() {
  group('SHA-256 pure-Dart utility tests', () {
    test('matches official NIST FIPS 180-4 test vectors', () {
      expect(
        sha256String(''),
        equals('e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'),
      );
      expect(
        sha256String('abc'),
        equals('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'),
      );
      expect(
        sha256String('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
        equals('248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1'),
      );
    });

    test('handles binary bytes and UTF-8 multibyte text', () {
      expect(
        sha256Hex(const [0x00, 0x01, 0x02, 0xFF, 0x80, 0x7F]),
        equals('76d3f9e801976304b3d22e470369c39a1b01b044016366d49222f641c66f7176'),
      );
      expect(
        sha256String('Comida casera: plátano y café'),
        equals('3deddda625445b0b5946893cfa0079946fbb1495105818a9bcce4ca51adb0673'),
      );
    });

    test('handles block padding boundaries (55, 56, and 64 bytes)', () {
      expect(
        sha256String('a' * 55),
        equals('9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318'),
      );
      expect(
        sha256String('a' * 56),
        equals('b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a'),
      );
      expect(
        sha256String('a' * 64),
        equals('ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb'),
      );
    });
  });

  group('FoodSearchCoordinator Tests', () {
    test('search returns empty list for short queries', () async {
      final results = await FoodSearchCoordinator.instance.search('a');
      expect(results, isEmpty);
    });

    test('search finds local items with Local badge', () async {
      final results = await FoodSearchCoordinator.instance.search('Pollo');
      expect(results, isNotEmpty);
      final first = results.first;
      expect(first.name.toLowerCase(), contains('pollo'));
      expect(first.caloriesPer100g, greaterThan(0));
      expect(first.sourceBadgeLabel, equals('Local'));
    });
  });

  group('Ingredient Substitution Prompt Tests', () {
    test('builds accurate user prompt with items and substitution', () {
      final prompt = GeminiResilienceHelper.buildSubstitutionUserPrompt(
        currentItemsSummary: [
          'Arroz blanco (150g - 195 kcal)',
          'Mortadela (60g - 180 kcal)',
          'Plátano maduro frito (80g - 210 kcal)',
        ],
        oldIngredient: 'Mortadela',
        newIngredient: 'Jamón de pavo bajo en sodio',
        userNotes: 'Sustituí el embutido por pechuga de pavo horneada',
        dishwareDiameterCm: 26.0,
      );

      expect(prompt, contains("El comensal corrigió el ingrediente 'Mortadela' por 'Jamón de pavo bajo en sodio'."));
      expect(prompt, contains('Conserva el volumen y la distribución espacial de la foto'));
      expect(prompt, contains('recalcula los macronutrientes'));
      expect(prompt, contains('micronutrientes específicos'));
      expect(prompt, contains('26.0 cm de diámetro'));
      expect(prompt, contains('- Arroz blanco (150g - 195 kcal)'));
      expect(prompt, contains('- Mortadela (60g - 180 kcal)'));
      expect(prompt, contains('Notas del comensal: Sustituí el embutido por pechuga de pavo horneada'));
    });

    test('builds substitution prompt without optional dishware and notes', () {
      final prompt = GeminiResilienceHelper.buildSubstitutionUserPrompt(
        currentItemsSummary: [
          'Huevo frito (50g - 90 kcal)',
        ],
        oldIngredient: 'Huevo frito',
        newIngredient: 'Tofu revuelto',
      );

      expect(prompt, contains("El comensal corrigió el ingrediente 'Huevo frito' por 'Tofu revuelto'."));
      expect(prompt, contains('- Huevo frito (50g - 90 kcal)'));
      expect(prompt, isNot(contains('Escala métrica de referencia del plato')));
      expect(prompt, isNot(contains('Notas del comensal')));
    });
  });

  group('AiCacheTelemetry Unit Tests', () {
    test('zero-division guards return 0.0 on empty telemetry', () {
      final telemetry = AiCacheTelemetry(maxWindowSize: 5);

      expect(telemetry.localCacheHits, equals(0));
      expect(telemetry.localCacheMisses, equals(0));
      expect(telemetry.localCacheHitRatePercent, equals(0.0));
      expect(telemetry.remoteCacheHitRatePercent, equals(0.0));
      expect(telemetry.totalPromptTokens, equals(0));
      expect(telemetry.totalCachedPromptTokens, equals(0));
      expect(telemetry.totalCandidatesTokens, equals(0));
      expect(telemetry.totalThoughtsTokens, equals(0));

      final emptyMetric = AiUsageMetrics(
        model: 'gemini-3.8-flash',
        operation: 'meal_photo',
        timestamp: DateTime(2026, 12, 22),
      );
      expect(emptyMetric.remoteCacheHitRatio, equals(0.0));
    });

    test('computes local and remote cache hit rates accurately', () {
      final telemetry = AiCacheTelemetry(maxWindowSize: 10);
      telemetry.recordLocalCacheMiss();
      telemetry.recordLocalCacheHit(model: 'gemini-3.8-flash', operation: 'meal_photo');
      telemetry.recordLocalCacheMiss();
      telemetry.recordLocalCacheHit(model: 'gemini-3.8-flash', operation: 'diet_advisor');

      telemetry.recordRemoteUsage(AiUsageMetrics(
        model: 'gemini-3.8-flash',
        operation: 'meal_photo',
        promptTokenCount: 1000,
        cachedContentTokenCount: 250,
        candidatesTokenCount: 200,
        thoughtsTokenCount: 50,
        totalTokenCount: 1250,
        timestamp: DateTime(2026, 12, 22),
      ));

      expect(telemetry.localCacheHits, equals(2));
      expect(telemetry.localCacheMisses, equals(2));
      expect(telemetry.localCacheHitRatePercent, equals(50.0));
      expect(telemetry.totalPromptTokens, equals(1000));
      expect(telemetry.totalCachedPromptTokens, equals(250));
      expect(telemetry.totalCandidatesTokens, equals(200));
      expect(telemetry.totalThoughtsTokens, equals(50));
      expect(telemetry.remoteCacheHitRatePercent, equals(25.0));

      final summary = telemetry.toSummaryMap();
      expect(summary['local_cache_hit_rate_percent'], equals(50.0));
      expect(summary['remote_cache_hit_rate_percent'], equals(25.0));
      expect(summary['sample_count'], equals(3));
    });

    test('evicts oldest samples past maxWindowSize and reset clears counters', () {
      final telemetry = AiCacheTelemetry(maxWindowSize: 2);
      final ts = DateTime(2026, 12, 22);

      telemetry.recordRemoteUsage(AiUsageMetrics(
        model: 'm1',
        operation: 'op1',
        promptTokenCount: 100,
        cachedContentTokenCount: 10,
        timestamp: ts,
      ));
      telemetry.recordRemoteUsage(AiUsageMetrics(
        model: 'm2',
        operation: 'op2',
        promptTokenCount: 200,
        cachedContentTokenCount: 100,
        timestamp: ts,
      ));
      telemetry.recordRemoteUsage(AiUsageMetrics(
        model: 'm3',
        operation: 'op3',
        promptTokenCount: 300,
        cachedContentTokenCount: 150,
        timestamp: ts,
      ));

      expect(telemetry.recentSamples, hasLength(2));
      expect(telemetry.recentSamples.first.model, equals('m2'));
      expect(telemetry.recentSamples.last.model, equals('m3'));
      expect(telemetry.totalPromptTokens, equals(500));
      expect(telemetry.totalCachedPromptTokens, equals(250));
      expect(telemetry.remoteCacheHitRatePercent, equals(50.0));

      telemetry.reset();
      expect(telemetry.recentSamples, isEmpty);
      expect(telemetry.localCacheHits, equals(0));
      expect(telemetry.localCacheMisses, equals(0));
      expect(telemetry.totalPromptTokens, equals(0));
    });
  });

  group('Gemini Multimodal Speech and Video Frames Prompt Tests', () {
    test('builds natural speech prompt with transcription directives', () {
      final prompt = GeminiResilienceHelper.buildSpeechUserPrompt(
        userNotes: 'Comí rápido antes de entrenar',
      );

      expect(prompt, contains('El comensal describe por voz natural los alimentos que consumió.'));
      expect(prompt, contains('Escucha minuciosamente el audio, transcribe e identifica'));
      expect(prompt, contains('fibra_g, sodio_mg, azucar_g'));
      expect(prompt, contains('Notas adicionales del comensal: Comí rápido antes de entrenar'));
    });

    test('builds video frames volumetric prompt with 3D and multi-angle directives', () {
      final prompt = GeminiResilienceHelper.buildVideoFramesUserPrompt(
        framesCount: 3,
        userNotes: 'Plato hondo con sopa',
        dishwareDiameterCm: 22.5,
      );

      expect(prompt, contains('Se proporcionan 3 fotogramas clave de video'));
      expect(prompt, contains('inferencia volumétrica tridimensional'));
      expect(prompt, contains('22.5 cm de diámetro'));
      expect(prompt, contains('Notas del comensal: Plato hondo con sopa'));
    });

    test('GeminiVisionService has valid speech and video frame analysis signatures', () {
      final service = GeminiVisionService(apiKey: 'dummy_key');

      expect(service.apiKey, 'dummy_key');
      expect(service.modelName, 'gemini-3.8-flash');

      // Verify methods exist and can be referenced
      expect(service.analyzeSpeechMeal, isA<Function>());
      expect(service.analyzeVideoFramesMeal, isA<Function>());
    });
  });

  group('MealImageFileNamer Unit Tests', () {
    test('getMealTypeCode converts standard types and synonyms', () {
      expect(MealImageFileNamer.getMealTypeCode('Desayuno'), equals('B'));
      expect(MealImageFileNamer.getMealTypeCode('Breakfast'), equals('B'));
      expect(MealImageFileNamer.getMealTypeCode('Almuerzo'), equals('L'));
      expect(MealImageFileNamer.getMealTypeCode('Lunch'), equals('L'));
      expect(MealImageFileNamer.getMealTypeCode('Cena'), equals('D'));
      expect(MealImageFileNamer.getMealTypeCode('Dinner'), equals('D'));
      expect(MealImageFileNamer.getMealTypeCode('Snack'), equals('S'));
      expect(MealImageFileNamer.getMealTypeCode('Merienda'), equals('S'));
      expect(MealImageFileNamer.getMealTypeCode('Desconocido'), equals('O'));
      expect(MealImageFileNamer.getMealTypeCode(null), equals('O'));
    });

    test('getMealTypeFromCode maps codes to Spanish meal names', () {
      expect(MealImageFileNamer.getMealTypeFromCode('B'), equals('Desayuno'));
      expect(MealImageFileNamer.getMealTypeFromCode('L'), equals('Almuerzo'));
      expect(MealImageFileNamer.getMealTypeFromCode('D'), equals('Cena'));
      expect(MealImageFileNamer.getMealTypeFromCode('S'), equals('Snack'));
      expect(MealImageFileNamer.getMealTypeFromCode('O'), equals('Otro'));
    });

    test('parseMealImageFileName correctly decodes standard filename pattern', () {
      const fileName = '2026_09_13_B_01.jpg';
      final info = MealImageFileNamer.parseMealImageFileName(fileName);

      expect(info, isNotNull);
      expect(info!.year, equals('2026'));
      expect(info.month, equals('09'));
      expect(info.day, equals('13'));
      expect(info.typeCode, equals('B'));
      expect(info.mealType, equals('Desayuno'));
      expect(info.index, equals(1));
    });

    test('parseMealImageFileName returns null for non-compliant names', () {
      expect(MealImageFileNamer.parseMealImageFileName('random_photo.jpg'), isNull);
      expect(MealImageFileNamer.parseMealImageFileName('2026-09-13-B-01.png'), isNull);
      expect(MealImageFileNamer.parseMealImageFileName('2026_13_40_B_01.jpg'), isNull);
    });

    test('generateMealImageFileName creates properly formatted string', () async {
      final name = await MealImageFileNamer.generateMealImageFileName(
        date: DateTime(2026, 9, 13),
        mealType: 'Lunch',
        explicitIndex: 2,
      );

      expect(name, equals('2026_09_13_L_02.jpg'));
    });

    test('filterMealImages matches requested criteria', () {
      final paths = [
        'C:/photos/2026_09_13_B_01.jpg',
        'C:/photos/2026_09_13_L_01.jpg',
        'C:/photos/2026_09_14_D_01.jpg',
      ];

      final dayFiltered = MealImageFileNamer.filterMealImages(
        paths,
        date: DateTime(2026, 9, 13),
      );
      expect(dayFiltered.length, equals(2));

      final typeFiltered = MealImageFileNamer.filterMealImages(
        paths,
        mealType: 'Breakfast',
      );
      expect(typeFiltered.length, equals(1));
      expect(typeFiltered.first.mealType, equals('Desayuno'));
    });
  });
}
