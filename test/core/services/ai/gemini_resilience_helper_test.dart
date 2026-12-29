import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
import 'package:food_tracker/core/services/ai/gemini_resilience_helper.dart';

void main() {
  group('GeminiResilienceHelper Tests', () {
    test('isRetriableError identifies 429, 500, 502, 503, 504, timeouts, handshake, socket and FormatException errors', () {
      expect(GeminiResilienceHelper.isRetriableError('Exception: 429 ResourceExhausted'), isTrue);
      expect(GeminiResilienceHelper.isRetriableError('Exception: 500 Internal Server Error'), isTrue);
      expect(GeminiResilienceHelper.isRetriableError('Exception: 502 Bad Gateway'), isTrue);
      expect(GeminiResilienceHelper.isRetriableError('Exception: 503 Service Unavailable'), isTrue);
      expect(GeminiResilienceHelper.isRetriableError('Exception: 504 Gateway Timeout'), isTrue);
      expect(GeminiResilienceHelper.isRetriableError('SocketException: Connection timed out'), isTrue);
      expect(GeminiResilienceHelper.isRetriableError(const SocketException('Failed host lookup')), isTrue);
      expect(GeminiResilienceHelper.isRetriableError(const HttpException('Connection reset')), isTrue);
      expect(GeminiResilienceHelper.isRetriableError(const HandshakeException('Handshake error in client')), isTrue);
      expect(GeminiResilienceHelper.isRetriableError(const FormatException('Unexpected character in chunk')), isTrue);
      expect(GeminiResilienceHelper.isRetriableError('FormatException: Unexpected end of input'), isTrue);
      expect(GeminiResilienceHelper.isRetriableError('Exception: Gemini devolvió una respuesta vacía'), isTrue);
      expect(GeminiResilienceHelper.isRetriableError('Exception: 400 Bad Request'), isFalse);
      expect(GeminiResilienceHelper.isRetriableError('Exception: 401 Unauthorized'), isFalse);
    });

    test('executeWithRetry succeeds on first attempt without delay', () async {
      int attempts = 0;
      final result = await GeminiResilienceHelper.executeWithRetry<String>(
        primaryModel: 'gemini-3.8-flash',
        action: (attempt, currentModel) async {
          attempts++;
          return 'success';
        },
      );

      expect(result, equals('success'));
      expect(attempts, equals(1));
    });

    test('executeWithRetry retries transient 429 errors and succeeds', () async {
      int attempts = 0;
      final result = await GeminiResilienceHelper.executeWithRetry<String>(
        primaryModel: 'gemini-3.8-flash',
        customDelays: [const Duration(milliseconds: 10), const Duration(milliseconds: 20)],
        addJitter: false,
        action: (attempt, currentModel) async {
          attempts++;
          if (attempt == 0) {
            throw Exception('429 Quota Exceeded');
          }
          return 'recovered';
        },
      );

      expect(result, equals('recovered'));
      expect(attempts, equals(2));
    });

    test('executeWithRetry falls back to default secondary model (gemini-2.5-flash) on repeated failures', () async {
      final modelsUsed = <String>[];
      final result = await GeminiResilienceHelper.executeWithRetry<String>(
        primaryModel: 'gemini-3.8-flash',
        customDelays: [const Duration(milliseconds: 10), const Duration(milliseconds: 20)],
        addJitter: false,
        action: (attempt, currentModel) async {
          modelsUsed.add(currentModel);
          if (attempt < 2) {
            throw Exception('503 Service Unavailable');
          }
          return 'ok_from_$currentModel';
        },
      );

      expect(result, equals('ok_from_gemini-3.6-flash'));
      expect(modelsUsed, contains('gemini-3.6-flash'));
    });

    test('executeWithRetry retries on FormatException and recovers with fallback model', () async {
      final modelsUsed = <String>[];
      final result = await GeminiResilienceHelper.executeWithRetry<String>(
        primaryModel: 'gemini-3.8-flash',
        customDelays: [const Duration(milliseconds: 5), const Duration(milliseconds: 10)],
        addJitter: false,
        action: (attempt, currentModel) async {
          modelsUsed.add(currentModel);
          if (attempt == 0) {
            throw const FormatException('Unexpected character in chunk stream');
          } else if (attempt == 1) {
            throw const FormatException('Unfinished JSON token in streaming buffer');
          }
          return 'recovered_from_$currentModel';
        },
      );

      expect(result, equals('recovered_from_gemini-3.6-flash'));
      expect(modelsUsed.length, equals(3));
      expect(modelsUsed.last, equals('gemini-3.6-flash'));
    });

    test('buildUserPrompt appends dishware diameter metric scale when provided', () {
      final promptWithScale = GeminiResilienceHelper.buildUserPrompt(
        dishwareDiameterCm: 26.5,
        userContext: 'Cena ligera',
      );

      expect(promptWithScale, contains('Escala métrica de referencia del comensal'));
      expect(promptWithScale, contains('26.5 cm'));
      expect(promptWithScale, contains('Cena ligera'));
      expect(promptWithScale, contains('fibra_g, sodio_mg, azucar_g'));
      expect(promptWithScale, contains('ORDEN CAUSAL OBLIGATORIO'));

      final promptWithoutScale = GeminiResilienceHelper.buildUserPrompt(
        dishwareDiameterCm: null,
      );
      expect(promptWithoutScale.contains('Escala métrica de referencia'), isFalse);
    });

    test('mealAnalysisSchema and baseSystemInstruction enforce decoupled objective reasoning', () {
      final schema = GeminiResilienceHelper.mealAnalysisSchema;
      expect(schema, isNotNull);

      final itemProps = ((schema.properties?['items'] as MealVisionSchema).items?.properties)!;
      expect(itemProps.containsKey('justificacion_visual'), isFalse);
      expect(itemProps.containsKey('alimento'), isTrue);
      expect(itemProps.containsKey('fibra_g'), isTrue);
      expect(schema.properties?.containsKey('porcentaje_certeza'), isTrue);
      expect(schema.properties?.containsKey('margen_error_kcal'), isTrue);

      final instruction = GeminiResilienceHelper.baseSystemInstruction;
      expect(instruction, contains('PIPELINE DE RAZONAMIENTO DESACOPLADO'));
      expect(instruction, isNot(contains('PIPELINE CAUSAL ESTRICTO')));
      expect(instruction, contains('razonamiento_volumetrico'));
      expect(instruction, contains('plato'));
      expect(instruction, contains('items'));
      expect(instruction, contains('totales'));
      expect(instruction, contains('PROHIBIDO emitir consejos dietéticos'));
      expect(instruction, isNot(contains('justificacion_visual')));
      expect(instruction, isNot(contains('5g y 10g adicionales')));

      final instructionEn = GeminiResilienceHelper.baseSystemInstructionEn;
      expect(instructionEn, contains('DECOUPLED REASONING PIPELINE'));
      expect(instructionEn, isNot(contains('STRICT CAUSAL PIPELINE')));
      expect(instructionEn, contains('razonamiento_volumetrico'));
      expect(instructionEn, contains('items'));
      expect(instructionEn, contains('FORBIDDEN to give dietary advice'));
      expect(instructionEn, isNot(contains('justificacion_visual')));
      expect(instructionEn, isNot(contains('+5g to 10g extra fat')));

      // masterPrompt is intentionally excluded from meal vision system prompts
      final systemEn = GeminiResilienceHelper.buildSystemPrompt(
        language: 'en',
        masterPrompt: 'Deficit 1573 kcal/day',
        pantryContext: 'Pantry: Oats',
      );
      expect(systemEn, isNot(contains('DINER BIOLOGICAL CONTEXT')));
      expect(systemEn, isNot(contains('1573 kcal')));
      expect(systemEn, contains('DINER PANTRY & PERSONAL BRANDS'));

      final userPromptEn = GeminiResilienceHelper.buildUserPrompt(language: 'en', userContext: 'Dinner');
      expect(userPromptEn, contains('Thoroughly analyze'));
      expect(userPromptEn, isNot(contains('justificacion_visual')));
      expect(userPromptEn, contains('Dinner'));
    });

    test('baseSystemInstruction and baseSystemInstructionEn achieve full conditional fat parity', () {
      const es = GeminiResilienceHelper.baseSystemInstruction;
      const en = GeminiResilienceHelper.baseSystemInstructionEn;

      expect(es, contains('Grasa oculta condicional'));
      expect(es, contains('barnizado de huevo/mantequilla'));
      expect(es, contains('hoja de plátano'));
      expect(es, contains('Prohibición por utensilios manchados'));
      expect(es, contains('sin aceite'));
      expect(es, contains('Sin doble conteo de salsas'));
      expect(es, contains('Oclusión o desenfoque'));
      expect(es, contains('porcentaje_certeza'));
      expect(es, contains('margen_error_kcal'));
      expect(es, isNot(contains('justificacion_visual')));

      expect(en, contains('Closed fist'));
      expect(en, contains('Palm of the hand'));
      expect(en, contains('Thumb / distal phalanx'));
      expect(en, contains('Two cupped hands'));
      expect(en, contains('Cooked vs raw conversion'));
      expect(en, contains('Conditional Hidden Fat Rule'));
      expect(en, contains('egg wash or butter glaze'));
      expect(en, contains('banana-leaf-wrapped'));
      expect(en, contains('Cutlery smear ban'));
      expect(en, contains('Honor diner notes'));
      expect(en, contains('No double-counting sauces'));
      expect(en, contains('Shared portions'));
      expect(en, contains('generic 200g'));
      expect(en, contains('High occlusion or blur'));
      expect(en, contains('porcentaje_certeza'));
      expect(en, contains('margen_error_kcal'));
      expect(en, isNot(contains('justificacion_visual')));
      expect(en, contains('fibra_g, sodio_mg, azucar_g'));
    });

    test('buildVideoFramesUserPrompt cross-references angles without double-counting in ES and EN', () {
      final esPrompt = GeminiResilienceHelper.buildVideoFramesUserPrompt(
        framesCount: 3,
        dishwareDiameterCm: 24,
        language: 'es',
      );
      expect(esPrompt, contains('3 fotogramas'));
      expect(esPrompt, contains('área cenital'));
      expect(esPrompt, contains('altura y profundidad'));
      expect(esPrompt, contains('NO dupliques'));
      expect(esPrompt, contains('24.0 cm'));

      final enPrompt = GeminiResilienceHelper.buildVideoFramesUserPrompt(
        framesCount: 2,
        userNotes: 'Shared bowl',
        language: 'en',
      );
      expect(enPrompt, contains('2 multi-angle'));
      expect(enPrompt, contains('top-down area'));
      expect(enPrompt, contains('side-view height/depth'));
      expect(enPrompt, contains('Do NOT double-count'));
      expect(enPrompt, contains('Shared bowl'));
    });

    test('MealAnalysisResult deserializes JSON generated with causal 3D properties', () {
      const causalJson = '''
      {
        "plato": "Pechuga de Pollo con Arroz y Aguacate",
        "items": [
          {
            "alimento": "Pechuga de pollo a la plancha",
            "referencia_metrica": "Plato de 26 cm",
            "forma_geometrica_3d": "Prisma irregular elíptico",
            "dimensiones_estimadas_cm": "12 x 7 x 1.8 cm",
            "volumen_cm3": 115.0,
            "densidad_g_cm3": 1.25,
            "factor_coccion": 0.82,
            "grasa_visible_o_oculta": "Brillo ligero en superficie, ~3g aceite",
            "gramos_estimados": 120.0,
            "calorias": 195.0,
            "proteinas_g": 37.0,
            "carbohidratos_g": 0.0,
            "grasas_g": 4.5,
            "fibra_g": 0.0,
            "sodio_mg": 75.0,
            "azucar_g": 0.0,
            "justificacion_visual": "Masa de 120g calculada a partir de 115cm³ x 1.25g/cm³ x 0.82 cocción"
          },
          {
            "alimento": "Arroz blanco cocido",
            "referencia_metrica": "Plato de 26 cm",
            "forma_geometrica_3d": "Semiesfera / cúpula",
            "dimensiones_estimadas_cm": "9 x 9 x 3.5 cm",
            "volumen_cm3": 140.0,
            "densidad_g_cm3": 1.25,
            "factor_coccion": 1.0,
            "grasa_visible_o_oculta": "Sin aceite visible extra",
            "gramos_estimados": 175.0,
            "calorias": 228.0,
            "proteinas_g": 4.4,
            "carbohidratos_g": 49.0,
            "grasas_g": 0.5,
            "fibra_g": 1.2,
            "sodio_mg": 5.0,
            "azucar_g": 0.1,
            "justificacion_visual": "Masa de 175g derivada de volumen semiesférico de 140cm³"
          }
        ],
        "totales": {
          "calorias": 423.0,
          "proteina_g": 41.4,
          "carbohidratos_g": 49.0,
          "grasas_g": 5.0,
          "fibra_g": 1.2,
          "sodio_mg": 80.0,
          "azucar_g": 0.1
        }
      }
      ''';

      final result = MealAnalysisResult.fromJsonString(causalJson);
      expect(result.dishName, equals('Pechuga de Pollo con Arroz y Aguacate'));
      expect(result.items.length, equals(2));
      expect(result.items[0].name, equals('Pechuga de pollo a la plancha'));
      expect(result.items[0].estimatedGrams, equals(120.0));
      expect(result.items[0].visualJustification, contains('115cm³'));
      expect(result.items[1].name, equals('Arroz blanco cocido'));
      expect(result.items[1].estimatedGrams, equals(175.0));
      expect(result.totalCalories, equals(423.0));
    });

    test('isRetriableError blocks quota exhaustion, MAX_TOKENS, SAFETY, and 4xx without false substring matches', () {
      for (final err in [
        '402 Payment Required',
        'insufficient_quota',
        'insufficient credits',
        '429 quota exceeded for metric requests per day',
        '429 limit: 0',
        'billing disabled',
        'context_length_exceeded',
        'MAX_TOKENS: output exhausted',
        'SAFETY: blocked',
        'RECITATION',
        '404 Not Found',
      ]) {
        expect(GeminiResilienceHelper.isRetriableError(err), isFalse, reason: '$err must not retry');
      }
      expect(GeminiResilienceHelper.isRetriableError('TimeoutException after 90400ms'), isTrue);
    });

    test('executeWithRetry with maxAttempts 2 switches to secondary model and invokes onFallback', () async {
      final seen = <String>[];
      String? capturedFrom;
      String? capturedTo;
      Object? capturedErr;

      final result = await GeminiResilienceHelper.executeWithRetry<String>(
        primaryModel: 'gemini-3.8-flash',
        maxAttempts: 2,
        customDelays: [Duration.zero],
        addJitter: false,
        onFallback: (error, fromModel, toModel) {
          capturedErr = error;
          capturedFrom = fromModel;
          capturedTo = toModel;
        },
        action: (attempt, currentModel) async {
          seen.add(currentModel);
          if (attempt == 0) throw Exception('503 Service Unavailable');
          return 'ok:$currentModel';
        },
      );

      expect(result, equals('ok:gemini-3.6-flash'));
      expect(seen, equals(['gemini-3.8-flash', 'gemini-3.6-flash']));
      expect(capturedFrom, equals('gemini-3.8-flash'));
      expect(capturedTo, equals('gemini-3.6-flash'));
      expect(capturedErr.toString(), contains('503'));
    });

    test('executeWithRetry applies Timer-based backoff durations without Future.delayed', () async {
      final recordedDelays = <Duration>[];
      var attempts = 0;
      final sw = Stopwatch()..start();

      final result = await GeminiResilienceHelper.executeWithRetry<String>(
        primaryModel: 'gemini-3.8-flash',
        maxAttempts: 3,
        customDelays: const [Duration(milliseconds: 12), Duration(milliseconds: 24)],
        addJitter: false,
        delayFn: (d) async => recordedDelays.add(d),
        action: (attempt, _) async {
          attempts++;
          if (attempt < 2) throw Exception('503 Service Unavailable');
          return 'done';
        },
      );

      expect(result, equals('done'));
      expect(attempts, equals(3));
      expect(recordedDelays, equals(const [Duration(milliseconds: 12), Duration(milliseconds: 24)]));

      // Also verify default Timer + Completer delay path waits real elapsed time.
      sw.reset();
      var timerAttempts = 0;
      await GeminiResilienceHelper.executeWithRetry<String>(
        primaryModel: 'gemini-3.8-flash',
        maxAttempts: 2,
        customDelays: const [Duration(milliseconds: 25)],
        addJitter: false,
        action: (attempt, _) async {
          timerAttempts++;
          if (attempt == 0) throw Exception('429 Rate Limit');
          return 'ok';
        },
      );
      sw.stop();
      expect(timerAttempts, equals(2));
      expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(15));
    });
  });
}
