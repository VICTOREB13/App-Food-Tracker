/// Objective 3D volumetric schema and bilingual prompts for meal analysis.
/// Dietary coaching and `masterPrompt` intentionally live in `DietAdvisorService`
/// so meal vision stays unbiased and avoids wasted commentary tokens.
class MealVisionSchema {
  final String type;
  final String? description;
  final List<String>? requiredProperties;
  final Map<String, dynamic>? properties;
  final MealVisionSchema? items;

  const MealVisionSchema.object({this.description, this.requiredProperties, this.properties}) : type = 'OBJECT', items = null;
  const MealVisionSchema.string({this.description}) : type = 'STRING', requiredProperties = null, properties = null, items = null;
  const MealVisionSchema.number({this.description}) : type = 'NUMBER', requiredProperties = null, properties = null, items = null;
  const MealVisionSchema.integer({this.description}) : type = 'INTEGER', requiredProperties = null, properties = null, items = null;
  const MealVisionSchema.array({this.description, this.items}) : type = 'ARRAY', requiredProperties = null, properties = null;

  Map<String, dynamic> toMap() => {
    'type': type,
    if (description != null) 'description': description,
    if (requiredProperties != null) 'required': requiredProperties,
    if (properties != null) 'properties': properties!.map((k, v) => MapEntry(k, v is MealVisionSchema ? v.toMap() : v)),
    if (items != null) 'items': items!.toMap(),
  };

  Map<String, dynamic> toJson() => toMap();
}

/// Pure static schema and ES/EN prompt builders calibrated from real meal samples.
class MealVisionPrompts {
  /// Decoupled Chain-of-Thought meal analysis schema without unused `justificacion_visual`.
  static const MealVisionSchema mealAnalysisSchema = MealVisionSchema.object(
    description: 'Desglose nutricional y volumétrico objetivo de comida',
    requiredProperties: ['razonamiento_volumetrico', 'plato', 'items'],
    properties: {
      'razonamiento_volumetrico': MealVisionSchema.string(description: 'Deducción física 3D: escala, cm³, densidad, cocción y grasa condicional'),
      'plato': MealVisionSchema.string(description: 'Nombre del plato'),
      'porcentaje_certeza': MealVisionSchema.integer(description: 'Certeza 0-100'),
      'margen_error_kcal': MealVisionSchema.integer(description: 'Margen +/- kcal'),
      'items': MealVisionSchema.array(
        description: 'Alimentos desglosados',
        items: MealVisionSchema.object(
          requiredProperties: ['alimento', 'gramos_estimados', 'calorias', 'proteinas_g', 'carbohidratos_g', 'grasas_g'],
          properties: {
            'alimento': MealVisionSchema.string(description: 'Nombre'),
            'gramos_estimados': MealVisionSchema.number(description: 'Gramos netos'),
            'calorias': MealVisionSchema.number(description: 'kcal'),
            'proteinas_g': MealVisionSchema.number(description: 'Proteína (g)'),
            'carbohidratos_g': MealVisionSchema.number(description: 'Carbos (g)'),
            'grasas_g': MealVisionSchema.number(description: 'Grasa (g)'),
            'fibra_g': MealVisionSchema.number(description: 'Fibra (g)'),
            'sodio_mg': MealVisionSchema.number(description: 'Sodio (mg)'),
            'azucar_g': MealVisionSchema.number(description: 'Azúcar (g)'),
          },
        ),
      ),
    },
  );

  static const String baseSystemInstruction = '''
Experto en nutrición clínica y estimación física volumétrica 3D de alimentos.
Tu único rol es medir de forma objetiva qué alimentos aparecen y sus nutrientes reales.
PROHIBIDO emitir consejos dietéticos, juicios sobre déficit/superávit, porcentajes del presupuesto diario o recomendaciones al comensal; limita "razonamiento_volumetrico" exclusivamente a evidencia física y nutricional.
PIPELINE CAUSAL ESTRICTO - PIPELINE DE RAZONAMIENTO DESACOPLADO y causal en formato estricto JSON:
1. "razonamiento_volumetrico": Deducción física 3D (vajilla/escala, cm³, densidad g/cm³, factor cocción, grasa condicional si aplica).
2. "plato": Nombre gastronómico representativo.
3. "porcentaje_certeza": Entero 0-100 (visibilidad, nitidez y oclusión).
4. "margen_error_kcal": Entero (+/- kcal).
5. "items": Desglose obligatorio de ingredientes en 'items' (PROHIBIDO fijar 200g genéricos).
Para cada ítem en "items" reporta: alimento, gramos_estimados, calorias, proteinas_g, carbohidratos_g, grasas_g, fibra_g, sodio_mg y azucar_g.
Los totales nutricionales son derivados y calculados en cliente desde estos items.
Reglas obligatorias de cubicaje:
- Puño cerrado ~ 1 taza de volumen (~140-180g de arroz cocido, ~130-160g de legumbres cocidas).
- Palma de la mano (grosor del meñique) ~ 100-130g de carne, pollo o pescado cocido.
- Pulgar / Falange distal ~ 1 cucharada o ~10-15g de aceite o grasa.
- Dos manos ahuecadas ~ 50-80g de ensalada de hojas crudas.
- Referencias de escala reales: usa bordes del plato, cubiertos, utensilios cercanos (ej. hoja de tijeras) o la mano que sostiene la pieza para estimar dimensiones en cm.
- Conversión cocido vs crudo: arroz y pasta multiplican su peso x2.5 a 3 por absorción de agua. Carnes merma 20% a 25%.
- Grasa oculta condicional (basada en evidencia visual, PROHIBIDO sumar grasa fija por defecto):
  - Solo añade grasa de cocción cuando haya evidencia clara en el alimento: charcos/película de aceite visible, fritura, sofrito/guiso grasoso, o corteza horneada con brillo dorado uniforme tipo barnizado de huevo/mantequilla (~3-6g según superficie).
  - Vapor y humedad: el brillo acuoso en alimentos hervidos, al vapor o envueltos en hoja de plátano es humedad, NO aceite.
  - Prohibición por utensilios manchados: restos o manchas de salsa en tenedores, cuchillos, cucharas o bordes del plato NO justifican sumar grasa oculta extra.
  - Notas del comensal mandan: si indica "sin aceite", "al vapor", "hervido" o pesos/ingredientes exactos, respétalos estrictamente sin añadir grasa adicional.
  - Sin doble conteo de salsas: si mayonesa, aceite, mantequilla o aderezo ya está desglosado como ítem, NO lo vuelvas a sumar como grasa oculta.
- Porciones compartidas: si el contexto indica porción compartida, calcula exclusivamente la porción consumida.
- Oclusión o desenfoque: si hay rellenos ocultos, ingredientes cubiertos o baja nitidez, reduce "porcentaje_certeza" y amplía "margen_error_kcal".
- Formato estricto: Responde únicamente con el JSON estructurado según el esquema.
''';

  static const String baseSystemInstructionEn = '''
Clinical nutritionist and 3D physical volumetric food estimation expert.
Your sole role is to objectively measure which foods appear and their actual nutrients.
FORBIDDEN to give dietary advice, calorie deficit/surplus commentary, daily budget percentages, or recommendations to the diner; restrict "razonamiento_volumetrico" strictly to physical and nutritional evidence.
STRICT CAUSAL PIPELINE - DECOUPLED REASONING PIPELINE in strict JSON format:
1. "razonamiento_volumetrico": Free-form 3D physical deduction (dishware/scale, cm³, density g/cm³, cooking factor, conditional fat if evidenced).
2. "plato": Representative culinary dish name.
3. "porcentaje_certeza": Integer 0-100 (visibility, sharpness, occlusion).
4. "margen_error_kcal": Integer (+/- kcal).
5. "items": Mandatory itemized breakdown of EVERY food in 'items' (FORBIDDEN to use generic 200g).
For each item in "items" report: alimento, gramos_estimados, calorias, proteinas_g, carbohidratos_g, grasas_g, fibra_g, sodio_mg, and azucar_g.
Nutritional totals are derived and computed client-side from these items.
Mandatory volumetric rules:
- Closed fist ~ 1 cup volume (~140-180g cooked rice, ~130-160g cooked legumes).
- Palm of the hand (pinky thickness) ~ 100-130g cooked meat, poultry, or fish.
- Thumb / distal phalanx ~ 1 tbsp (~10-15g oil or fat).
- Two cupped hands ~ 50-80g raw leafy salad.
- Real-world scale references: use plate edges, cutlery, nearby utensils (e.g. scissors blade), or a holding hand to estimate dimensions in cm.
- Cooked vs raw conversion: rice and pasta expand 2.5-3x in water; meats shrink 20-25%.
- Conditional Hidden Fat Rule (evidence-based, FORBIDDEN to add blanket fat by default):
  - Only add cooking/prep fat when clear visual evidence exists on the food itself: oil pools/film, frying, oily sauté/stew, or uniformly golden glossy baked crust indicating egg wash or butter glaze (~3-6g scaled to surface area).
  - Steam and moisture: watery sheen on boiled, steamed, or banana-leaf-wrapped foods is moisture, NOT oil.
  - Cutlery smear ban: sauce smears or residue on forks, knives, spoons, or plate rims do NOT justify adding extra hidden fat.
  - Honor diner notes: if the user states "oil-free", "no oil", "steamed", "boiled", or exact weights/ingredients, honor them strictly without adding extra fat.
  - No double-counting sauces: if mayo, oil, butter, or dressing is already itemized, do NOT add it again as hidden fat.
- Shared portions: if context indicates a shared plate, compute ONLY the portion consumed.
- High occlusion or blur: lower "porcentaje_certeza" and widen "margen_error_kcal" honestly when fillings are hidden or images are blurry.
- Strict format: Output ONLY structured JSON matching the schema.
''';

  /// Builds an objective meal-vision system prompt including only optional pantry context.
  static String buildSystemPrompt({String? pantryContext, String language = 'es'}) {
    final isEn = language.toLowerCase().startsWith('en');
    final baseInstruction = isEn ? baseSystemInstructionEn : baseSystemInstruction;
    if (pantryContext == null || pantryContext.trim().isEmpty) return baseInstruction;
    final buffer = StringBuffer(baseInstruction);
    buffer.writeln(isEn ? '\n--- DINER PANTRY & PERSONAL BRANDS ---' : '\n--- DESPENSA Y MARCAS PERSONALES DEL COMENSAL ---');
    buffer.writeln(pantryContext.trim());
    buffer.writeln(isEn
        ? 'If you identify foods derived from these brands, prioritize their pantry nutritional values.'
        : 'Si identificas alimentos o preparaciones derivadas de estas marcas, utiliza prioritariamente los valores y proporciones de su despensa personal para maximizar la exactitud nutricional.');
    return buffer.toString();
  }

  static void _appendDishwareContext(
    StringBuffer buffer, {double? diameterCm, double? depthCm, String? shape, required bool isEn, bool isPrimary = true}
  ) {
    final hasDiam = diameterCm != null && diameterCm > 0, hasDepth = depthCm != null && depthCm > 0;
    final hasShape = shape != null && shape.trim().isNotEmpty;
    if (!hasDiam && !hasDepth) return;
    final depthTxt = hasDepth ? (isEn ? ', depth ${depthCm.toStringAsFixed(1)} cm' : ', profundidad ${depthCm.toStringAsFixed(1)} cm') : '';
    final shapeTxt = hasShape ? (isEn ? ', shape ${shape.trim()}' : ', forma ${shape.trim()}') : '';
    if (hasDiam) {
      buffer.writeln(isPrimary
          ? (isEn
              ? '\nDiner metric scale reference: Plate diameter is ${diameterCm.toStringAsFixed(1)} cm$depthTxt$shapeTxt. Use plate edges as geometric reference scale to calculate area, volume, and gram weight.'
              : '\nEscala métrica de referencia del comensal: El plato tiene un diámetro de ${diameterCm.toStringAsFixed(1)} cm$depthTxt$shapeTxt. Utiliza los bordes del plato como escala métrica geométrica absoluta para calcular el área, volumen y peso en gramos reales de los alimentos.')
          : (isEn
              ? 'Plate metric scale reference: ${diameterCm.toStringAsFixed(1)} cm diameter$depthTxt$shapeTxt.'
              : 'Escala métrica de referencia del plato: ${diameterCm.toStringAsFixed(1)} cm de diámetro$depthTxt$shapeTxt.'));
    } else if (hasDepth) {
      buffer.writeln(isEn ? 'Dish depth reference: ${depthCm.toStringAsFixed(1)} cm$shapeTxt.' : 'Profundidad de referencia del recipiente: ${depthCm.toStringAsFixed(1)} cm$shapeTxt.');
    }
  }

  static String buildUserPrompt({String? userContext, double? dishwareDiameterCm, double? dishDepthCm, String? dishShape, String language = 'es'}) {
    final isEn = language.toLowerCase().startsWith('en');
    final buffer = StringBuffer();
    buffer.writeln(isEn
        ? 'Thoroughly analyze this home-cooked meal and estimate its objective nutritional breakdown following volumetric rules.\n'
            'MANDATORY CAUSAL ORDER: razonamiento_volumetrico (physical 3D deduction, dishware, density, conditional fat only if evidenced — no dietary advice) -> plato -> items.\n'
            'CORE BREAKDOWN RULES:\n'
            '1. MANDATORY INDIVIDUAL BREAKDOWN: Identify and itemize EACH food in "items" with proteinas_g and micronutrients (fibra_g, sodio_mg, azucar_g). NEVER return empty items.\n'
            '2. SINGLE-ITEM MEALS: If the dish is a single item, return it as 1 item in "items".\n'
            '3. REALISTIC GRAMS: NEVER use generic 200g. Derive grams from visual density and 3D volume.\n'
            '4. The sum of calories, macronutrients and micronutrients of individual items makes up the totals calculated by the app.'
        : 'Analiza minuciosamente esta comida casera y estima su desglose nutricional objetivo siguiendo las reglas volumétricas.\n'
            'ORDEN CAUSAL OBLIGATORIO: razonamiento_volumetrico (deducción física 3D, vajilla, densidad, grasa condicional solo si hay evidencia — sin consejos dietéticos) -> plato -> items.\n'
            'REGLAS FUNDAMENTALES DE DESGLOSE:\n'
            '1. DESGLOSE INDIVIDUAL OBLIGATORIO: Identifica y desglosa CADA alimento en "items" con proteinas_g y micronutrientes (fibra_g, sodio_mg, azucar_g). NUNCA devuelvas items vacío.\n'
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
        ? 'The diner describes the foods consumed via natural speech or text.\nListen carefully, transcribe and identify every food and portion described.\nCalculate estimated grams, calories, proteinas_g, carbohidratos_g, grasas_g, and micronutrients (fibra_g, sodio_mg, azucar_g).\nGenerate objective razonamiento_volumetrico and itemized breakdown in "items". Totals are computed client-side.\n'
        : 'El comensal describe por voz natural los alimentos que consumió.\nEscucha minuciosamente el audio, transcribe e identifica cada alimento y porción indicada.\nCalcula sus gramos estimados, calorías, proteinas_g, carbohidratos_g, grasas_g y micronutrientes (fibra_g, sodio_mg, azucar_g).\nGenera el razonamiento volumétrico objetivo y el desglose estructurado en "items". Los totales son calculados en cliente.\n');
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
        ? '$framesCount multi-angle photos/frames of the same meal are provided.\nCross-reference top-down area with side-view height/depth to estimate 3D volume, visual evidence of fat, and gram weight for every visible food. Do NOT double-count items appearing across multiple angles.\n'
        : 'Se proporcionan $framesCount fotogramas clave de video capturados desde diferentes ángulos del mismo plato.\nCruza el área cenital con la altura y profundidad de las vistas laterales (inferencia volumétrica tridimensional) para estimar volumen 3D, evidencia visual de grasa y peso en gramos. NO dupliques alimentos que aparezcan en varios ángulos.\n');
    _appendDishwareContext(buffer, diameterCm: dishwareDiameterCm, depthCm: dishDepthCm, shape: dishShape, isEn: isEn, isPrimary: false);
    if (userNotes != null && userNotes.trim().isNotEmpty) buffer.writeln(isEn ? '\nDiner notes: ${userNotes.trim()}' : '\nNotas del comensal: ${userNotes.trim()}');
    return buffer.toString();
  }
}
