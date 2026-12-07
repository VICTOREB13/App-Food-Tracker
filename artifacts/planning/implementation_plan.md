---
tipo: implementation_plan
proyecto: App_Food_Tracker
iteracion: v1.5.4
estado: activo
fecha: 2026-12-07
tags: [proyecto, implementation_plan, v1-5-4, inference-patch, gemini-decisions, auto-thinking, multi-photo, usda, exif]
---

# 🎯 Plan de Implementación v1.5.4: Parche Enfocado de Inferencia, Gemini Decisions (AUTO) y Multi-Foto

> **Mesa de Control (Orquestador Principal):** Plan atómico bajo estricto principio YAGNI para resolver los puntos de falla detectados en el motor de inferencia multimodal, `DecisionGateService` / modo `AUTO`, normalización USDA y activar captura multi-ángulo (2–3 fotos) sin migración de base de datos ni rediseños UI masivos (diferidos a `v1.6.0` / `v1.7.0`).

---

## 🎯 Objetivo de la Iteración
Corregir de forma inmediata la precisión de estimación nutricional y el enrutamiento de razonamiento `AUTO` en `v1.5.4` manteniendo 100% de archivos en `lib/` estrictamente `< 300 LoC` y `0` directivas `// ignore`:
1. Conectar `DecisionGateService` al endpoint real `POST /v1beta/decisions` (`answers`), evitar llamadas duplicadas desde la cola y evitar errores `HTTP 400` en modelos Gemini 3.x (`XHIGH` -> `HIGH`, `gemini-3.1-pro-preview`).
2. Eliminar la triple recompresión JPEG y pérdida de orientación EXIF en imágenes, corregir división falsa por comas en `MealDecomposer`, marcar `isPartial = true` ante reparaciones JSON, cablear contexto completo (`dishDepthCm`, `dishShape`, `maxOutputTokens`, `language`, `justificacion_visual`, `pantry_dao` cap) y corregir escalado por 100g en USDA.
3. Activar el flujo multi-ángulo de 2–3 fotos sobre `analyzeVideoFramesMeal` sin tocar el esquema SQLite v4, y alinear el diálogo de voz/texto con el modelo, prompt y nivel de pensamiento guardados.

---

## 🛠️ Fases de Ejecución

```text
+----------------- [ TIMELINE: ITERATION v1.5.4 ] -----------------+
|                                                                  |
|  ●  01  Fase 1: Plan Cleanup & SDD Alignment (`plans-auditor`)   |
|     │   - Purgar planes obsoletos v1.4.6 y spec pre-VSA          |
|     │   - Diferir UI overhaul v1.6.0 / v1.7.0                    |
|     ▼                                                            |
|  ●  02  Fase 2: Gemini Decisions & AUTO (`decisions-auditor`)    |
|     │   - Endpoint POST /v1beta/decisions + parser `answers`     |
|     │   - Cap XHIGH->HIGH en Gemini 3.x + telemetría UI          |
|     ▼                                                            |
|  ●  03  Fase 3: Inference Accuracy & Ports (`inference-auditor`) |
|     │   - EXIF bakeOrientation, isPartial, schema & USDA 100g    |
|     │   - Contexto completo en ports, adapter y `pantry_dao`     |
|     ▼                                                            |
|  ●  04  Fase 4: Multi-Photo & Queue Wiring (`multiphoto-ui`)     |
|     │   - Multi-pick 2-3 ángulos en `DashboardFabMenu`           |
|     │   - Reuso de `precomputedDecision` y config en VoiceDialog |
|     ▼                                                            |
|  ○  05  Fase 5: Quality Gate & Release (`verifier-2` / Release)  |
|         - `flutter analyze`, `flutter test`, `bun test`,         |
|           `bun run validate`, changelog v1.5.4 y tag `v1.5.4`    |
|                                                                  |
+------------------------------------------------------------------+
```

### Fase 1: Saneamiento de Planes (`plans-auditor`)
1. Eliminar `artifacts/planning/implementation_plan_v1_4_6.md` y `prj_app_food_tracker_especificacion_mejoras_motor_inferencia.md`.
2. Reemplazar `artifacts/planning/implementation_plan.md` y actualizar `artifacts/planning/task.md` para `v1.5.4`.
3. Podar `artifacts/planning/implementation_plan_v1_6_0.md` dejando solo Fases 1, 3 y 4 con rutas VSA vigentes y trasladando Fases 2, 5 y 6 al backlog `v1.7.0`.
4. Validar esquemas con `bun run test:artifacts`.

### Fase 2: Gemini Decisions & Modo `AUTO` (`decisions-auditor`)
1. **`lib/core/services/ai/gemini_rest_client.dart`:**
   - Actualizar `postDecision` para invocar `POST $baseUrl/decisions` con payload `gemini-decision-1` (`input` multimodal + `questions` tipadas) y parsear `{answers: ...}`.
   - En `buildGenerationConfig`, normalizar `gemini-3.1-pro` -> `gemini-3.1-pro-preview` y acotar `XHIGH` -> `HIGH` en Gemini 3.x (solo Gemini 4 soporta `XHIGH`).
2. **`lib/core/services/ai/decision_gate_service.dart` & `lib/core/interfaces/decision_gate_service_interface.dart`:**
   - Parsear `answers` de `/v1beta/decisions`, elevar `timeoutDuration` a `5000ms` y omitir recompresión redundante si la imagen ya está redimensionada/compacta.
3. **`lib/core/services/ai/gemini_model_service.dart` & `lib/features/food_entry/widgets/meal_ai_validation_chips.dart`:**
   - Alinear catálogo/reglas de `gemini-3.1-pro-preview` y `thinkingLevel`; preservar `thinkingLevel` en `_formatTelemetry` aun cuando `isFallback == true`.
4. **Tests TDD:** Actualizar y pasar `test/services/decision_gate_service_test.dart`, `test/services/gemini_rest_client_test.dart` y `test/services/gemini_model_service_test.dart`.

### Fase 3: Precisión de Inferencia, Puertos y USDA (`inference-auditor`)
1. **`lib/core/services/ai/gemini_vision_service.dart`, `lib/core/interfaces/vision_model_provider_interface.dart`, `lib/core/ports/ai_vision_port.dart`, `lib/core/adapters/gemini_ai_vision_adapter.dart`:**
   - Normalizar `gemini-3.1-pro-preview` y alinear `fallbackModel` a `'gemini-3.6-flash'`.
   - Aceptar `precomputedDecision`, `dishDepthCm`, `dishShape`, `maxOutputTokens`, `language` y `thinkingLevel` across entrypoints; cablear `DecisionGateService`, `thinkingLevel`, `language` y tope de 3 frames en `analyzeVideoFramesMeal`.
   - Marcar `isPartial = true` cuando `JsonRepairHelper.repair` rescate JSON truncado; retirar fallback unario duplicado.
2. **`lib/core/services/ai/gemini_resilience_helper.dart`:**
   - Inyectar `dishDepthCm` y `dishShape` en `buildUserPrompt` y `buildVideoFramesUserPrompt`, añadir variante en inglés de `buildVideoFramesUserPrompt` y agregar `justificacion_visual` concisa en `mealAnalysisSchema.items` preservando las directivas causales (< 300 LoC).
3. **`lib/features/food_entry/services/image_processing_service.dart`:**
   - Aplicar `img.bakeOrientation(decoded)` en `compressAndResize` y evitar recompresión si dimensiones `<= targetMaxDimension` y tamaño compacto.
4. **`lib/features/food_entry/models/meal_analysis_result.dart`, `lib/features/food_entry/models/meal_decomposer.dart`, `lib/core/models/usda_food_item.dart`, `lib/features/food_entry/services/food_search_coordinator.dart`, `lib/core/database/daos/pantry_dao.dart`:**
   - Evitar fragmentación falsa por comas/200g en `MealDecomposer`; corregir normalización por 100g en `UsdaFoodItem.toFoodItem()` preservando `fiber` y `sodium`; limitar `getPantryPromptContext()` (`LIMIT 40`) con micronutrientes clave.
5. **Tests TDD:** Validar `test/services/gemini_vision_service_test.dart`, `test/services/usda_food_data_service_test.dart` y pruebas unitarias asociadas.

### Fase 4: Activación Multi-Foto (2–3 Ángulos) y Wiring de Cola/UI (`multiphoto-ui`)
1. **`lib/features/food_entry/widgets/meal_image_picker.dart`:**
   - Cambiar `compressAndResize` síncrono a `compressAndResizeAsync` y añadir helper de captura/selección multi-foto (2–3 ángulos) manteniendo `Meal.imagePath` con la imagen principal (0 cambios de esquema SQLite).
2. **`lib/core/models/analysis_task.dart` & `lib/features/food_entry/services/analysis_queue_service.dart`:**
   - Reutilizar `precomputedDecision` evitando doble llamada a `DecisionGateService` y propagar `dishDepthCm`, `dishShape`, `language`, `maxOutputTokens` y lista de frames adicionales cuando aplique.
3. **`lib/features/dashboard/widgets/dashboard_fab_menu.dart` & `lib/features/dashboard/dashboard.view.dart`:**
   - Activar `onVideoScan` en `DashboardView` como escaneo multi-ángulo (2–3 fotos) conectado a `AnalysisQueueService` -> `analyzeVideoFramesMeal`.
4. **`lib/features/food_entry/widgets/meal_detail_actions.dart` & `lib/features/dashboard/widgets/voice_meal_recording_dialog.dart`:**
   - Pasar `dishwareDiameterCm`, `dishDepthCm`, `dishShape`, `pantryContext` y `language` en `reanalyzeMealWithAi`; usar `selectedModel`, `masterPrompt`, `pantryContext`, `thinkingLevel` y `language` guardados en `VoiceMealRecordingDialog`.

### Fase 5: Quality Gate & Release (`verifier-2` / Release)
1. Verificar `< 300 LoC` por archivo en `lib/` y `0` comentarios `// ignore`.
2. Ejecutar `flutter analyze` (0 issues), `flutter test` (100% PASS), `bun test` y `bun run validate` (100% PASS).
3. Actualizar `artifacts/audit_reports/audit_report.md`, `artifacts/planning/changelog_v1.md`, `pubspec.yaml` (`1.5.4+1`) y publicar tag `v1.5.4`.
