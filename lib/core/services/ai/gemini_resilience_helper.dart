import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';

/// Lightweight schema representation for Gemini REST API avoiding external generative SDK dependencies.
class GeminiSchema {
  final String type;
  final String? description;
  final List<String>? requiredProperties;
  final Map<String, dynamic>? properties;
  final GeminiSchema? items;

  const GeminiSchema.object({this.description, this.requiredProperties, this.properties}) : type = 'OBJECT', items = null;
  const GeminiSchema.string({this.description}) : type = 'STRING', requiredProperties = null, properties = null, items = null;
  const GeminiSchema.number({this.description}) : type = 'NUMBER', requiredProperties = null, properties = null, items = null;
  const GeminiSchema.integer({this.description}) : type = 'INTEGER', requiredProperties = null, properties = null, items = null;
  const GeminiSchema.array({this.description, this.items}) : type = 'ARRAY', requiredProperties = null, properties = null;

  Map<String, dynamic> toMap() => {
    'type': type,
    if (description != null) 'description': description,
    if (requiredProperties != null) 'required': requiredProperties,
    if (properties != null) 'properties': properties!.map((k, v) => MapEntry(k, v is GeminiSchema ? v.toMap() : v)),
    if (items != null) 'items': items!.toMap(),
  };

  Map<String, dynamic> toJson() => toMap();
}

typedef Schema = GeminiSchema;

/// Helper utility managing exponential backoff, jitter, thinkingConfig, and causal schemas for Gemini Vision.
class GeminiResilienceHelper {
  static const String fallbackModel = 'gemini-3.6-flash';
  static const String secondaryFallbackModel = 'gemini-3.5-flash-lite';

  static final RegExp _nonRetriableStatus = RegExp(r'\b(?:400|401|402|403|404)\b');

  static bool isRetriableError(dynamic error) {
    if (error == null) return false;
    final s = error.toString().toLowerCase();
    const nonRetriable = [
      'payment_required', 'insufficient_quota', 'insufficient credits',
      'per day', 'per_day', 'limit: 0', 'billing', 'daily quota',
      'quota exceeded for metric', 'context_length_exceeded', 'max_tokens',
      'safety', 'recitation', 'prohibited_content', 'content_filter',
    ];
    if (_nonRetriableStatus.hasMatch(s) || nonRetriable.any(s.contains)) return false;
    if (error is SocketException || error is TimeoutException ||
        error is HttpException || error is HandshakeException || error is FormatException) {
      return true;
    }
    const patterns = ['429', 'resource_exhausted', 'quota', 'rate limit', '500', '502', '503', '504',
      'bad gateway', 'gateway timeout', 'unavailable', 'overloaded', 'socketexception', 'timeoutexception',
      'clientexception', 'handshakeexception', 'httpexception', 'formatexception', 'unexpected character',
      'syntaxerror', 'network', 'timed out', 'respuesta vacía', 'empty response',
      'connection closed', 'connection reset', 'broken pipe', 'os error: 104', 'os error: 10054',
      'software caused connection abort', 'connection aborted', 'stream was reset', 'stream closed',
      'remotely closed', 'transport is closing', 'socket cut'];
    return patterns.any(s.contains);
  }

  static Future<T> executeWithRetry<T>({
    required Future<T> Function(int attempt, String currentModel) action,
    required String primaryModel,
    String secondaryModel = fallbackModel,
    int maxAttempts = 3,
    List<Duration>? customDelays,
    void Function(Object error, String fromModel, String toModel)? onFallback,
    @visibleForTesting bool addJitter = true,
  }) async {
    final delays = customDelays ?? const [Duration(seconds: 2), Duration(seconds: 5), Duration(seconds: 10)];
    dynamic lastError;
    String currentModel = primaryModel;
    final random = Random();

    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        return await action(attempt, currentModel);
      } catch (e) {
        lastError = e;
        if (!isRetriableError(e) || attempt == maxAttempts - 1) rethrow;

        if ((attempt >= 1 || attempt + 1 >= maxAttempts - 1) && currentModel != secondaryModel) {
          final fromModel = currentModel;
          currentModel = secondaryModel;
          onFallback?.call(e, fromModel, currentModel);
          debugPrint('GeminiResilienceHelper: Falling back from $fromModel to $currentModel');
        }

        final baseDelay = attempt < delays.length ? delays[attempt] : delays.last;
        final jitterMs = addJitter ? random.nextInt(500) : 0;
        final waitDuration = baseDelay + Duration(milliseconds: jitterMs);

        debugPrint('GeminiResilienceHelper: Retrying in ${waitDuration.inMilliseconds}ms (Attempt ${attempt + 1}/$maxAttempts) due to: $e');
        await Future.delayed(waitDuration);
      }
    }
    throw lastError ?? Exception('Operación fallida tras $maxAttempts reintentos');
  }

  /// Resolves thinking config for Gemini 3.x/4.x models using thinkingLevel (never thinkingBudget)
  static Map<String, dynamic>? resolveThinkingConfig(String model, {String? customThinkingLevel}) {
    final clean = model.replaceFirst(RegExp(r'^models/'), '').trim().toLowerCase();
    final isReasoning = !clean.contains('lite') &&
        (clean.startsWith('gemini-3') || clean.startsWith('gemini-4') || clean.contains('pro') || clean.contains('thinking'));
    if (!isReasoning) return null;
    final normalized = customThinkingLevel?.toUpperCase().trim();
    if (normalized == 'OFF') return null;
    return {'thinkingLevel': (normalized == 'AUTO' || normalized == null) ? 'MEDIUM' : normalized};
  }

  /// Decoupled Chain-of-Thought meal analysis schema with free-form volumetric reasoning,
  /// dish name, and food items (totals are calculated deterministically on client).
  static const Schema mealAnalysisSchema = Schema.object(
    description: 'Desglose nutricional y volumétrico de comida',
    requiredProperties: ['razonamiento_volumetrico', 'plato', 'items'],
    properties: {
      'razonamiento_volumetrico': Schema.string(description: 'Deducción 3D: vajilla, cm³, densidad, cocción, grasa'),
      'plato': Schema.string(description: 'Nombre del plato'),
      'porcentaje_certeza': Schema.integer(description: 'Certeza 0-100'),
      'margen_error_kcal': Schema.integer(description: 'Margen +/- kcal'),
      'items': Schema.array(
        description: 'Alimentos desglosados',
        items: Schema.object(
          requiredProperties: ['alimento', 'gramos_estimados', 'calorias', 'proteinas_g', 'carbohidratos_g', 'grasas_g'],
          properties: {
            'alimento': Schema.string(description: 'Nombre'),
            'gramos_estimados': Schema.number(description: 'Gramos netos'),
            'calorias': Schema.number(description: 'kcal'),
            'proteinas_g': Schema.number(description: 'Proteína (g)'),
            'carbohidratos_g': Schema.number(description: 'Carbos (g)'),
            'grasas_g': Schema.number(description: 'Grasa (g)'),
            'fibra_g': Schema.number(description: 'Fibra (g)'),
            'sodio_mg': Schema.number(description: 'Sodio (mg)'),
            'azucar_g': Schema.number(description: 'Azúcar (g)'),
            'justificacion_visual': Schema.string(description: 'Nota visual 3D'),
          },
        ),
      ),
    },
  );

  static const String baseSystemInstruction = '''
Experto en nutrición clínica y estimación física volumétrica 3D de alimentos.
PIPELINE CAUSAL ESTRICTO - PIPELINE DE RAZONAMIENTO DESACOPLADO y causal en formato estricto JSON:
1. "razonamiento_volumetrico": Deducción 3D (vajilla, volumen cm³, densidad g/cm³, factor cocción, grasa oculta +5-10g).
2. "plato": Nombre gastronómico representativo.
3. "porcentaje_certeza": Entero 0-100 (visibilidad, nitidez y oclusión).
4. "margen_error_kcal": Entero (+/- kcal).
5. "items": Desglose obligatorio de ingredientes en 'items' (PROHIBIDO fijar 200g genéricos).
Para cada ítem en "items" reporta: alimento, gramos_estimados, calorias, proteinas_g, carbohidratos_g, grasas_g, fibra_g, sodio_mg, azucar_g y justificacion_visual.
Los totales nutricionales son derivados y calculados en cliente desde estos items.
Reglas obligatorias de cubicaje:
- Puño cerrado ~ 1 taza de volumen (~140-180g de arroz cocido, ~130-160g de legumbres cocidas).
- Palma de la mano (grosor del meñique) ~ 100-130g de carne, pollo o pescado cocido.
- Pulgar / Falange distal ~ 1 cucharada o ~10-15g de aceite o grasa.
- Dos manos ahuecadas ~ 50-80g de ensalada de hojas crudas.
- Conversión cocido vs crudo: arroz y pasta multiplican su peso x2.5 a 3 por absorción de agua. Carnes merma 20% a 25%.
- Regla de Grasa Oculta en Comida Casera: detección visual de aceites, brillo superficial y grasa oculta en sofritos/guisos (5g y 10g adicionales de grasa).
- Porciones compartidas: si el contexto indica porción compartida, calcula exclusivamente la porción consumida.
- Oclusión o desenfoque: si hay ingredientes ocultos o baja nitidez, reduce "porcentaje_certeza" y amplía "margen_error_kcal".
- Formato estricto: Responde únicamente con el JSON estructurado según el esquema.
''';

  static const String baseSystemInstructionEn = '''
Clinical nutritionist and 3D physical volumetric food estimation expert.
STRICT CAUSAL PIPELINE - DECOUPLED REASONING PIPELINE in strict JSON format:
1. "razonamiento_volumetrico": Free-form 3D deduction (dishware scale, volume cm³, density g/cm³, cooking factor, hidden fat/oil +5-10g).
2. "plato": Representative culinary dish name.
3. "porcentaje_certeza": Integer 0-100 (visibility, sharpness, occlusion).
4. "margen_error_kcal": Integer (+/- kcal).
5. "items": Mandatory itemized breakdown of EVERY food in 'items' (FORBIDDEN to use generic 200g).
For each item in "items" report: alimento, gramos_estimados, calorias, proteinas_g, carbohidratos_g, grasas_g, fibra_g, sodio_mg, azucar_g, and justificacion_visual.
Nutritional totals are derived and computed client-side from these items.
Mandatory volumetric rules:
- Closed fist ~ 1 cup volume (~140-180g cooked rice, ~130-160g cooked legumes).
- Palm of the hand (pinky thickness) ~ 100-130g cooked meat, poultry, or fish.
- Thumb / distal phalanx ~ 1 tbsp (~10-15g oil or fat).
- Two cupped hands ~ 50-80g raw leafy salad.
- Cooked vs raw conversion: rice and pasta expand 2.5-3x in water; meats shrink 20-25%.
- Hidden Fat Rule in Home-Cooked Food: detect oil, surface sheen, and hidden fat in sautés/stews (+5g to 10g extra fat).
- Shared portions: if context indicates a shared plate, compute ONLY the portion consumed.
- High occlusion or blur: lower "porcentaje_certeza" and widen "margen_error_kcal" honestly when items are obscured or blurry.
- Strict format: Output ONLY structured JSON matching the schema.
''';

  static String buildSystemPrompt({String? masterPrompt, String? pantryContext, String language = 'es'}) {
    final isEn = language.toLowerCase().startsWith('en');
    final baseInstruction = isEn ? baseSystemInstructionEn : baseSystemInstruction;
    if ((masterPrompt == null || masterPrompt.trim().isEmpty) && (pantryContext == null || pantryContext.trim().isEmpty)) {
      return baseInstruction;
    }
    final buffer = StringBuffer(baseInstruction);
    if (masterPrompt != null && masterPrompt.trim().isNotEmpty) {
      buffer.writeln(isEn ? '\n--- DINER BIOLOGICAL CONTEXT & GOALS (MASTER PROMPT) ---' : '\n--- CONTEXTO BIOLÓGICO Y METAS DEL COMENSAL (MASTER PROMPT) ---');
      buffer.writeln(masterPrompt.trim());
      buffer.writeln(isEn
          ? 'Adjust your estimates and observations taking into account the calorie goals and nutritional requirements of the diner.'
          : 'Ajusta tus estimaciones y observaciones considerando las metas calóricas, requerimientos y contexto nutricional del comensal.');
    }
    if (pantryContext != null && pantryContext.trim().isNotEmpty) {
      buffer.writeln(isEn ? '\n--- DINER PANTRY & PERSONAL BRANDS ---' : '\n--- DESPENSA Y MARCAS PERSONALES DEL COMENSAL ---');
      buffer.writeln(pantryContext.trim());
      buffer.writeln(isEn
          ? 'If you identify foods derived from these brands, prioritize their pantry nutritional values.'
          : 'Si identificas alimentos o preparaciones derivadas de estas marcas, utiliza prioritariamente los valores y proporciones de su despensa personal para maximizar la exactitud nutricional.');
    }
    return buffer.toString();
  }

  static void _appendDishwareContext(StringBuffer buffer, {double? diameterCm, double? depthCm, String? shape, required bool isEn, bool isPrimary = true}) {
    final hasDiam = diameterCm != null && diameterCm > 0, hasDepth = depthCm != null && depthCm > 0;
    final hasShape = shape != null && shape.trim().isNotEmpty;
    if (!hasDiam && !hasDepth) return;
    final depthTxt = hasDepth ? (isEn ? ', depth ${depthCm.toStringAsFixed(1)} cm' : ', profundidad ${depthCm.toStringAsFixed(1)} cm') : '';
    final shapeTxt = hasShape ? (isEn ? ', shape ${shape.trim()}' : ', forma ${shape.trim()}') : '';
    if (hasDiam) {
      if (isPrimary) {
        buffer.writeln(isEn
            ? '\nDiner metric scale reference: Plate diameter is ${diameterCm.toStringAsFixed(1)} cm$depthTxt$shapeTxt. Use plate edges as geometric reference scale to calculate area, volume, and gram weight.'
            : '\nEscala métrica de referencia del comensal: El plato tiene un diámetro de ${diameterCm.toStringAsFixed(1)} cm$depthTxt$shapeTxt. Utiliza los bordes del plato como escala métrica geométrica absoluta para calcular el área, volumen y peso en gramos reales de los alimentos.');
      } else {
        buffer.writeln(isEn ? 'Plate metric scale reference: ${diameterCm.toStringAsFixed(1)} cm diameter$depthTxt$shapeTxt.' : 'Escala métrica de referencia del plato: ${diameterCm.toStringAsFixed(1)} cm de diámetro$depthTxt$shapeTxt.');
      }
    } else if (hasDepth) {
      buffer.writeln(isEn ? 'Dish depth reference: ${depthCm.toStringAsFixed(1)} cm$shapeTxt.' : 'Profundidad de referencia del recipiente: ${depthCm.toStringAsFixed(1)} cm$shapeTxt.');
    }
  }

  static String buildUserPrompt({String? userContext, double? dishwareDiameterCm, double? dishDepthCm, String? dishShape, String language = 'es'}) {
    final isEn = language.toLowerCase().startsWith('en');
    final buffer = StringBuffer();
    buffer.writeln(isEn
        ? 'Thoroughly analyze this home-cooked meal and estimate its nutritional breakdown following volumetric rules.\n'
            'MANDATORY CAUSAL ORDER: razonamiento_volumetrico (3D deduction, dishware, density, fat) -> plato -> items.\n'
            'CORE BREAKDOWN RULES:\n'
            '1. MANDATORY INDIVIDUAL BREAKDOWN: Identify and itemize EACH food in "items" with proteinas_g, micronutrients (fibra_g, sodio_mg, azucar_g), and justificacion_visual. NEVER return empty items.\n'
            '2. SINGLE-ITEM MEALS: If the dish is a single item, return it as 1 item in "items".\n'
            '3. REALISTIC GRAMS: NEVER use generic 200g. Derive grams from visual density and 3D volume.\n'
            '4. The sum of calories, macronutrients and micronutrients of individual items makes up the totals calculated by the app.'
        : 'Analiza minuciosamente esta comida casera y estima su desglose nutricional siguiendo las reglas volumétricas.\n'
            'ORDEN CAUSAL OBLIGATORIO: razonamiento_volumetrico (deducción libre 3D, vajilla, densidad, grasa) -> plato -> items.\n'
            'REGLAS FUNDAMENTALES DE DESGLOSE:\n'
            '1. DESGLOSE INDIVIDUAL OBLIGATORIO: Identifica y desglosa CADA alimento en "items" con proteinas_g, micronutrientes (fibra_g, sodio_mg, azucar_g) y justificacion_visual. NUNCA devuelvas items vacío.\n'
            '2. COMIDAS UNITARIAS: Si el plato contiene un solo elemento (ej. manzana, sándwich, café), devuélvelo como 1 ítem en "items".\n'
            '3. GRAMOS REALISTAS: PROHIBIDO fijar 200g genéricos. Deriva gramos por densidad visual y volumen 3D.\n'
            '4. La suma de calorías, macronutrientes y micronutrientes de los items individuales conforma los totales calculados por la app.');
    _appendDishwareContext(buffer, diameterCm: dishwareDiameterCm, depthCm: dishDepthCm, shape: dishShape, isEn: isEn);
    if (userContext != null && userContext.trim().isNotEmpty) {
      buffer.writeln(isEn ? 'Diner context and notes: ${userContext.trim()}' : 'Contexto y notas del comensal: ${userContext.trim()}');
    }
    return buffer.toString();
  }

  static String buildSubstitutionUserPrompt({
    required List<String> currentItemsSummary, required String oldIngredient, required String newIngredient,
    String? userNotes, double? dishwareDiameterCm, double? dishDepthCm, String? dishShape, String language = 'es',
  }) {
    final isEn = language.toLowerCase().startsWith('en');
    final buffer = StringBuffer();
    buffer.writeln(isEn
        ? "The diner substituted ingredient '$oldIngredient' with '$newIngredient'.\nKeep the volume and spatial distribution from the photo, but recalculate the specific macronutrients (with proteinas_g) and micronutrients for '$newIngredient'."
        : "El comensal corrigió el ingrediente '$oldIngredient' por '$newIngredient'.\nConserva el volumen y la distribución espacial de la foto, pero recalcula los macronutrientes (con proteinas_g) y micronutrientes específicos para '$newIngredient'.");
    _appendDishwareContext(buffer, diameterCm: dishwareDiameterCm, depthCm: dishDepthCm, shape: dishShape, isEn: isEn, isPrimary: false);
    buffer.writeln(isEn ? '\nPrevious ingredients identified in photo:' : '\nIngredientes previos identificados en la foto:');
    for (final item in currentItemsSummary) { buffer.writeln('- $item'); }
    if (userNotes != null && userNotes.trim().isNotEmpty) buffer.writeln(isEn ? '\nDiner notes: ${userNotes.trim()}' : '\nNotas del comensal: ${userNotes.trim()}');
    return buffer.toString();
  }

  static String buildSpeechUserPrompt({String? userNotes, String language = 'es'}) {
    final isEn = language.toLowerCase().startsWith('en');
    final buffer = StringBuffer(isEn
        ? 'The diner describes the foods consumed via natural speech or text.\nListen carefully, transcribe and identify every food and portion described.\nCalculate estimated grams, calories, proteinas_g, carbohidratos_g, grasas_g, and micronutrients (fibra_g, sodio_mg, azucar_g).\nGenerate razonamiento_volumetrico and itemized breakdown in "items". Totals are computed client-side.\n'
        : 'El comensal describe por voz natural los alimentos que consumió.\nEscucha minuciosamente el audio, transcribe e identifica cada alimento y porción indicada.\nCalcula sus gramos estimados, calorías, proteinas_g, carbohidratos_g, grasas_g y micronutrientes (fibra_g, sodio_mg, azucar_g).\nGenera el razonamiento volumétrico libre y el desglose estructurado en "items". Los totales son calculados en cliente.\n');
    if (userNotes != null && userNotes.trim().isNotEmpty) buffer.writeln(isEn ? '\nAdditional diner notes: ${userNotes.trim()}' : '\nNotas adicionales del comensal: ${userNotes.trim()}');
    return buffer.toString();
  }

  static String multiAngleFrameLabel(int index, {String language = 'es'}) {
    final isEn = language.toLowerCase().startsWith('en');
    const es = ['[Ángulo 1: vista cenital principal]', '[Ángulo 2: vista lateral / altura]', '[Ángulo 3: detalle cercano]'];
    const en = ['[Angle 1: primary top-down view]', '[Angle 2: side view / height]', '[Angle 3: close-up detail]'];
    final labels = isEn ? en : es;
    return index >= 0 && index < labels.length ? labels[index] : (isEn ? '[Angle ${index + 1}]' : '[Ángulo ${index + 1}]');
  }

  static String buildVideoFramesUserPrompt({required int framesCount, String? userNotes, double? dishwareDiameterCm, double? dishDepthCm, String? dishShape, String language = 'es'}) {
    final isEn = language.toLowerCase().startsWith('en');
    final buffer = StringBuffer(isEn
        ? '$framesCount multi-angle photos/frames of the same meal are provided.\nCross-reference top-down area with side-view height/depth to estimate 3D volume, hidden oils, and gram weight for every visible food. Do NOT double-count items appearing across multiple angles.\n'
        : 'Se proporcionan $framesCount fotogramas clave de video capturados desde diferentes ángulos del mismo plato.\nCruza el área cenital con la altura y profundidad de las vistas laterales (inferencia volumétrica tridimensional) para estimar volumen 3D, grasas ocultas y peso en gramos. NO dupliques alimentos que aparezcan en varios ángulos.\n');
    _appendDishwareContext(buffer, diameterCm: dishwareDiameterCm, depthCm: dishDepthCm, shape: dishShape, isEn: isEn, isPrimary: false);
    if (userNotes != null && userNotes.trim().isNotEmpty) buffer.writeln(isEn ? '\nDiner notes: ${userNotes.trim()}' : '\nNotas del comensal: ${userNotes.trim()}');
    return buffer.toString();
  }
}
