---
title: "Gemini REST API y Decision Gate"
tipo: api_spec
estado: activo
fecha: 2026-12-23
tags: [api_spec, gemini, decision-gate, vision, streaming, cache, prompts]
---

# Gemini REST API y Decision Gate

Contratos de consumo del cliente Gemini REST para análisis multimodal de comidas, Decision Gate, caché de contexto, inferencia resiliente y asesor longitudinal de patrones. La aplicación no expone servidor HTTP/RPC entrante: todos los endpoints de este dominio son APIs externas consumidas bajo demanda.

Documentos relacionados: [Índice de API](../api_spec.md) · [Arquitectura](../architecture.md) · [Persistencia Local SQLite v6 y Puertos](./sqlite_persistence.md).

## Modelos

### Modelos disponibles y normalización

- `normalizeModelId` elimina el prefijo `models/` y mapea `gemini-3.1-pro` a `gemini-3.1-pro-preview`.
- Valores por defecto de visión: `gemini-3.8-flash` para análisis diario, `gemini-3.1-pro-preview` para análisis clínico, respaldo primario `gemini-3.6-flash` y respaldo secundario `gemini-3.5-flash-lite`.
- `GeminiVisionFilter` (`lib/core/services/ai/gemini_vision_filter.dart`) mantiene el catálogo offline de respaldo (`gemini-3.8-flash`, `gemini-3.6-flash`, `gemini-3.1-pro`, `gemini-3.5-flash-lite`) y descarta modelos legados de las familias Gemini 1 y 2.
- `GeminiModelService` (`lib/core/services/ai/gemini_model_service.dart`) lista los modelos disponibles mediante el endpoint de catálogo documentado en la tabla de `## Endpoints`.

### Niveles de pensamiento

`validThinkingLevels = {AUTO, OFF, MINIMAL, LOW, MEDIUM, HIGH, XHIGH}`. `resolveEffectiveThinkingLevel` omite `thinkingConfig` cuando el nivel es `OFF`; en modelos Lite solo admite niveles explícitos distintos de `AUTO` y limita `XHIGH` a `HIGH`; los modelos de razonamiento (`gemini-3`, `gemini-4`, `pro`, `thinking`) usan `MEDIUM` por defecto; `XHIGH` solo se envía en la familia `gemini-4` y en el resto se rebaja a `HIGH`; `MINIMAL` se limita a `LOW` en modelos 3.8 y `pro`. `GeminiPayloadCodec.buildGenerationConfig` (reexpuesto por `GeminiRestClient.buildGenerationConfig`) produce `temperature` (`1.0` por defecto en flujos de visión, asesor y OCR), `maxOutputTokens` (`16384` por defecto en visión), `responseMimeType`, `responseSchema` opcional, `mediaResolution` opcional (emitido únicamente en familias `gemini-3` y `gemini-4`: `MEDIA_RESOLUTION_MEDIUM` para foto/video/sustitución y `MEDIA_RESOLUTION_HIGH` para OCR de etiquetas) y `thinkingConfig: { thinkingLevel }`.

### Preguntas del Decision Gate

`DecisionGateService` (`lib/core/services/ai/decision_gate_service.dart`):

1. `is_food` (tipo `noul`): «Does this image clearly show food, a meal, ingredients, or a beverage intended for human consumption?».
2. `image_quality` (tipo `choice`): `high`, `medium`, `low`.
3. `dish_complexity` (tipo `choice`): `simple`, `medium`, `complex`, `extreme`, `other` (escape-hatch cuando no es comida o no es determinable; mapea a `MEDIUM`).
4. `meal_category` (tipo `choice`): `breakfast`, `lunch`, `dinner`, `snack`, `other` (escape-hatch para bebidas solas, ingredientes crudos o tipo indeterminado).

Las respuestas se leen del mapa `answers` (`DecisionGateResult.fromDecisionsAnswers`), de un mapa plano `is_food`/`isFood` o del JSON embebido en el texto de `candidates`:

- `is_food` (`noul`): prioriza el campo oficial `noul` y luego `probability`, `score` o `value` (`>= 0.5` cuando es numérico; `_parseBool` en otro caso), capturando `confidence` explícito si está presente.
- `image_quality`, `dish_complexity` y `meal_category` (`choice`): prioriza el campo oficial **`choice`** → `selected_option`/`selectedOption` → argmax sobre `probabilities` (iniciando en `-double.infinity`) → `value`.
- `prompt_feedback`: si `answers` llega vacío y `prompt_feedback.block_reason` (o `blockReason`) no está vacío, falla abierto con el código `DecisionGateReason.blocked`.
- `score`: `DecisionGateResult.extractScore` extrae valores numéricos para respuestas `type: 'score'`.

Cualquier fallo (clave ausente, timeout > 6000 ms, bloqueo de seguridad, error HTTP/red o parseo) devuelve `DecisionGateResult.failOpen(reason: DecisionGateReason.<code>)` para no bloquear el registro de comidas ni persistir JSON o excepciones crudas. `DecisionGateReason.formatForDisplay` (`lib/core/services/ai/decision_gate_reason.dart`) traduce códigos canónicos y cadenas legadas ya guardadas en SQLite a una frase breve ES/EN en `MealReasoningCard` y en el tooltip de `MealAiValidationChips`. Cuando el usuario define un nivel de pensamiento manual (distinto de `AUTO`), `GeminiVisionService` omite la llamada redundante al Decision Gate y aplica dicho nivel directamente. En modo `AUTO`, el resultado alimenta `recommendedThinkingLevel` y se reutiliza como `precomputedDecision`.

### Caché de contexto, caché local y telemetría

- **Caché remota consciente de modelo (`GeminiCacheService`, `lib/core/services/ai/gemini_cache_service.dart`):** resuelve el umbral mínimo según el modelo (`4096` tokens en `gemini-3*`/`gemini-4*`, `2048` en `gemini-2.5*`, `32768` como respaldo) con estimación `ceil(longitud / 3.8)`. Preserva `systemInstruction` junto al contexto canónico (`masterPrompt + pantryContext`) al invocar `POST /v1beta/cachedContents`, genera firmas deterministas SHA-256 (`sha256String`) con normalización de saltos de línea y elimina de forma asíncrona (`DELETE /{name}`) cualquier caché previa sustituida. Los 5 flujos de `GeminiVisionService` usan este mecanismo manteniendo las reglas clínicas intactas.
- **Caché local LRU (`AiResponseCache`, `lib/core/services/ai/ai_response_cache.dart`):** `LinkedHashMap` acotada a 32 entradas con TTL (30 min para comidas, 60 min para asesor dietético). Las claves se calculan con SHA-256 puro en Dart (`lib/core/services/ai/sha256_util.dart`) sobre entradas normalizadas y hashes de bytes multimedia, sin almacenar imágenes ni audios en memoria.
- **Telemetría (`AiCacheTelemetry`, `lib/core/services/ai/ai_cache_telemetry.dart`):** ventana acotada (100 muestras) que registra `usageMetadata` de llamadas remotas (`promptTokenCount`, `cachedContentTokenCount`, `candidatesTokenCount`, `thoughtsTokenCount`, `totalTokenCount`), `usage` de `/v1beta/decisions` (`total_input_tokens`, `total_cached_tokens`, `total_output_tokens`, `total_tokens`) y aciertos/fallos de caché local. En streaming SSE solo registra una muestra al finalizar (sin doble conteo en respaldo unario).

### Esquema JSON del análisis de comida

`mealAnalysisSchema` en `GeminiResilienceHelper` (`lib/core/services/ai/gemini_resilience_helper.dart`) define:

- Raíz (objeto): requeridos `razonamiento_volumetrico`, `plato`, `items`; opcionales enteros `porcentaje_certeza` y `margen_error_kcal`.
- Elementos de `items`: requeridos `alimento`, `gramos_estimados`, `calorias`, `proteinas_g`, `carbohidratos_g`, `grasas_g`; opcionales `fibra_g`, `sodio_mg`, `azucar_g` y `justificacion_visual`.

El prompt de sistema base (`baseSystemInstruction`) aplica razonamiento volumétrico causal en ES/EN antes de estimar la masa: referencias de puño, palma, pulgar y dos manos; factores de cocción para arroz/pasta (x2.5–3), merma de carnes (−20 a −25 %) y grasas ocultas (+5 a +10 g). `buildSystemPrompt({masterPrompt, pantryContext, language})` inyecta el prompt maestro y el contexto de despensa; `buildUserPrompt({userContext, dishwareDiameterCm, dishDepthCm, dishShape, language})` añade contexto del usuario, diámetro, profundidad y forma de la vajilla calibrada. `MealAnalysisResult.fromJsonString` tolera claves heredadas en español y JSON truncado.

**Contexto de despensa (`PantryDao.getPantryPromptContext` y `getRelevantPantryPromptContext`):** consulta `pantry_items` con límite 40, ordenada de forma determinista por `is_verified_by_user DESC, is_favorite DESC, name COLLATE NOCASE ASC, id ASC` (preservando estabilidad de prefijo para caché). Cuando `AnalysisQueueService` o `MealDetailActions` pasan `contextHint`, `getRelevantPantryPromptContext` promueve al frente los ítems cuyos tokens normalizados (`TextNormalizer`) coinciden con la nota, nombre o contexto de la comida, construyendo `Despensa del usuario: ...` con formato `Marca Nombre (kcal/porción, P: ..g, C: ..g, F: ..g, Fib: ..g, Na: ..mg, Az: ..g | keywords)` separado por `; `.

**Codec y memoria de porciones (`MealBreakdownCodec` y `CorrectionMemoryService`):** `MealBreakdownCodec` (`lib/features/food_entry/models/meal_breakdown_codec.dart`) centraliza la lectura y escritura de `ai_breakdown_json` (incluyendo `razonamiento_volumetrico`, alias `reasoning`, `rawJson` anidado, `decision_gate_fail_open` y `decision_gate_reason`) con paridad total respecto a `MealTelemetry.parse`. `CorrectionMemoryService` persiste hasta 20 correcciones de porciones en `SharedPreferences` (sanitizando caracteres de control) y se puede limpiar desde `DatabaseMaintenanceCard`.

### Asesor longitudinal de patrones

`DietAdvisorService` (`lib/core/services/ai/diet_advisor_service.dart`) implementa `IDietAdvisorService.getDietPatternInsights({days = 7, forceRefresh = false})`. Usa `AiResponseCache` (TTL de 60 minutos) con huella SHA-256 determinista basada en `days|model|bodyGoal|targetCalories|meals.length|latestMealIso|totalCalRounded`, invalidando automáticamente al agregar o cambiar comidas. Con comidas vacías o sin clave API devuelve `DietPatternInsight.fallback(days: days)`. Envía la persona clínica en `systemInstruction`, usa el modelo seleccionado por el usuario o `gemini-3.8-flash` con `thinkingLevel: 'LOW'`, `temperature: 1.0`, `maxOutputTokens: 4096`, `responseMimeType: 'application/json'`, `responseSchema` y timeout de 40 s. Los bloques de código o JSON truncado se reparan con `JsonRepairHelper` antes de caer al fallback.

## Endpoints

Cliente: `GeminiRestClient` (`lib/core/services/ai/gemini_rest_client.dart`). Base: `https://generativelanguage.googleapis.com/v1beta`. Cabeceras: `Content-Type: application/json` y `x-goog-api-key: <apiKey>` (en el listado de modelos la clave viaja como query `key`).

| Método y ruta | Uso y contrato |
| --- | --- |
| `GET https://generativelanguage.googleapis.com/v1beta/models?key=<apiKey>&pageSize=100` | Listado de modelos disponibles con `GeminiModelService` (`lib/core/services/ai/gemini_model_service.dart`). |
| `POST /models/{model}:generateContent` | Generación unaria. Timeout base 90 s (120 s en modo clínico). Se usa como respaldo de streaming, en el asesor dietético y en el escáner de etiquetas. La respuesta se extrae de `candidates[0].content.parts[].text`. |
| `POST /models/{model}:streamGenerateContent?alt=sse` | Streaming SSE con cabeceras `Accept: text/event-stream` y `Cache-Control: no-cache`. El cliente procesa líneas `data:`; si el flujo se corta tras recibir fragmentos lanza error para reintentar, y si no llega ningún fragmento cae automáticamente a `generateContent` unario. |
| `POST /decisions` | Pre-gate de visión con modelo `gemini-decision-2` y timeout de 6000 ms. Exige esquema **`snake_case`** estricto (`mime_type`, nunca `mimeType`). `GeminiRestClient.postDecision` normaliza siempre `model` (incluyendo si ya viene en `body['model']` con prefijo `models/`). Cuerpo: `{model, input: [{type: "image", mime_type: "image/jpeg", data: "<base64>", resolution: "medium"}, {type: "text", text: "User context: \"<notas>\"."}], questions}`. El MIME se detecta por magic bytes (JPEG/PNG/WebP) y la imagen se compacta a JPEG de hasta 768 px, calidad 85 y 350 KB máximos. |
| `POST /cachedContents` | Crea caché de contexto con timeout de 15 s. Cuerpo: `{model: "models/<model>", ttl: "<segundos>s", systemInstruction: {parts: [{text: "<reglas_base>"}]}, contents: [{role: "user", parts: [{text: "<masterPrompt + pantryContext>"}]}]}`. |
| `GET /{name}` | Consulta una caché existente por su nombre devuelto (`name`), timeout 10 s. |
| `DELETE /{name}` | Elimina una caché remota, timeout 10 s (`purgeActiveCache`). |

### Flujos de inferencia multimodal

Todos los flujos ordenan las partes con prefijo invariante antes del contenido volátil y los bloques `inlineData` (incluyendo el escáner OCR de etiquetas en `NutritionLabelScannerService`, que coloca `text` con `brandNote` al final antes de la imagen y usa `temperature: 1.0`, `thinkingLevel: 'LOW'` y `mediaResolution: 'MEDIA_RESOLUTION_HIGH'`).

- **Foto simple (`analyzeMealPhoto`):** recibe `rawImageBytes`, `userContext`, `overrideModel`, `overrideMasterPrompt`, `dishwareDiameterCm`, `dishDepthCm`, `dishShape`, `pantryContext`, `precomputedDecision`, `thinkingLevel`, `maxOutputTokens`, `language = 'es'` y `highDetail = false`. Aplica orientación EXIF (`bakeOrientation`), omite recompresión en JPEG ya compactos y comprime una sola vez en isolate a `768 px` (estándar) o `1024 px` con `MEDIA_RESOLUTION_HIGH` cuando `highDetail` es verdadero o el Decision Gate detecta complejidad `complex`/`extreme`. Envía las partes de texto antes de `inlineData` JPEG, omite Decision Gate cuando hay nivel de pensamiento manual y consulta `AiResponseCache` + `GeminiCacheService` (omitiendo caché cuando el gate opera en `failOpen`).
- **Sustitución de ingrediente (`reanalyzeWithIngredientSubstitution`):** recibe `rawImageBytes`, `currentItems`, `oldIngredient`, `newIngredient`, `userNotes`, vajilla, despensa, modelo, nivel de pensamiento, tokens y idioma; usa `buildSubstitutionUserPrompt`, `GeminiCacheService` y `mediaResolution: 'MEDIA_RESOLUTION_MEDIUM'`.
- **Voz (`analyzeSpeechMeal`):** recibe `audioBytes`, `mimeType`, `userNotes`, `overrideModel`, `pantryContext`, `thinkingLevel`, `maxOutputTokens` y `language`. El puerto declara `mimeType = 'audio/m4a'` por defecto; `GeminiVisionService` usa `audio/mp3` si no se especifica. Usa `buildSpeechUserPrompt` y `GeminiCacheService`.
- **Texto directo (`analyzeMealText`):** recibe `textPrompt`, `overrideModel`, `pantryContext`, `thinkingLevel`, `maxOutputTokens` y `language`. Usa `buildSpeechUserPrompt`, `GeminiCacheService` y `AiResponseCache`.
- **Multiángulo (`analyzeVideoFramesMeal`):** recibe `frameBytesList`, `userNotes`, vajilla, despensa, modelo, `precomputedDecision`, nivel de pensamiento, tokens, idioma y `highDetail = false`. `GeminiVisionService` procesa como máximo 3 fotogramas (`frameBytesList.take(3)`), intercala etiquetas posicionales bilingües (`GeminiResilienceHelper.multiAngleFrameLabel`) antes de cada ángulo cuando hay ≥ 2 fotogramas, evalúa el Decision Gate sobre el primer fotograma cuando no hay decisión previa ni nivel manual, y usa `buildVideoFramesUserPrompt`, `GeminiCacheService`, `AiResponseCache` y `MEDIA_RESOLUTION_MEDIUM`/`HIGH` según `highDetail`.
- **Reanálisis con prompt libre (`reanalyzeMealWithPrompt`)** y **formateo de errores (`formatUserFriendlyError`)**: expuestos por `IAiVisionPort` y `GeminiAiVisionAdapter`.

**Cola de análisis (`AnalysisQueueService`, `lib/features/food_entry/services/analysis_queue_service.dart`):** encola `AnalysisTask` con estados `queued`, `processing`, `waitingConfirmation`, `completed` y `failed`. El flujo multiángulo se inicia con `pickMultiAngleMealImages` y `enqueueMultiAngleMealAnalysis`; la tarea conserva `extraFrameBytes`, `rawImageBytes` y `decisionResult` durante `waitingConfirmation` (limpiando buffers en `catch` y `dismissTask`), valida estado en `confirmAndAnalyze`, evita doble recompresión `768 <-> 1024 px` delegando `highDetail` al puerto, consulta `DatabaseService.instance.getRelevantPantryPromptContext(contextHint: task.userContext)` e invoca `analyzeVideoFramesMeal` con `frameBytesList: [bytes, ...extraFrameBytes]` y `precomputedDecision: task.decisionResult`. `DashboardFabMenu` expone la acción `Multi-Angle`/`Multi-Angulo`.

**Resiliencia (`GeminiResilienceHelper`):** `executeWithRetry` realiza hasta 3 intentos con esperas de 2 s, 5 s y 10 s más jitter de 0–500 ms, y cambia al modelo secundario de respaldo desde el intento posterior al primero. Se reintentan `SocketException`, `TimeoutException`, `HttpException`, `HandshakeException`, `FormatException`, respuestas HTTP 429/500/502/503/504, cuotas agotadas, límites de tasa, respuestas vacías, reinicios de red y errores de sistema 104/10054. `resolveThinkingConfig` devuelve `{thinkingLevel: custom ?? 'MEDIUM'}` y omite `thinkingConfig` en modelos Lite.

### Proveedores BYOK compatibles con OpenAI

`AiInferenceProvider` (`lib/core/models/ai_inference_provider.dart`) y `AiVisionProviderFactory` (`lib/core/services/ai/ai_vision_provider_factory.dart`) habilitan inferencia multimodal y asesor dietético sobre proveedores alternativos que hablan el protocolo Chat Completions, manteniendo la clave API y el modelo seleccionado de cada proveedor en almacenamiento seguro independiente (`openrouter_api_key`, `opencode_go_api_key`, `opencode_api_key` y sus claves `*_selected_model`). Google Gemini conserva sus claves heredadas (`gemini_api_key`, `gemini_selected_model`).

Cliente: `OpenAiCompatibleRestClient` (`lib/core/services/ai/openai_compatible_rest_client.dart`). Autenticación: `Authorization: Bearer <apiKey>` y `Content-Type: application/json`. En OpenRouter se envían además las cabeceras `HTTP-Referer: https://github.com/VICTOREB13/App-Food-Tracker` y `X-OpenRouter-Title: Food Tracker`.

| Proveedor | Endpoint de inferencia | Endpoint de catálogo | Cabeceras extra |
| --- | --- | --- | --- |
| `openrouter` (`OpenRouter`) | `POST https://openrouter.ai/api/v1/chat/completions` | `GET https://openrouter.ai/api/v1/models` | `HTTP-Referer`, `X-OpenRouter-Title` |
| `opencode_go` (`OpenCode Go`) | `POST https://opencode.ai/inference/go/openai/v1/chat/completions` | `GET https://opencode.ai/inference/go/v1/models` | Ninguna |
| `opencode_api` (`OpenCode API`) | `POST https://opencode.ai/inference/openai/v1/chat/completions` | `GET https://opencode.ai/inference/v1/models` | Ninguna |

- **Carga multimodal (`OpenAiCompatibleVisionService`):** envía mensajes `[system, user]` con bloques `{type: 'text'}` y `{type: 'image_url', image_url: {url: 'data:image/jpeg;base64,...'}}` para foto simple, sustitución y multiángulo (máximo 3 fotogramas con etiquetas posicionales `GeminiResilienceHelper.multiAngleFrameLabel` cuando hay ≥ 2 ángulos), `{type: 'input_audio', input_audio: {data, format}}` para voz y `response_format: {type: 'json_object'}`. Reutiliza `GeminiResilienceHelper`, `MealAnalysisResult.fromJsonString` y `AiResponseCache` con prefijo por `provider.storageValue`.
- **Telemetría de caché remota:** `OpenAiCompatibleRestClient` lee `usage.prompt_tokens`, `usage.prompt_tokens_details.cached_tokens`, `usage.completion_tokens` y `usage.total_tokens` y los registra en `AiCacheTelemetry`.
- **Catálogo de modelos (`OpenAiCompatibleModelService`):** consulta `GET modelsUrl`, filtra por modalidad `image` cuando `architecture.input_modalities` o `input_modalities` están presentes, prioriza modelos curados y usa respaldo offline por proveedor ante errores.
- **Omisión de Decision Gate:** `AiVisionProviderFactory.shouldRunDecisionGate(provider)` devuelve `true` solo para `gemini`. En `openrouter`, `opencode_go` y `opencode_api`, tanto `OpenAiCompatibleVisionService` como `AnalysisQueueService` omiten por completo `DecisionGateService.evaluatePhoto`.
- **Asesor dietético (`DietAdvisorService`):** cuando el proveedor activo es compatible con OpenAI y tiene clave configurada, consulta `OpenAiCompatibleRestClient.chatCompletions` aislando la clave de caché por `provider.storageValue`.
