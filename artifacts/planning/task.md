---
tipo: task_list
proyecto: App_Food_Tracker
iteracion: v1.5.4
estado: activo
fecha: 2026-12-07
tags: [proyecto, tasks, checklist, v1-5-4, inference-patch, gemini-decisions, auto-thinking, multi-photo, usda, exif]
---

# 📋 Checklist Maestro de Tareas de Agentes (v1.5.4)

> **Mesa de Control (Project-Planner):** Este checklist asigna y verifica los entregables atómicos del parche enfocado `v1.5.4` (Inferencia, Gemini Decisions / `AUTO`, Multi-Foto 2–3 ángulos y saneamiento de planes). Cada tarea completada se marca con `[x]`.

## 🌟 Iteración v1.5.4: Parche Enfocado de Inferencia, Gemini Decisions (AUTO) y Multi-Foto

### 🗂️ 1. Saneamiento de Planes y Artefactos (Swarm: `plans-auditor`)
- [x] (plans-auditor) [planning] Eliminar planes obsoletos `artifacts/planning/implementation_plan_v1_4_6.md` y `prj_app_food_tracker_especificacion_mejoras_motor_inferencia.md` :: Verify: `bun run test:artifacts`
- [x] (plans-auditor) [planning] Sobrescribir `artifacts/planning/implementation_plan.md` y actualizar `artifacts/planning/task.md` para el parche enfocado `v1.5.4` :: Verify: `bun run test:artifacts`
- [x] (plans-auditor) [planning] Podar `artifacts/planning/implementation_plan_v1_6_0.md` dejando solo Fases 1, 3 y 4 con rutas VSA reales y mover Fases 2, 5 y 6 al backlog `v1.7.0` :: Verify: `bun run test:artifacts`

### 🧠 2. Gemini Decisions & Modo `AUTO` (Swarm: `decisions-auditor`)
- [x] (decisions-auditor) [ai] Actualizar `GeminiRestClient.postDecision` hacia `POST /v1beta/decisions` con payload `gemini-decision-1` y parseo de `answers` :: Verify: `flutter test test/services/gemini_rest_client_test.dart`
- [x] (decisions-auditor) [ai] Actualizar `DecisionGateService` (timeout 5s, parseo de `answers`, skip de recompresión redundante) y `IDecisionGateService` :: Verify: `flutter test test/services/decision_gate_service_test.dart`
- [x] (decisions-auditor) [ai] Normalizar `gemini-3.1-pro-preview` y limitar `XHIGH` -> `HIGH` en modelos Gemini 3.x en `GeminiRestClient` y `GeminiModelService` :: Verify: `flutter test test/services/gemini_model_service_test.dart`
- [x] (decisions-auditor) [food_entry] Preservar `thinkingLevel` en `MealAiValidationChips._formatTelemetry` cuando `isFallback == true` :: Verify: `flutter analyze`

### 🔬 3. Precisión de Inferencia, Puertos y USDA (Swarm: `inference-auditor`)
- [x] (inference-auditor) [ai] Actualizar `GeminiVisionService`, interfaces y adaptador (`gemini-3.1-pro-preview`, `fallbackModel: gemini-3.6-flash`, `precomputedDecision`, `dishDepthCm`/`dishShape`, `maxOutputTokens`, `language`, `thinkingLevel`, `isPartial`, tope 3 frames en `analyzeVideoFramesMeal`) :: Verify: `flutter test test/services/gemini_vision_service_test.dart`
- [x] (inference-auditor) [ai] Actualizar `GeminiResilienceHelper` (`dishDepthCm`/`dishShape`, `buildVideoFramesUserPrompt` EN/ES, `justificacion_visual` en esquema) manteniendo `< 300 LoC` :: Verify: `flutter test test/services/gemini_vision_service_test.dart`
- [x] (inference-auditor) [food_entry] Añadir `img.bakeOrientation` y short-circuit anti-recompresión en `ImageProcessingService.compressAndResize` :: Verify: `flutter test`
- [x] (inference-auditor) [food_entry] Evitar división falsa por comas en `MealDecomposer`, corregir normalización 100g en `UsdaFoodItem.toFoodItem()` + `FoodSearchCoordinator`, y limitar `PantryDao.getPantryPromptContext()` (`LIMIT 40`) :: Verify: `flutter test test/services/usda_food_data_service_test.dart`

### 📸 4. Multi-Foto (2–3 Ángulos) & Wiring de Cola/UI (Swarm: `multiphoto-ui`)
- [x] (multiphoto-ui) [food_entry] Migrar `meal_image_picker.dart` a `compressAndResizeAsync` y añadir selector multi-foto (2–3 ángulos) sin migrar esquema SQLite :: Verify: `flutter test`
- [x] (multiphoto-ui) [dashboard] Activar `DashboardFabMenu.onVideoScan` en `DashboardView` hacia `AnalysisQueueService` -> `analyzeVideoFramesMeal` :: Verify: `flutter test`
- [x] (multiphoto-ui) [food_entry] Reutilizar `precomputedDecision` y propagar `dishDepthCm`, `dishShape`, `language`, `maxOutputTokens` en `AnalysisQueueService` y `reanalyzeMealWithAi` :: Verify: `flutter test test/services/analysis_queue_service_test.dart`
- [x] (multiphoto-ui) [dashboard] Cablear `selectedModel`, `masterPrompt`, `pantryContext`, `thinkingLevel` y `language` guardados en `VoiceMealRecordingDialog` :: Verify: `flutter test`

### 🛡️ 5. Quality Gate & Release Pipeline `v1.5.4` (Swarm: `verifier-2` & Orquestador)
- [x] (verifier-2) [quality] Auditar `< 300 LoC` (258/258 archivos en `lib/`), `0` directivas `// ignore`, `bun test` y `bun run validate` :: Verify: `bun run validate`
- [ ] (verifier-2) [quality] Verificar `flutter analyze` (0 issues) y suite completa `flutter test` en CI / host con Flutter SDK :: Verify: `flutter test`
- [ ] (release-pipeline) [release] Commit `chore(release): v1.5.4`, tag `v1.5.4`, push y monitoreo de GitHub Actions CI :: Verify: `bun run check:all`

---

## 🌟 Iteración v1.5.3: Resiliencia de Inferencia AI, Modo AUTO de Razonamiento, Master Prompt Bilingüe Ultra-Denso y Motor de Recomendación Longitudinal ("What Should I Eat Today?")

### 🤖 1. Resiliencia de Inferencia y Normalización de Modelos (Swarm: `engine`)
- [x] (Software-Architect / `engine`) Sanitizar prefijo `models/` universalmente en `GeminiRestClient`, `GeminiModelService` y `GeminiResilienceHelper`.
- [x] (Software-Architect / `engine`) Prevenir HTTP 400 `INVALID_ARGUMENT` reconstruyendo el payload dinámicamente en `executeWithRetry` al hacer fallback a modelos Lite.
- [x] (Software-Architect / `engine`) Soporte resiliente a rupturas de sockets y cortes de stream con backoff exponencial y jitter aleatorio.
- [x] (Software-Architect / `engine`) Implementar modo dinámico `AUTO` enlazado a la complejidad analizada por `gemini-decision-1` en el pre-gate.

### 💾 2. Persistencia de Telemetría y De-duplicación UI (Swarm: `domain` & `bridge`)
- [x] (Data-Specialist / `domain`) Serializar mapa enriquecido (`analysis.toMap()`) en `ai_breakdown_json`, persistiendo `model_used`, `is_fallback`, `thinking_level` y `razonamiento_volumetrico`.
- [x] (Frontend-UI / `bridge`) Preservar badges de telemetría al navegar entre el timeline y `MealDetailView`.
- [x] (Frontend-UI / `bridge`) Erradicar triple repetición de texto en el selector de modelos con `GeminiModelInfo.hasUsefulDescription`.

### 📝 3. Master Prompt Ultra-Denso Bilingüe (Paso 1 - Swarm: `engine`)
- [x] (Software-Architect / `engine`) Comprimir `baseSystemInstruction` (< 15 líneas) exigiendo obligatoriamente todos los campos de la app (`alimento, gramos_estimados, calorias, proteinas_g, carbohidratos_g, grasas_g, fibra_g, sodio_mg, azucar_g, razonamiento_volumetrico, plato, porcentaje_certeza, margen_error_kcal`).
- [x] (Software-Architect / `engine`) Añadir `baseSystemInstructionEn` y parámetro `language: 'es'/'en'` en `GeminiResilienceHelper` y `GeminiVisionService`.
- [x] (Software-Architect / `engine`) Unificar y desduplicar secciones de macronutrientes en `MetabolicPromptGenerator`.

### 🥗 4. Motor de Recomendación Longitudinal ("What Should I Eat Today?" - Paso 2 - Swarm: `engine` & `bridge`)
- [x] (Software-Architect / `engine`) Crear modelo `DietPatternInsight` y servicio `DietAdvisorService` conectando registros SQLite a 7, 14 y 30 días con Gemini.
- [x] (Software-Architect / `engine`) Implementar caché multi-ventana (`Map<int, ...>`) y tolerancia a fallos con fallback offline determinista.
- [x] (Frontend-UI / `bridge`) Crear modal Dark Bento `AiDietPatternSheet` con selector de 7, 14 y 30 días, tarjetas temáticas, menú visual de manos y snacks locales (Farmatodo).
- [x] (Frontend-UI / `bridge`) Integrar botón de acceso rápido en `WhatToEatSheet` y `RecommendationDiagnosticCard`.

### 🧹 5. Refactor & Untangle (DeepCoder)
- [x] (Full-Stack / `DeepCoder`) Extraer `IDietAdvisorService` para inversión de dependencias y desacoplar vistas de implementaciones concretas.
- [x] (Full-Stack / `DeepCoder`) Tipar fuertemente `List<Meal>` y robustecer parseo JSON con `JsonRepairHelper.repair`.
- [x] (Full-Stack / `DeepCoder`) Auditar 100% de archivos en `lib/` estrictamente < 300 LoC.

### 🛡️ 6. Quality Gate & Release Pipeline v1.5.3 (Swarm: `audit` & Orquestador)
- [x] (Systems-Auditor / `audit`) Validar `bun test` y `bun run validate` 100% en verde.
- [x] (Release-Engineer) Bump de versión a `1.5.3+1` en `pubspec.yaml` y `AppConstants.appVersion`.
- [x] (Release-Engineer) Registrar notas en `artifacts/planning/changelog_v1.md`.
- [x] (Release-Engineer) Commit semántico `chore(release): v1.5.3`, tag anotado `v1.5.3`, `git push` y monitoreo de GitHub Actions.

---

## 🌟 Iteración v1.5.2: Audio & Voice Mode, Tipografía Bento, Persistencia de Fotos, Estado Reactivo, Telemetría de Modelo y Niveles de Razonamiento

### 🎙️ 1. Restauración del Modo Voice / Audio y Análisis por Texto (Swarm: `engine`)
- [x] (Software-Architect / `engine`) Implementar método `analyzeMealText(String description)` en `GeminiVisionService` / `GeminiRestClient` para procesar inferencia de texto sin audio simulado.
- [x] (Software-Architect / `engine`) Reparar `VoiceMealRecordingDialog`: bifurcar flujo para enviar texto directo si hay descripción escrita, y capturar audio real si se activa grabación.
- [x] (Software-Architect / `engine`) Co-localizar suite TDD `test/features/dashboard/voice_meal_recording_dialog_test.dart` validando ambos flujos sin error 400.

### 📐 2. Tipografía Bento y Auto-Escalado de Macros (Swarm: `bridge`)
- [x] (Frontend-UI / `bridge`) Envolver etiqueta de macro en `FittedBox` con `maxLines: 1` en `MacroBentoCard` (`lib/features/dashboard/widgets/macro_bento_card.dart`).
- [x] (Frontend-UI / `bridge`) Aplicar auto-escalado o etiqueta corta ("Carbs"/"Carbos") en `MealDetailView` (`lib/features/food_entry/meal_detail.view.dart`).
- [x] (Frontend-UI / `bridge`) Verificar legibilidad en resoluciones móviles estándar y angostas (320px - 414px).

### 💾 3. Persistencia de Fotos y Enlaces en Almacenamiento Permanente (Swarm: `domain`)
- [x] (Data-Specialist / `domain`) Actualizar `MealImageStorageResolver` para almacenar permanentemente en `getApplicationDocumentsDirectory()` (`appDocDir.path/Pictures/FoodTracker/images/`).
- [x] (Data-Specialist / `domain`) Erradicar el fallback primario a `Directory.systemTemp` en el guardado de comidas.
- [x] (Data-Specialist / `domain`) Validar resiliencia de rutas de imagen ante esperas prolongadas y reinicios de la aplicación.

### 🔄 4. Auto-Refresco Reactivo del Dashboard tras Análisis AI (Swarm: `domain`)
- [x] (Data-Specialist / `domain`) Enlazar `AnalysisQueueService` con `DashboardController.instance.loadDashboardData()` en transiciones de estado `completed` y `failed`.
- [x] (Data-Specialist / `domain`) Notificar a listeners de `FoodEntryController` y `DashboardController` para actualización instantánea de calorías y lista de comidas.

### 🍱 5. Rediseño Dark Bento del Modal de Master Prompt (Swarm: `bridge`)
- [x] (Frontend-UI / `bridge`) Rediseñar `MasterPromptBottomSheet` (`lib/features/settings_profile/widgets/profile/master_prompt_bottom_sheet.dart`) al estilo Dark Bento.
- [x] (Frontend-UI / `bridge`) Incorporar mini-tarjetas modulares para Biometría, TDEE, Presupuesto Calórico y Macros con chips temáticos.
- [x] (Frontend-UI / `bridge`) Añadir selector de pestañas (Resumen Bento vs. Editor) y botón de copiado al portapapeles.
- [x] (Frontend-UI / `bridge`) Asegurar que el archivo y componentes auxiliares permanezcan estrictamente < 300 LoC.

### 🎛️ 6. Ventana de Contexto Dinámica y Reactiva (Swarm: `engine`)
- [x] (Software-Architect / `engine`) Implementar calculador liviano de métricas de contexto (`ContextMetricsCalculator`) calculando tokens de System Prompt, Despensa, Imagen (768px) y Notas.
- [x] (Frontend-UI / `bridge`) Actualizar `GeminiModelSelectorCard` y `ModelPickerBottomSheet` para mostrar `Uso: ~2.1k / 1024k tokens (0.2%)` con modal/tooltip de desglose.

### 🔍 7. Telemetría de Inferencia en JSON y Badge de Modelo en UI (Swarm: `engine` & `bridge`)
- [x] (Software-Architect / `engine`) Registrar `model_used`, `is_fallback` y `thinking_level` en `MealAnalysisResult` y en `ai_breakdown_json` de `Meal`.
- [x] (Frontend-UI / `bridge`) Renderizar badge informativo en `MealDetailView` y tarjeta de comida indicando el modelo real usado y el nivel de esfuerzo (`Gemini 4 Hydrogen · Esfuerzo: Medio` o `Fallback: Gemini 2.5 Flash`).

### ⚙️ 8. Personalización de Nivel de Pensamiento y Presupuesto de Tokens (Swarm: `bridge` & `engine`)
- [x] (Frontend-UI / `bridge`) Incorporar selector de nivel de pensamiento (`OFF`, `LOW`, `MEDIUM`, `HIGH`, `XHIGH`) y selector de tokens de salida (`4k`, `8k`, `16k`) en Ajustes de Modelo IA.
- [x] (Software-Architect / `engine`) Persistir preferencias del usuario e inyectarlas dinámicamente en `GeminiRestClient.buildGenerationConfig()`.
- [x] (Software-Architect / `engine`) Garantizar y documentar que `DecisionGateService` (`gemini-decision-1`) utiliza la API Key del usuario.

### 🛡️ 9. Quality Gate y Linter (Swarm: `audit`)
- [x] (Systems-Auditor / `audit`) Verificar 100% de tests en verde (`flutter test` y `bun test`).
- [x] (Systems-Auditor / `audit`) Auditar `flutter analyze` confirmando 0 issues, 0 warnings y 0 deprecaciones.
- [x] (Systems-Auditor / `audit`) Auditar presupuesto de líneas de código (< 300 LoC por archivo en `lib/`).
- [x] (Systems-Auditor / `audit`) Emitir reporte `artifacts/audit_reports/audit_report.md` con veredicto `PASS`.

### 🚀 10. Pipeline de Release v1.5.2 (Orquestador / `release-pipeline`)
- [x] (Release-Engineer) Actualizar `pubspec.yaml` a `version: 1.5.2+1`.
- [x] (Release-Engineer) Registrar entradas en `artifacts/planning/changelog_v1.md`.
- [x] (Release-Engineer) Compilar notas de versión en `RELEASE_NOTES.md`.
- [x] (Release-Engineer) Crear commit semántico `chore(release): v1.5.2`, tag anotado `v1.5.2` y publicar release vía `gh release create`.

---

## 🌟 Iteración v1.5.1: Modernización a Material UI Oficial y Saneamiento de Quality Gate

### 🧭 1. Core & Working Tree Consolidation (Swarm: `domain` & `audit`)
- [x] (Data-Specialist) Consolidar e incorporar en commit los 7 archivos del working tree con fixes de `GeminiRestClient`, types y lints.
- [x] (Systems-Auditor) Verificar que los 8 errores de compilación y 2 warnings queden en 0.

### 🎨 2. Modernización de Sistema de Diseño UI (Swarm: `engine` & `bridge`)
- [x] (Software-Architect) Añadir `material_ui: ^1.11.0`, `cupertino_ui: ^1.11.0` y `flutter_test: sdk: flutter` a `dependencies` en `pubspec.yaml`.
- [x] (Software-Architect) Migrar masivamente todos los imports de `package:flutter/material.dart` a `package:material_ui/material_ui.dart`.
- [x] (Frontend-UI) Implementar `MaterialUiCompatibilityBridge` en `lib/main.dart` envolviendo `MaterialApp`.
- [x] (Frontend-UI) Ajustar delegados de localización en `lib/l10n/app_localizations.dart` para consumir `material_ui` y `cupertino_ui`.

### 🛡️ 3. Sanitización de Linter y Paridad VSA (Swarm: `audit`)
- [x] (Systems-Auditor) Depurar 43 imports redundantes (`unnecessary_import`).
- [x] (Systems-Auditor) Anteponer `const` en esquemas estáticos de `gemini_resilience_helper.dart`.
- [x] (Systems-Auditor) Asegurar `analysis_options.yaml` limpio sin directivas `ignore`.
- [x] (Systems-Auditor) Auditar que el 100% de los archivos Dart en `lib/` sean estrictamente < 300 LoC.

### 🧪 5. Saneamiento de Fixtures de Testing (24 Test Fixes) (Swarm: `engine`, `domain`, `bridge`, `audit`)
- [x] (Software-Architect / `engine`) Añadir columnas `expiration_date TEXT` y `stock_quantity REAL` a `DatabaseSchema.createPantryTable` y `onUpgrade`, y retornar lista inmutable en `BiometricsWeightController.weightLogs`.
- [x] (Data-Specialist / `domain`) Alinear `GeminiVisionService.userFriendlyErrorMessage` y fixtures de tests de Gemini (`gemini_resilience_helper_test`, `gemini_vision_json_parsing_test`, `ingredient_substitution_test`, `gemini_model_service_test`, `gemini_and_storage_adversarial_test`).
- [x] (Frontend-UI / `bridge`) Alinear textos Plain Language en tests de widgets (`quick_meal_dialog_test`, `user_profile_screen_test`, `app_localizations_test`) y controlador en `metrics_screen_test`.
- [x] (Systems-Auditor / `audit`) Validar `bun test`, `bun run lint:contracts`, `bun run validate`, auditar < 300 LoC y confirmar 0 violaciones.

### 🚀 4. CI Determinista y Publicación Release v1.5.1 (Orquestador / `release-pipeline`)
- [x] (DevOps-Engineer) Configurar channel: 'stable' en los workflows de GitHub Actions.
- [x] (Project-Planner) Actualizar `pubspec.yaml` a `version: 1.5.1+1`.
- [x] (Project-Planner) Registrar notas en `artifacts/planning/changelog_v1.md` y `artifacts/audit_reports/audit_report.md`.
- [x] (Release-Engineer) Crear commit semántico chore(release): v1.5.1, tag anotado v1.5.1 y publicar release vía gh release create (Completado y publicado oficialmente en GitHub Releases).

---

## 🌟 Iteración v1.5.0: Modernización del Motor de Inferencia, Cliente REST v1beta, Pre-Gate Multimodal y Resiliencia en Red Móvil

### 🧭 1. Software-Architect & Backend-Engine (Swarm: `engine`)
- [x] (Software-Architect) Remover `google_generative_ai: ^0.4.6` de `pubspec.yaml` y actualizar manifiesto a `version: 1.5.0+1`.
- [x] (Software-Architect) Crear `lib/core/services/ai/gemini_rest_client.dart` (< 250 LoC) para transporte SSE y Unary contra `/v1beta`.
- [x] (Software-Architect) Implementar `lib/core/services/ai/decision_gate_service.dart` (< 250 LoC) con `gemini-decision-1` para detección de no-comida, calidad y complejidad.
- [x] (Software-Architect) Implementar `lib/core/services/ai/gemini_cache_service.dart` (< 200 LoC) con evaluación de umbral mínimo de tokens y fallback inline.
- [x] (Software-Architect) Registrar los nuevos servicios en `lib/core/di/service_locator.dart`.

### 🔄 2. Data & Domain Specialist (Swarm: `domain`)
- [x] (Data-Specialist) Corregir imports de `lib/core/models/analysis_task.dart` y `usda_food_item.dart` hacia sus respectivas rebanadas en `features/`.
- [x] (Data-Specialist) Actualizar `MealAnalysisResult` con campo `isPartial: true` y cálculo determinista de totales sin depender de objeto `totales`.
- [x] (Data-Specialist) Actualizar `GeminiResilienceHelper.mealAnalysisSchema` eliminando `"totales"` y asegurando paridad con Gemini 3.x (`thinkingLevel`, `temperature: 1.0`).
- [x] (Data-Specialist) Unificar `ImageProcessingService` a dimensión máxima `768x768 px` (JPEG 85%).
- [x] (Data-Specialist) Corregir tipo `WeightLog` en `lib/features/biometrics_weight/biometrics_weight.controller.dart`.

### 🔌 3. UI & Hexagonal Adapters (Swarm: `adapters`)
- [x] (Frontend-UI) Conectar `GeminiAiVisionAdapter` (`lib/core/adapters/gemini_ai_vision_adapter.dart`) con `GeminiRestClient`, `DecisionGateService` y `GeminiCacheService`.
- [x] (Frontend-UI) Implementar advertencia interactiva en `AnalysisProgressBanner` (`meal_analysis_pacing.dart`) para baja calidad o no-comida (`[Tomar otra foto]` / `[Analizar de todos modos]`).

### 🛡️ 4. Systems-Auditor & Verifier (Swarm: `verifier`)
- [x] (Systems-Auditor) Actualizar suites de prueba en `test/` adaptándolas a VSA/Micro-MVC (nombres de pantallas `DashboardView`, controladores).
- [x] (Systems-Auditor) Crear tests unitarios para `GeminiRestClient`, `DecisionGateService`, `GeminiCacheService` y cálculo determinista de `MealAnalysisResult`.
- [x] (Systems-Auditor) Ejecutar `bun test`, `bun run lint:contracts` y `bun run validate` garantizando 100% PASS.
- [x] (Systems-Auditor) Auditar que el 100% de los archivos en `lib/` cumplan `< 300 LoC`.

---

## 🌟 Iteración v1.4.6: Monolito Modular, Vertical Slice Architecture, Micro-MVC y Hexagonal Pragmática

### 🧭 1. Project-Planner & Software-Architect
- [x] (Software-Architect) Diseñar e implementar los 5 Puertos abstractos (`lib/core/ports/`) y 5 Adaptadores (`lib/core/adapters/`).
- [x] (Software-Architect) Diseñar e implementar las 7 Rebanadas Verticales en `lib/features/` bajo arquitectura VSA y Micro-MVC.
- [x] (Software-Architect) Consolidar la Opción B: Erradicar carpetas horizontales legadas (`screens/`, `controllers/`, `widgets/`, `models/`).
- [x] (Software-Architect) Reubicar canónicamente los 33 servicios de `lib/services/` entre `lib/core/` y `lib/features/<slice>/services/`.
- [x] (Project-Planner) Actualizar documentos vivos y deltas de arquitectura (`architecture.md`, `abstractions.md`, `api_spec.md`, `audit_report.md`, `changelog_v1.md`, `project_overview.md`).

### 🛡️ 2. Systems-Auditor & Quality-Gate
- [x] (Systems-Auditor) Auditar paridad SDD mediante `bun run lint:contracts` (0 faltantes, 0 huérfanos).
- [x] (Systems-Auditor) Auditar que el 100% de los 250 archivos Dart en `lib/` cumplan estrictamente `< 300 LoC`.
- [x] (Systems-Auditor) Verificar que no existan imports rotos en `lib/` ni en `test/`.
- [x] (Systems-Auditor) Ejecutar `bun test` y certificar Quality Gate PASS.
- [x] (Systems-Auditor) Validar los 9 artefactos del proyecto y 7 heurísticas FIFO con `bun run validate`.

### 🌐 3. DevOps-Engineer & Release-Pipeline
- [x] (DevOps-Engineer) Incrementar versión canónica a `v1.4.6` en `pubspec.yaml` y `app_constants.dart`.
- [x] (DevOps-Engineer) Generar sección de versión `[1.4.6]` en `changelog_v1.md`.
- [x] (DevOps-Engineer) Crear commit semántico de release y tag anotado `v1.4.6`.
- [x] (DevOps-Engineer) Ejecutar git push hacia el repositorio remoto y monitorear GitHub Actions.

---

## 🌟 Iteración v1.4.5: Arquitectura Archify v3.2, Normalización V9 de Artefactos y Exclusión de Metodología

### 🧭 1. Project-Planner & Software-Architect
- [x] (Project-Planner) Auditar y actualizar modelo de arquitectura Archify a v3.2 (`architecture_diagram.json` y `architecture_diagram.head.architecture.json`).
- [x] (Project-Planner) Generar comparativa visual nativa de arquitectura (`architecture_diagram_diff.html`) y validar 28/28 comprobaciones.
- [x] (Project-Planner) Compilar y entregar versión final showcase del diagrama de arquitectura (`architecture_diagram.html`) con 0 errores de composición y diagnóstico.
- [x] (Project-Planner) Normalizar artefactos vivos en `artifacts/architecture/` erradicando `version` y `fecha` volátiles en favor de SSoT perpetuo.

### 🛡️ 2. Systems-Auditor & Backend-Architect
- [x] (Backend-Architect) Sincronizar contratos SDD en `api_spec.md` con rutas del código fuente (`GET /api/resource`).
- [x] (Systems-Auditor) Auditar paridad SDD mediante `bun run lint:contracts` (0 faltantes, 0 huérfanos).
- [x] (Systems-Auditor) Auditar presupuestos FIFO en heurísticas aprendidas (`learned_heuristics.md` <= 30 líneas y <= 10 reglas).
- [x] (Systems-Auditor) Validar los 9 artefactos del proyecto con `bun run test:artifacts`.

### 🌐 3. DevOps-Engineer & Systems-Auditor
- [x] (DevOps-Engineer) Excluir metodología interna (.agents, AGENTS.md, Master Prompt.md, package.json, etc.) de Git via `.gitignore`.
- [x] (DevOps-Engineer) Desindexar `.agents/` y `AGENTS.md` del tracking de Git (`git rm --cached`).
- [x] (Systems-Auditor) Normalizar fin de línea y verificar paridad integral de artefactos antes de release v1.4.5.

---

## 🌟 Iteración v1.4.4: Integración de Identidad de Marca Oficial Victor Engineer

### 🧭 1. Brand-Architect & Frontend-UI
- [x] (Brand-Architect) Normalizar y extraer activos canónicos vectoriales oficiales (`ve-isotipo-red.svg`, `ve-isotipo-white.svg`, `ve-isotipo-dark.svg`).
- [x] (Frontend-UI) Refactorizar `VeLogo` (`lib/widgets/common/ve_logo.dart`) solucionando el problema de contraste (isotipo blanco sobre contenedor carmesí y modo transparente).
- [x] (Frontend-UI) Actualizar asset vectorial `lib/assets/images/icon.svg` y regenerar `app_icon.png` (fondo `#131210` e isotipo `#EF4444`) junto con mipmaps Android.
- [x] (Frontend-UI) Migrar tokens de color corporativo de `0xFFDC2626` a `0xFFEF4444` en `theme_manager.dart` y recursos nativos.

---

## 🌟 Iteración v1.4.3: Localización Data-Driven en Widgets Android (Sin values-xx/), Motor de Recomendaciones con Catálogos Modulares y Snacks Prácticos, y Disparador Ergonómico de Master Prompt

### 🧭 1. Project-Planner (Master Tech Lead & Orquestador)
- [x] (Project-Planner) Diseñar la arquitectura Data-Driven para widgets de Android (inyección dinámica desde Flutter SharedPreferences evitando carpetas `values-xx/` y redundancia de XMLs).
- [x] (Project-Planner) Diseñar la descomposición modular del catálogo de recomendaciones por tipos de comida (< 300 LoC por catálogo: Desayuno, Almuerzo, Cena, Snack).
- [x] (Project-Planner) Diseñar la experiencia de recarga y rotación dinámica ("Recargar ideas") con selector por categorías y snacks ligeros/prácticos.
- [x] (Project-Planner) Diseñar el disparador visible y ergonómico del Master Prompt en `MetabolicSummaryBentoCard` con botón dedicado `[Ver / Configurar Prompt]`.
- [x] (Project-Planner) Mantener la regla de oro de arquitectura estricta: 100% de archivos en `lib/` con `LOC < 300`.

### 🗄️ 2. Backend-Architect (Lógica de Inyección SharedPreferences y Motor de Recomendación)
- [x] (Backend-Architect) Crear `HomeWidgetStrings` mapeando el 100% de etiquetas (`label_*` y `widget_*`) desde `AppLocalizations` hacia SharedPreferences para Android.
- [x] (Backend-Architect) Actualizar `HomeWidgetService` con `saveLocaleStrings()` y `syncAllWidgetsWithLocale()`, ampliando timeout a 4s para persistencia concurrente robusta.
- [x] (Backend-Architect) Conectar `SettingsController.loadLocale()` y `setLocale()` para sincronizar inmediatamente los widgets de Android en cold-boot y al conmutar idioma.
- [x] (Backend-Architect) Modularizar catálogo en `BreakfastDishCatalog`, `LunchDishCatalog`, `DinnerDishCatalog` y `SnackDishCatalog` (38 opciones en total).
- [x] (Backend-Architect) Incorporar snacks prácticos y ligeros (barra de proteína, maní, frutos secos, yogur griego, frutas frescas, edamame, etc.) en lugar de platos complejos.
- [x] (Backend-Architect) Corregir motor de filtrado y rotación en `RecommendationFilterEngine` eliminando reordenamiento post-shuffle que anulaba la variedad al recargar.

### 🎨 3. Frontend-UI (Widgets Nativos Data-Driven, Selector de Categorías y Master Prompt Trigger)
- [x] (Frontend-UI) Actualizar los 5 providers de Nothing OS (`FoodTrackerCompactWidgetProvider.kt`, `Wide`, `Streak`, `Actions`, `Fasting`) para leer dinámicamente `widgetData.getString("label_*")` con fallbacks en `R.string.*`.
- [x] (Frontend-UI) Eliminar carpeta `values-en/` en Android y `strings_en.xml` en assets, manteniendo una única fuente XML para defaults de SO.
- [x] (Frontend-UI) Garantizar 100% de paridad byte a byte entre `android/app/src/main/...` y `lib/assets/android_widgets/`.
- [x] (Frontend-UI) Extraer componente táctil `MasterPromptBentoTrigger` con botón explícito `[Ver / Configurar]` e icono de apertura.
- [x] (Frontend-UI) Implementar `CategorySelectorBar` y botón "Recargar ideas" en `WhatToEatSheet` para rotación inmediata de recomendaciones.
- [x] (Frontend-UI) Registrar cadenas localizadas en `app_localizations_dashboard.dart` (`es` y `en`) para todas las nuevas interacciones.

### 🚀 4. DevOps-Engineer (Control de Versión y Despliegue)
- [x] (DevOps-Engineer) Incrementar versión a `1.4.3+1` en `pubspec.yaml` y `AppConstants.appVersion = '1.4.3'`.
- [x] (DevOps-Engineer) Documentar la versión `[1.4.3] - 2026-10-10` en `artifacts/planning/changelog_v1.md`.

### 🛡️ 5. Systems-Auditor (Pruebas Automatizadas y Quality Gate)
- [x] (Systems-Auditor) Crear pruebas unitarias para `HomeWidgetStrings` verificando el 100% de claves `label_*` en español e inglés.
- [x] (Systems-Auditor) Actualizar pruebas de `SettingsController` validando sincronización de widgets en `loadLocale()` y `setLocale()`.
- [x] (Systems-Auditor) Actualizar pruebas unitarias y de widgets para catálogos y categorías de recomendaciones en `test/services/nutritional_recommendation_service_test.dart` y `test/widgets/recommendations_widgets_test.dart`.
- [x] (Systems-Auditor) Crear pruebas para `MetabolicSummaryBentoCard` y su disparador de Master Prompt en `test/widgets/metabolic_summary_bento_card_test.dart`.
- [x] (Systems-Auditor) Auditar cumplimiento estricto del límite modular: 100% de archivos en `lib/` con `LOC < 300` (0 archivos >= 300).

---

## 🌟 Iteración v1.4.2: Widgets Nativos Nothing OS (Dot Matrix, Quick Actions, Fasting Timer), Rediseño de Master Prompt con Tabs, Exportación Clínica con Share Sheet Nativo y Armonización Visual

### 🧭 1. Project-Planner (Master Tech Lead & Orquestador)
- [x] (Project-Planner) Diseñar la arquitectura técnica de widgets nativos Nothing OS (Dot Matrix, Hub de Acciones Rápidas, Cronómetro de Ayuno y rediseño de widget compacto) en `artifacts/planning/implementation_plan.md`.
- [x] (Project-Planner) Diseñar la hoja modal inferior desacoplada `MasterPromptBottomSheet` (`heightFactor: 0.85`) con pestañas de Vista Previa y Editor para eliminar conflicto de gestos.
- [x] (Project-Planner) Diseñar la integración de Share Sheet nativo e intents de apertura de archivos con retroalimentación háptica en la exportación clínica.
- [x] (Project-Planner) Mantener la regla de oro de arquitectura estricta: 100% de archivos en `lib/` con `LOC < 300`.

### 🗄️ 2. Backend-Architect (Lógica de Sincronización, Intents Nativos y Colorimetría)
- [x] (Backend-Architect) Corregir desfase de sincronización en `MealController._syncNativeWidgets()` para calcular estrictamente métricas del día actual (`DateTime.now()`).
- [x] (Backend-Architect) Armonizar colores de macronutrientes en XMLs nativos (`colors.xml`, `colors_night.xml` en Android y assets) para paridad exacta con Flutter (Proteína `#10B981`, Carbohidratos `#F59E0B`, Grasas `#0EA5E9`).
- [x] (Backend-Architect) Erradicar destello verde global al seleccionar chips/filtros mediante `secondaryContainer: Color(0x26DC2626)` y `chipTheme` en `ThemeManager`.
- [x] (Backend-Architect) Implementar `MainActivity.kt` con canales `shareFile` (`ACTION_SEND`) y `openFile` (`ACTION_VIEW`).
- [x] (Backend-Architect) Crear servicio desacoplado `ClinicalShareService` (< 300 LoC) con resolución de tipo MIME y soporte multiplataforma.

### 🎨 3. Frontend-UI (Widgets Nativos Nothing OS, Master Prompt Sheet y UI Clínica)
- [x] (Frontend-UI) Diseñar drawables Nothing OS (`widget_circle_gauge.xml`, `widget_dot_active.xml`, `widget_dot_inactive.xml`, `widget_pill_button.xml`) y layouts (`food_tracker_widget_compact.xml`, `food_tracker_widget_streak.xml`, `food_tracker_widget_actions.xml`, `food_tracker_widget_fasting.xml`).
- [x] (Frontend-UI) Implementar `MasterPromptBottomSheet` (< 300 LoC) con pestañas "Vista Previa" y "Editor", métricas de resumen, copiado en 1 tap y restauración a valores por defecto.
- [x] (Frontend-UI) Actualizar `MetabolicSummaryBentoCard` eliminando el campo de texto estrecho y agregando botón directo de copiado y apertura de modal.
- [x] (Frontend-UI) Corregir layout jump en `ClinicalExportDialog` reorganizando chips en fila 50/50 y cuadrícula fija 2x2 para días, agregando botones "Compartir" y "Abrir Reporte" tras la exportación.
- [x] (Frontend-UI) Incorporar deep links `quick_meal` y `add_water` en `DashboardScreen`.

### 🚀 4. DevOps-Engineer (Android Manifest, Proveedores Nativos y Versionado)
- [x] (DevOps-Engineer) Actualizar `pubspec.yaml` a `version: 1.4.2+1` y `AppConstants.appVersion = '1.4.2'`.
- [x] (DevOps-Engineer) Registrar los 3 nuevos receivers en `AndroidManifest.xml` (`FoodTrackerStreakWidgetProvider`, `FoodTrackerActionsWidgetProvider`, `FoodTrackerFastingWidgetProvider`).
- [x] (DevOps-Engineer) Sincronizar drawables, layouts, providers y XMLs con `lib/assets/android_widgets/`.
- [x] (DevOps-Engineer) Actualizar `changelog_v1.md` con las notas formales de la versión `[1.4.2] - 2026-10-10`.

### 🛡️ 5. Systems-Auditor (Pruebas Automatizadas y Quality Gate)
- [x] (Systems-Auditor) Crear pruebas unitarias para `ClinicalShareService` en `test/services/clinical_share_service_test.dart`.
- [x] (Systems-Auditor) Actualizar pruebas de `HomeWidgetService` en `test/services/home_widget_service_test.dart` cubriendo los nuevos providers y métodos de ayuno/racha.
- [x] (Systems-Auditor) Crear pruebas de widget para `MasterPromptBottomSheet` en `test/widgets/master_prompt_bottom_sheet_test.dart`.
- [x] (Systems-Auditor) Auditar que el 100% de archivos en `lib/` cumplan estrictamente `< 300 LoC` (0 archivos >= 300).
- [x] (Systems-Auditor) Emitir reporte de auditoría y Quality Gate para v1.4.2.

---

## 🌟 Iteración v1.4.1: Saneamiento Integral de Localización (l10n), Arquitectura Modular por Dominios y Lenguajes, Cero Fallbacks Hardcodeados y Limpieza de Archivos Residuales

### 🧭 1. Project-Planner (Master Tech Lead & Orquestador)
- [x] (Project-Planner) Diseñar la arquitectura modular de carpetas de localización (`lib/l10n/domains/`, `lib/l10n/es/`, `lib/l10n/en/`) para escalabilidad multilingüe.
- [x] (Project-Planner) Establecer la política de Cero Fallbacks en Dart (`?? 'español'` eliminado; consumo directo de `AppLocalizations.of(context).key`).
- [x] (Project-Planner) Planificar la purga total de scripts y archivos de auditoría residuales generados durante el escaneo.
- [x] (Project-Planner) Actualizar los artefactos de planeación y versionado a `v1.4.1` (`task.md`, `changelog_v1.md`).

### 🗄️ 2. Backend-Architect (Arquitectura l10n Pure Dart, Interfaces de Dominio y Agregadores)
- [x] (Backend-Architect) Definir interfaces abstractas por dominio en `lib/l10n/domains/`: `core`, `dashboard`, `meal`, `metrics`, `profile`, `settings`.
- [x] (Backend-Architect) Implementar submódulos concretos en español en `lib/l10n/es/` y agregador `AppLocalizationsEs`.
- [x] (Backend-Architect) Implementar submódulos concretos en inglés en `lib/l10n/en/` y agregador `AppLocalizationsEn`.
- [x] (Backend-Architect) Configurar `AppLocalizations.of(context)` para retorno no-nulable con fallback interno seguro a `AppLocalizationsEs` y re-exportar fachada unificada.
- [x] (Backend-Architect) Reubicar extensión `MealTypeLocalization` en `lib/l10n/domains/app_localizations_meal.dart` y exportarla desde `lib/l10n/app_localizations.dart`.
- [x] (Backend-Architect) Eliminar archivos ARB obsoletos (`lib/l10n/app_es.arb`, `lib/l10n/app_en.arb`) y `l10n.yaml` tras la migración a 100% Pure Dart.

### 🎨 3. Frontend-UI (Saneamiento de UI en Pantallas y Widgets)
- [x] (Frontend-UI) Sanitizar el 100% de pantallas en `lib/screens/` reemplazando textos estáticos y operadores `??` por `l10n.key`.
- [x] (Frontend-UI) Conectar el 100% de widgets visuales en `lib/widgets/` (Bento cards, diálogos, sheets, botones, tooltips y banners) a `l10n`.
- [x] (Frontend-UI) Parametrizar renderizado de gráficos canvas en `WeightLineChartPainter` y `WeightChartRenderUtils` para estados vacíos localizados (`emptyPlaceholderText`).
- [x] (Frontend-UI) Unificar el 100% de imports del proyecto a `package:food_tracker/l10n/app_localizations.dart`.

### 🚀 4. DevOps-Engineer (Versionado, Pipeline CI/CD y Release)
- [x] (DevOps-Engineer) Incrementar versión a `1.4.1+1` en `pubspec.yaml` y `AppConstants.appVersion = '1.4.1'`, retirando `generate: true`.
- [x] (DevOps-Engineer) Purgar shims redundantes (`app_localizations_en.dart`, `app_localizations_es.dart`, `meal_type_l10n.dart`) y scripts residuales temporales del workspace.
- [x] (DevOps-Engineer) Ejecutar Quality Gate manual en GitHub Actions y publicar release oficial con tag `v1.4.1`.

### 🛡️ 5. Systems-Auditor (Pruebas Automatizadas y Quality Gate)
- [x] (Systems-Auditor) Actualizar `test/l10n/app_localizations_test.dart` y `test/widgets/meal_analysis_pacing_test.dart` a la fachada unificada.
- [x] (Systems-Auditor) Validar cobertura de `MealTypeLocalization` con pruebas de widget integradas.
- [x] (Systems-Auditor) Auditar que el 100% de archivos en `lib/` cumplan estrictamente la regla de oro `< 300 LoC` (0 archivos >= 300).
- [x] (Systems-Auditor) Emitir veredicto formal `PASS` para la iteración v1.4.1.

---

## 🌟 Iteración v1.4.0: Notificaciones en Segundo Plano, Resiliencia de Socket Gemini, Privacidad de Almacenamiento, Reportes PDF Clínicos y Purga de Justificación Visual

### 🧭 1. Project-Planner (Master Tech Lead & Orquestador)
- [x] (Project-Planner) Diseñar la arquitectura del sistema de notificaciones locales asíncronas y recordatorio exacto de ayuno con `flutter_local_notifications`.
- [x] (Project-Planner) Diseñar la resiliencia ante socket cuts y desconexiones abruptas (OS error: 104/10054) con fallback unario (`generateContent`) e interfaz desacoplada `IVisionModelProvider`.
- [x] (Project-Planner) Diseñar el selector de privacidad de almacenamiento de fotos (Público vs Privado aislado) en Settings.
- [x] (Project-Planner) Diseñar el generador de reportes clínicos dual (CSV y PDF con el paquete `pdf`) guardado en directorio accesible `/Documents/FoodTracker`.
- [x] (Project-Planner) Diseñar la purga de justificación volumétrica en el schema de Gemini y widgets UI (`FoodItemsListCard`, `FoodItemEditorDialog`).
- [x] (Project-Planner) Actualizar los artefactos de planeación, arquitectura, auditoría y changelog.

### 🗄️ 2. Backend-Architect (Servicios, Resiliencia, Notificaciones y Exportación)
- [x] (Backend-Architect) Implementar `NotificationService` e interfaz `INotificationService` (< 300 LoC) para canales locales, notificaciones de éxito/fallo de análisis y alarma exacta de ayuno.
- [x] (Backend-Architect) Integrar `NotificationService.instance.showMealAnalysisCompleted` y `showMealAnalysisFailed` en `AnalysisQueueService`.
- [x] (Backend-Architect) Conectar `scheduleFastingCompleted` y `cancelFastingReminder` en `FastingController`.
- [x] (Backend-Architect) Crear interfaz `IVisionModelProvider` e implementar en `GeminiVisionService` (< 300 LoC) para desacoplamiento ante futuros proveedores.
- [x] (Backend-Architect) Extender `GeminiResilienceHelper` para atrapar cortes de socket, connection resets y OS errors 104/10054.
- [x] (Backend-Architect) Implementar fallback unario inmediato (`generateContent`) en `GeminiVisionService` ante caídas de stream.
- [x] (Backend-Architect) Purgar `justificacion_visual` del schema estructurado `mealAnalysisSchema` en `GeminiResilienceHelper`.
- [x] (Backend-Architect) Crear enum `StorageMode` y métodos en `SecureStorageService` para persistir preferencia de privacidad.
- [x] (Backend-Architect) Adaptar `MealImageStorageResolver` e `ImageProcessingService` para respetar el modo privado sin publicar en galería.
- [x] (Backend-Architect) Crear `AccessibleStorageResolver` para ubicar `/Documents/FoodTracker` de forma segura.
- [x] (Backend-Architect) Crear `ClinicalPdfExportService` e interfaz `IClinicalPdfExportService` (< 300 LoC) con tablas de macronutrientes, micronutrientes, promedios y desglose diario.
- [x] (Backend-Architect) Actualizar `ServiceLocator` registrando `NotificationService` y `ClinicalPdfExportService`.

### 🎨 3. Frontend-UI (UI, Widgets y Dialogs)
- [x] (Frontend-UI) Purgar el contenedor de texto de justificación visual en `FoodItemsListCard`.
- [x] (Frontend-UI) Eliminar el campo y controlador de justificación en `FoodItemEditorDialog`.
- [x] (Frontend-UI) Crear widget Bento `StorageModeCard` (< 300 LoC) e integrarlo en `SettingsScreen`.
- [x] (Frontend-UI) Actualizar `ClinicalExportDialog` con selector de formato (CSV vs PDF), retroalimentación amigable ("Se guardó en /Documents/FoodTracker") y visualización del archivo.
- [x] (Frontend-UI) Completar soporte l10n en `app_es.arb`, `app_en.arb`, `app_localizations.dart`, `app_localizations_es.dart` y `app_localizations_en.dart`.

### 🚀 4. DevOps-Engineer (Android Manifest, Dependencias y Control de Versión)
- [x] (DevOps-Engineer) Actualizar `pubspec.yaml` con `version: 1.4.0+1`, `flutter_local_notifications: ^18.0.1`, `timezone: ^0.9.4`, `pdf: ^3.11.1`.
- [x] (DevOps-Engineer) Actualizar `AppConstants.appVersion = '1.4.0'`.
- [x] (DevOps-Engineer) Configurar permisos (`POST_NOTIFICATIONS`, `SCHEDULE_EXACT_ALARM`, `USE_EXACT_ALARM`, `RECEIVE_BOOT_COMPLETED`) y receivers en `AndroidManifest.xml`.
- [x] (DevOps-Engineer) Documentar la versión `[1.4.0] - 2026-10-08` en `changelog_v1.md`.

### 🛡️ 5. Systems-Auditor (Pruebas Automatizadas y Quality Gate)
- [x] (Systems-Auditor) Crear pruebas unitarias para `StorageMode` en `storage_mode_test.dart`.
- [x] (Systems-Auditor) Crear pruebas unitarias para `NotificationService` en `notification_service_test.dart`.
- [x] (Systems-Auditor) Crear pruebas unitarias para `ClinicalPdfExportService` en `clinical_pdf_export_service_test.dart` verificando formato `%PDF-` y tablas.
- [x] (Systems-Auditor) Crear pruebas de widgets para `StorageModeCard` en `storage_mode_card_test.dart`.
- [x] (Systems-Auditor) Actualizar pruebas de widgets para `FoodItemsListCard` y `ClinicalExportDialog`.
- [x] (Systems-Auditor) Auditar que el 100% de archivos en `lib/` cumplan estrictamente `< 300 LoC`.
- [x] (Systems-Auditor) Emitir veredicto formal `PASS` en `artifacts/audit_reports/audit_report.md`.

---

## 🌟 Iteración v1.3.4: Ventana de 16k Tokens, Thinking Level MEDIUM, Armonización de Micronutrientes y Pacing Fluido en Dashboard

### 🧭 1. Project-Planner (Master Tech Lead & Orquestador)
- [x] (Project-Planner) Estructurar la arquitectura de la ventana de contexto a 16k tokens (`maxOutputTokens: 16384`) para eliminar truncamiento de pensamiento y JSON.
- [x] (Project-Planner) Diseñar la política de Thinking Level `MEDIUM` en Gemini 3.8 Flash y Pro, con exclusión terminante en variantes Lite para prevenir `HTTP 400 INVALID_ARGUMENT`.
- [x] (Project-Planner) Armonizar el pipeline de micronutrientes (`fibra_g`, `sodio_mg`, `azucar_g`) preservando todas las reglas clínicas y de cubicaje volumétrico.
- [x] (Project-Planner) Diseñar el pacing dinámico y fluido en memoria en `AnalysisQueueService` a 60 FPS sin saturación ni escrituras repetitivas a SQLite.
- [x] (Project-Planner) Actualizar artefactos de planeación y arquitectura (`implementation_plan.md`, `task.md`, `architecture.md`, `abstractions.md`, `api_spec.md`, `changelog_v1.md`, `audit_report.md`).

### 🗄️ 2. Backend-Architect (Servicios de Visión, Resiliencia y Modelos)
- [x] (Backend-Architect) Configurar `maxOutputTokens: 16384` en `GeminiVisionService` y en los modelos fallback de `GeminiVisionFilter`.
- [x] (Backend-Architect) Configurar `defaultThinkingLevel: 'MEDIUM'` y `resolveThinkingLevel` en `GeminiModelService` y `GeminiVisionService`.
- [x] (Backend-Architect) Implementar `buildCallConfig` con inyección de `thinking_level` y `thinking_config: {'thinking_level': level}` en Gemini 3 / Pro, y omisión estricta en modelos Lite.
- [x] (Backend-Architect) Armonizar `fibra_g`, `sodio_mg` y `azucar_g` en los pasos 4 y 5 de `baseSystemInstruction` y en el Few-Shot de `GeminiResilienceHelper`.
- [x] (Backend-Architect) Preservar al 100% todas las reglas obligatorias de cubicaje clínico y de grasa oculta (`Puño cerrado`, `Palma de la mano`, `Pulgar`, `Dos manos ahuecadas`, `Conversión cocido vs crudo`, `Regla de Grasa Oculta en Comida Casera`, `5g y 10g adicionales de grasa`, etc.).
- [x] (Backend-Architect) Integrar temporizador de pacing fluido en memoria en `AnalysisQueueService._processTask` (0.45 a 0.90 con `MealAnalysisPacing.nextProgress(task.progress)` sin escrituras SQLite en ticks).
- [x] (Backend-Architect) Garantizar estricto cumplimiento modular `< 300 LoC` en todos los archivos modificados.

### 🎨 3. Frontend-UI (Dashboard y Pacing Reactivo)
- [x] (Frontend-UI) Conectar `AnalysisProgressBanner` con `MealAnalysisPacing.getStageMessage(task.progress, AppLocalizations.of(context)!)` para resolución reactiva de mensajes de etapa.
- [x] (Frontend-UI) Asegurar fallback elegante a `task.stage` cuando el árbol de widgets no disponga de `AppLocalizations`.
- [x] (Frontend-UI) Garantizar estricto cumplimiento modular `< 300 LoC` en `AnalysisProgressBanner` (271 LoC).

### 🚀 4. DevOps-Engineer (Versionado y Control de Calidad)
- [x] (DevOps-Engineer) Incrementar versión a `1.3.4+1` en `pubspec.yaml` y `AppConstants.appVersion = '1.3.4'`.
- [x] (DevOps-Engineer) Documentar la versión `[1.3.4] - 2026-10-08` en `changelog_v1.md`.
- [x] (DevOps-Engineer) Respetar la regla de no ejecutar git push prematuro antes de la verificación del Quality Gate.

### 🛡️ 5. Systems-Auditor (Pruebas Automatizadas y Quality Gate)
- [x] (Systems-Auditor) Crear y actualizar pruebas unitarias en `gemini_model_service_test.dart` para thinking level MEDIUM y exclusión en Lite.
- [x] (Systems-Auditor) Crear pruebas en `gemini_vision_service_test.dart` para `defaultThinkingLevel` y resolución de niveles.
- [x] (Systems-Auditor) Crear pruebas en `analysis_queue_service_test.dart` para avance suave de pacing de 0.45 a 0.90 sin saltos.
- [x] (Systems-Auditor) Crear pruebas en `analysis_progress_banner_test.dart` para resolución dinámica de etapas con `AppLocalizations`.
- [x] (Systems-Auditor) Auditar que el 100% de archivos en `lib/` tengan estrictamente < 300 LoC.
- [x] (Systems-Auditor) Emitir veredicto formal `PASS` en `artifacts/audit_reports/audit_report.md`.

---

## 🌟 Iteración v1.1.0: Generación Omnicanal de Precisión Visual, Volumétrica y Nutricional

### 🧭 1. Project-Planner (Master Tech Lead & Orquestador)
- [x] (Project-Planner) Analizar y consolidar las 16 especificaciones del usuario en `artifacts/planning/implementation_plan.md`.
- [x] (Project-Planner) Definir la propuesta de versión canónica `v1.1.0` (y alternativa de producto `v2.0.0`) basada en SemVer y migración de SQLite a `v3`.
- [x] (Project-Planner) Despachar subagentes especializados (`Backend-Architect`, `Frontend-UI`, `Systems-Auditor`, `DevOps-Engineer`) por fases.
- [x] (Project-Planner) Actualizar `artifacts/architecture/architecture.md`, `abstractions.md` y compilar el diagrama HTML interactivo con `Archify`.
- [x] (Backend-Architect & Frontend-UI) **Búsqueda en Vivo de Alimentos por API (USDA & Open Food Facts Search):**
  - Implementar búsqueda textual en `OpenFoodFactsService` y unificar en `OnlineFoodSearchService` con auto-escalado proporcional por gramos.
  - Integrar dropdown reactivo con debounce (~350ms) en `FoodItemEditorDialog` y `QuickMealDialog` para rellenar macros oficiales de internet en 1 toque.

### 🗄️ 2. Backend-Architect (Datos, Migración v3, Servicios e IA)
- [x] (Backend-Architect) **Migración SQLite v3 (`DatabaseSchema` & `DatabaseConnectionFactory`):**
  - Incrementar base de datos a `version: 3`.
  - Añadir columnas `fiber REAL NOT NULL DEFAULT 0.0`, `sodium REAL NOT NULL DEFAULT 0.0`, `sugar REAL NOT NULL DEFAULT 0.0` a `meals` y `meal_items`.
  - Crear tabla `calibrated_dishware` (id, name, diameter_cm, depth_cm, shape, is_default, created_at) e índices.
  - Crear tabla `meal_templates` (id, name, meal_type, calories, protein, carbs, fat, fiber, sodium, sugar, items_json, created_at).
  - Crear tabla `fasting_logs` (id, start_time, target_hours, end_time, is_active, notes).
  - Extender `pantry_items` con campos de porción (`serving_size`, `serving_unit`), micronutrientes y palabras clave de coincidencia (`match_keywords`).
- [x] (Backend-Architect) **DAOs Especializados y Contratos (< 300 LoC):**
  - Crear `DishwareDao` y su interfaz `IDishwareDao`.
  - Crear `MealTemplateDao` y su interfaz `IMealTemplateDao`.
  - Crear `FastingDao` y su interfaz `IFastingDao`.
  - Registrar interfaces y fábricas en `lib/core/di/service_locator.dart`.
- [x] (Backend-Architect) **Modelos de Dominio:**
  - Extender `FoodItem` y `Meal` para soportar `fiber`, `sodium` y `sugar`, actualizando serializadores JSON y `recalculateFromItems`.
  - Crear modelo `CalibratedDishware`, `MealTemplate` y `FastingLog`.
- [x] (Backend-Architect) **Resiliencia de Gemini API y Backoff:**
  - Implementar reintentos con backoff exponencial y jitter (hasta 3 intentos) ante errores 429/500/503 en `GeminiVisionService`.
  - Cascada de conmutación a modelo secundario (`gemini-2.5-flash` $\rightarrow$ `gemini-1.5-flash`).
- [x] (Backend-Architect) **Flujo de Cola y Preservación de Fotos (`AnalysisQueueService`):**
  - Encolar tarea en el paso 0 (`progress: 0.05`, `stage: 'Optimizando foto...'`) antes de ejecutar compresión e isolate, disparando `notifyListeners()` de inmediato.
  - Garantizar preservación inmutable del archivo físico en disco ante fallos de IA, dejando la tarea en `failed` sin borrar la foto y permitiendo reintento o guardado manual.
- [x] (Backend-Architect) **Estimador Inteligente Local Zero-Tokens (`OfflineFoodEstimatorService`):**
  - Implementar catálogo offline embebido de alimentos base normalizados por 100g con búsqueda por tokens.
  - Exponer método `estimateNutrients(String foodName, double grams)` con retorno determinista en milisegundos sin consumir tokens.
- [x] (Backend-Architect) **Escáner OCR de Etiquetas y Despensa (`NutritionLabelScannerService`):**
  - Diseñar prompt estructurado para analizar fotos de tablas nutricionales y poblar `PantryItem`.
  - Inyectar contexto de despensa activa del usuario en el prompt de `GeminiVisionService`.
- [x] (Backend-Architect) **Inyección de Escala Métrica de Vajilla:**
  - Inyectar el diámetro del plato calibrado por defecto en el prompt del sistema de Gemini Vision para cubicaje volumétrico con escala métrica real.
- [x] (Backend-Architect) **Re-análisis Interactivo con Sustitución y Detección Multi-Plato:**
  - Actualizar `reanalyzeMealWithAi` para aceptar sustituciones diferenciales de ingredientes y segmentación espacial multi-plato (plato fuerte, ensalada, bebida).
- [x] (Backend-Architect) **Servicios de Exportación Clínica:**
  - [x] Crear `ClinicalExcelExportService` (< 300 LoC) para exportar historial tabular a Excel/CSV con estándar RFC 4180 y UTF-8 BOM.
- [x] (Backend-Architect) **Multimodalidad (Voz y Video):**
  - Implementar método `analyzeSpeechMeal(Uint8List audioBytes)` en `GeminiVisionService`.
  - Implementar método `analyzeVideoFramesMeal(List<Uint8List> frameBytesList)` para muestreo multi-ángulo tridimensional.

### 🎨 3. Frontend-UI (Diseño, Ergonomía y Pantallas < 300 LoC)
- [x] (Frontend-UI) **Anillo de Carga Inmediato en Dashboard:**
  - Actualizar `DashboardScreen` para que `AnalysisProgressBanner` y `VeLoadingRing` reflejen instantáneamente la etapa de optimización desde el segundo 0 al tomar la foto.
  - En caso de error de análisis, mostrar en el banner los dos botones de acción: `[Reintentar con IA]` y `[Editar manualmente]` con la foto intacta.
- [x] (Frontend-UI) **Estimador en Tiempo Real en `FoodItemEditorDialog`:**
  - Conectar el campo de texto de nombre de ingrediente y peso con `OfflineFoodEstimatorService` para autocompletar macros en tiempo real sin congelar la UI.
- [x] (Frontend-UI) **Pantalla de Despensa y Marcas (`PantryScreen`):**
  - Lista de productos del usuario, filtros por categoría y botón de escaneo de etiqueta nutricional con cámara.
- [x] (Frontend-UI) **Configuración de Calibración de Vajilla (`DishwareSettingsScreen`):**
  - Tarjeta en Perfil/Ajustes para registrar platos y especificar su diámetro en cm.
- [x] (Frontend-UI) **Desglose Visual de Micronutrientes:**
  - Actualizar `MealDetailScreen` para mostrar chips de Fibra, Sodio y Azúcar.
- [x] (Frontend-UI) **Temporizador de Ayuno Intermitente (`FastingWindowBentoCard`):**
  - Tarjeta Bento en el Dashboard con horas de ayuno transcurridas, objetivo configurable y anillo de progreso.
- [x] (Frontend-UI) **Selector Dinámico de Idioma en Ajustes:**
  - Selector interactivo Español / Inglés en `SettingsScreen` conectado a `SettingsController.setLocale()`.
- [x] (Frontend-UI) **Resumen Semanal (`WeeklyDigestCard`):**
  - Tarjeta en `MetricsScreen` con promedios semanales de calorías, adherencia de macros y balance acumulado.
- [x] (Frontend-UI) **Diálogo de Exportación Clínica:**
  - Modal en `MetricsScreen` para seleccionar rango de fechas y descargar reporte en PDF o Excel.
- [x] (Frontend-UI) **Dictado por Voz y Video en Dashboard:**
  - Botón de micrófono en el Dashboard para grabación de audio natural.
  - Opción de video panning en el selector de captura de comida.
- [x] (Frontend-UI) **Widgets Nativos de Android (2x2 y 4x2 en Modo Claro y Oscuro):**
  - Diseñar layouts Android XML para Widget Compacto 2x2 (`res/layout/food_tracker_widget_compact.xml` con anillo y calorías).
  - Diseñar layout para Widget Extendido 4x2 (`res/layout/food_tracker_widget_wide.xml` con anillo de calorías, columnas de macros y botones de acción rápida).
  - Definir recursos de color y contraste en `res/values/colors.xml` (modo claro) y `res/values-night/colors.xml` (modo oscuro zinc).
  - Configurar metadatos XML de AppWidgetProvider (`res/xml/food_tracker_widget_compact_info.xml` y `res/xml/food_tracker_widget_wide_info.xml`).
  - Registrar receivers en `android/app/src/main/AndroidManifest.xml`.
  - Crear e integrar `HomeWidgetService` (`lib/services/home_widget_service.dart` < 300 LoC) conectando `home_widget` con `MealController` y `SettingsController`.
  - Soportar deep links interactivos (`foodtracker://scan_food` y `foodtracker://scan_barcode`) para abrir la cámara o el escáner de barras directamente desde el widget en 1 toque.
- [x] (Frontend-UI) **Diccionarios Bilingües (`app_es.arb` y `app_en.arb`):**
  - Traducir y registrar la totalidad de las nuevas cadenas de texto de las funcionalidades y widgets.

### 🧪 4. Systems-Auditor (Auditoría, Cobertura y Quality Gate)
- [x] (Systems-Auditor) Crear pruebas unitarias para `OfflineFoodEstimatorService`, `DishwareDao`, `FastingDao`, `MealTemplateDao`.
- [x] (Systems-Auditor) Crear pruebas de migración de base de datos (`onUpgrade` de versión 2 a 3) verificando que no se pierdan datos existentes y ejecución idempotente.
- [x] (Systems-Auditor) Crear pruebas de resiliencia y reintento en `GeminiVisionService` simulando fallos 429 y 503.
- [x] (Systems-Auditor) Crear pruebas de widget para `FastingWindowBentoCard`, `WeeklyDigestCard` y `PantryScreen`.
- [x] (Systems-Auditor) Auditar cumplimiento estricto del límite modular: 100% de los archivos nuevos y modificados por debajo de 300 LoC.
- [x] (Systems-Auditor) Verificar que todas las suites de prueba pasen al 100% con 0 errores de linter y emitir reporte de Quality Gate `veredicto: PASS` en `artifacts/audit_reports/audit_report.md`.

### 🚀 5. DevOps-Engineer (CI/CD, Versioning & Release v1.1.0)
- [x] (DevOps-Engineer) Incrementar versión en `pubspec.yaml` a `1.1.0+1`.
- [x] (DevOps-Engineer) Documentar todos los cambios y nuevas capacidades en `artifacts/planning/changelog_v1.md` bajo `[1.1.0] - 2026-10-04`.
- [x] (DevOps-Engineer) Compilar y empaquetar APK release firmado `Victor-Engineer-Food-Tracker-Android.apk`.
- [x] (DevOps-Engineer) Publicar el release oficial `v1.1.0` en GitHub Actions y GitHub Releases.

---

## 🌟 Iteración v1.1.1: Modernización de Dependencias, Higiene de Compilador y Estabilidad Criptográfica
- [x] (DevOps-Engineer) Incrementar versión en `pubspec.yaml` a `1.1.1+1`.
- [x] (DevOps-Engineer) Modernizar dependencias mayores (`flutter_secure_storage: ^11.2.0`, `get_it: ^9.0.0`, `home_widget: '>=0.9.0 <0.10.0'`, `sqflite: ^2.4.4`, `sqlite3_flutter_libs: ^0.5.42`, `google_fonts: ^9.0.0`, `flutter_lints: ^5.0.0`).
- [x] (DevOps-Engineer) Purgar paquete redundante `mobile_scanner: ^5.2.3` y directiva deprecada `synthetic-package: false` en `l10n.yaml`.
- [x] (DevOps-Engineer) Migrar `SecureStorageService` a `AndroidOptions(resetOnError: true)`.
- [x] (DevOps-Engineer) Alinear 8 suites de prueba con `FakeFlutterSecureStorage` actualizando parámetros a `AppleOptions`.
- [x] (DevOps-Engineer) Configurar scripts de Gradle para resolver compatibilidad con Java 17 y Android SDK 34 (`sqflite_android`, `androidx.work:2.9.1`).
- [x] (DevOps-Engineer) Compilar, firmar y publicar APK oficial `v1.1.1` (`Victor-Engineer-Food-Tracker-Android.apk`) en GitHub Releases.

## 🌟 Iteración v1.2.0: Motor de Recomendaciones Nutricionales, Exportación Física e Higiene Android 16
- [x] (Backend-Architect) Diseñar e implementar `NutritionalRecommendationService` con análisis de 7, 15 y 30 días, cálculo de deltas de macros vs metas, diagnósticos de grasa/proteína, sustituciones inteligentes y sugerencias de platos.
- [x] (Backend-Architect) Diseñar e implementar `getWhatShouldIEatToday` para calcular presupuesto calórico y de macronutrientes restante hoy, consejo dietético dinámico y lista de platos sugeridos.
- [x] (Backend-Architect) Diseñar e implementar en `BackupService` exportación física a archivo `.json` (`exportToJsonFile`), guardado en carpeta pública Downloads/Documentos, listado de respaldos (`listAvailableBackups`), e inspección de contenido (`inspectBackupFile`).
- [x] (Backend-Architect) Registrar `INutritionalRecommendationService` en `service_locator.dart`.
- [x] (Frontend-UI) Implementar bottom sheet interactivo `WhatToEatSheet` con desglose visual de macros restantes, consejos de balance y botón de registro directo en 1 toque.
- [x] (Frontend-UI) Implementar tarjeta bento `RecommendationDiagnosticCard` con selector de período (7/15/30 días), comparativas de macros y paneles de sugerencias.
- [x] (Frontend-UI) Implementar banner `WhatToEatBannerCard` e integrarlo en `DashboardScreen`.
- [x] (Frontend-UI) Implementar diálogo modal `JsonFilePickerDialog` para navegación y selección de archivos físicos `.json` con vista previa de entidades a restaurar.
- [x] (Frontend-UI) Actualizar `BackupCard` en `SettingsScreen` para enlazar exportación física y apertura del explorador de respaldos.
- [x] (Systems-Auditor) Crear pruebas unitarias completas para `NutritionalRecommendationService` y `BackupService` físico.
- [x] (Systems-Auditor) Crear pruebas de widgets para `WhatToEatSheet` y componentes de recomendación.
- [x] (Systems-Auditor) Auditar que el 100% de los archivos nuevos y modificados cumplan con < 300 LoC.
- [x] (DevOps-Engineer) Consolidar e implementar canónicamente `applicationId: com.victorengineer.foodtracker` y `namespace` unificado conforme a la directiva del usuario.
- [x] (DevOps-Engineer) Configurar `useLegacyPackaging = false` en Gradle (removiendo `extractNativeLibs` explícito de `AndroidManifest.xml` para cumplimiento estricto con AGP y páginas de 16 KB en Android 16).
- [x] (DevOps-Engineer) Incorporar timeouts de arranque en servicios en `main.dart` y `HomeWidgetService` para prevenir ANR.
- [x] (DevOps-Engineer) Incrementar versión en `pubspec.yaml` a `1.2.1+1` y registrar cambios en `artifacts/planning/changelog_v1.md`.

---

## 🌟 Iteración v1.2.1: Erradicación de Doble Ícono y Arranque Resiliente en Android 16
- [x] (DevOps-Engineer) Incrementar versión en `pubspec.yaml` a `1.2.1+1`.
- [x] (DevOps-Engineer) Eliminar bloque `<activity-alias>` en `android/app/src/main/AndroidManifest.xml` y fijar actividad principal en `.MainActivity`.
- [x] (DevOps-Engineer) Purgar archivo huérfano de Kotlin en `android/app/src/main/kotlin/com/example/food_tracker/MainActivity.kt`.
- [x] (DevOps-Engineer) Desacoplar inicializaciones asíncronas de `runApp()` en `lib/main.dart` para arranque inmediato en frame 0 sin ANR en Android 16.
- [x] (Reviewer & QA) Erradicar bypass de `FLUTTER_TEST` en `lib/main.dart`, implementar `_FakeSecureStorage` y `databaseFactoryFfiNoIsolate` en `nutri_tracker_app_test.dart`.
- [x] (Reviewer & QA) Sincronizar ciclo de vida de finalización de onboarding con callback `onCompleted` en `OnboardingScreen` y `NutriTrackerApp`.
- [x] (Reviewer & QA) Incorporar `AnimatedSwitcher` en `NutriTrackerApp` para transición suave sin parpadeo visual en frame 0.
- [x] (Reviewer & QA R2) Erradicar bypass remanente de `FLUTTER_TEST` en `lib/services/home_widget_service.dart` implementando detección limpia de plataforma `isPlatformSupported` y salvaguarda try-catch en suscripción de eventos.
- [x] (Reviewer & QA R2) Incorporar defensas contra deadlocks del hardware Keystore en Android 16 con timeout unificado de 2 segundos en `SecureStorageService._safeRead`, `_safeWrite` y `_safeDelete`.
- [x] (Reviewer & QA R2) Aislar y paralelizar la inicialización de `MealController.init()` para prevenir congelamientos en cascada si Keystore o SQLite demoran en startup.
- [x] (Reviewer & QA R2) Alinear permisos multimedia en `AndroidManifest.xml` agregando `android:maxSdkVersion="32"` a `READ_EXTERNAL_STORAGE`.
- [x] (Reviewer & QA R2) Añadir pruebas unitarias de timeouts y resiliencia ante Keystore hang en `secure_storage_service_test.dart` y seguridad multiplataforma en `home_widget_service_test.dart`.
- [x] (Reviewer & QA R3) Implementar verificación de contingencia contra SQLite en `NutriTrackerApp._checkOnboardingInBackground()` para evitar expulsión de usuarios ante demoras de Keystore.
- [x] (Reviewer & QA R3) Incorporar timeouts de 2s y actualización concurrente en `HomeWidgetService.saveSummaryData` y `updateWidgets`, purgando handlers en `dispose()`.
- [x] (Reviewer & QA R3) Reemplazar aserción pasiva en `home_widget_service_test.dart` con verificación activa de recepción de deep links y filtrado de esquemas externos.
- [x] (Reviewer & QA R3) Añadir prueba de integración en `nutri_tracker_app_test.dart` validando retención en `DashboardScreen` cuando SecureStorage está vacío pero el perfil existe en SQLite.
- [x] (DevOps-Engineer) Documentar versión en `artifacts/planning/changelog_v1.md` bajo `[1.2.1] - 2026-10-04`.
- [x] (DevOps-Engineer) Publicar release `v1.2.1` en GitHub Actions y GitHub Releases.

---

## 🌟 Iteración v1.2.4: Selector Nativo de Respaldos, Normalización Resiliente, Ergonomía de Dashboard y Gramaje de Despensa

### 🧭 1. Project-Planner (Master Tech Lead & Orquestador)
- [x] (Project-Planner) Conducir Survey Técnico con 3 Exploradores en paralelo (Backend, Frontend, Despensa).
- [x] (Project-Planner) Definir arquitectura y desglosar tareas atómicas en `artifacts/planning/task.md`, `implementation_plan.md`, `abstractions.md` y `api_spec.md`.
- [x] (Project-Planner) Despachar y supervisar subagentes especializados (`Backend-Architect`, `Frontend-UI`, `Systems-Auditor`, `DevOps-Engineer`).

### 🗄️ 2. Backend-Architect (Datos, Normalización Resiliente, Isolate, Batch y Gramajes)
- [x] (Backend-Architect) **Dependencias y Versión:**
  - Incrementar versión en `pubspec.yaml` a `1.2.4+1`.
  - Añadir dependencia `file_picker: ^8.1.7` en `pubspec.yaml`.
- [x] (Backend-Architect) **Normalizador Adaptativo de Respaldos (`BackupNormalizer`):**
  - Crear `lib/services/backup_normalizer.dart` (< 250 LoC) con soporte completo para esquemas legados (v1.0.4 y anteriores).
  - Traducir claves legadas en español y formatos directos: `comidas` $\rightarrow$ `meals`, `despensa` $\rightarrow$ `pantry_items`, `perfil` $\rightarrow$ `user_profile`, `pesos` $\rightarrow$ `weight_logs`, array crudo `[...]` $\rightarrow$ `{"meals": [...]}`.
  - Implementar ejecución en isolate secundario con `Isolate.run` para decodificación y parseo JSON sin bloqueo de UI.
- [x] (Backend-Architect) **Persistencia Transaccional por Lotes en SQLite:**
  - Actualizar `BackupService` (`lib/services/backup_service.dart` < 250 LoC) para ejecutar inserciones masivas mediante `txn.batch()` y `batch.commit(noResult: true)` garantizando 60 FPS durante importaciones grandes.
- [x] (Backend-Architect) **Esquema SQLite v4 y Modelo de Despensa:**
  - Incrementar versión de base de datos a `4` en `DatabaseConnectionFactory.dart`.
  - Agregar columna `package_weight REAL` en `createPantryTable` y migración `_safeAddColumn(db, 'pantry_items', 'package_weight REAL')` en `DatabaseSchema.dart`.
  - Actualizar `PantryItem` (`lib/models/pantry_item.dart`): añadir campo inmutable `packageWeight`, serialización JSON/SQLite tolerante a nulos, y método `toScaledFoodItem({required double gramsConsumed})` para escalado proporcional de calorías y macronutrientes.
- [x] (Backend-Architect) **Pruebas Automatizadas Backend:**
  - Crear `test/services/backup_normalizer_test.dart` validando traducción de claves legadas, arrays crudos, isolate y tolerancia a fallos.
  - Crear `test/models/pantry_item_portion_scaling_test.dart` verificando escalado matemático y migración de esquema v4.

### 🎨 3. Frontend-UI (Ergonomía Visual, Modales, Bento Fasting y Despensa)
- [x] (Frontend-UI) **Selector Nativo de Respaldos JSON (R1 UI):**
  - Modificar `JsonFilePickerDialog` (`lib/widgets/settings/json_file_picker_dialog.dart` < 250 LoC) reemplazando la entrada de texto manual por un botón prominente de 1 toque que invoca `FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json'])`.
- [x] (Frontend-UI) **Reubicación y Rediseño de "¿Qué Debería Comer Hoy?" (R2 UI):**
  - Retirar la tarjeta fija `WhatToEatBannerCard` del scroll principal en `lib/screens/dashboard_screen.dart:250`.
  - Reubicar la acción como opción destacada dentro de `lib/widgets/dashboard/dashboard_fab_menu.dart` (manteniendo < 300 LoC).
  - Rediseñar `WhatToEatSheet` (`lib/widgets/recommendations/what_to_eat_sheet.dart`): envolver en `SafeArea`, barra superior con `IconButton(icon: Icon(Icons.close))`, restricciones de altura (`maxHeight: 0.85`) y scroll fluido.
- [x] (Frontend-UI) **Tarjeta Bento Colapsable de Ayuno Intermitente (R3 UI):**
  - Refactorizar `FastingWindowBentoCard` (`lib/widgets/dashboard/fasting_window_bento_card.dart` < 280 LoC) para mostrar formato Bento compacto (~44px) por defecto cuando está inactivo, expandiéndose con animación al estar en ayuno o al tocarlo.
- [x] (Frontend-UI) **Corrección de Diálogo de Recomendaciones y Métricas (R3 UI):**
  - Corregir solapamiento de textos en `RecommendationDiagnosticCard` / diálogo asegurando scroll independiente sobre el botón de cierre.
  - Corregir `WeeklyDigestCard` (`lib/widgets/metrics/weekly_digest_card.dart`): envolver badge en `Flexible`/`Expanded` para eliminar desbordamiento horizontal de "1/7 días con registro" en anchos reducidos.
  - Corregir `MetricsScreen` (`lib/screens/metrics_screen.dart`): aplicar `IntrinsicHeight` en fila calórica/racha para evitar recorte sobre tarjeta de macronutrientes.
- [x] (Frontend-UI) **Editor de Despensa y Registro con Escalado Automático (R4 UI):**
  - Extraer y construir `PantryItemEditorDialog` (`lib/widgets/pantry/pantry_item_editor_dialog.dart` < 200 LoC) con campos para porción de referencia (ej. 100g) y peso neto de empaque (ej. 500g).
  - Implementar `PantryConsumptionDialog` (`lib/widgets/pantry/pantry_consumption_dialog.dart` < 200 LoC) para registrar alimentos de despensa a comidas con previsualización reactiva de macros escalados según los gramos consumidos.
  - Conectar autocompletado en `FoodItemEditorDialog`.
- [x] (Frontend-UI / Android) **Corrección de InflateException en Widget Nativo 4x2:**
  - Reemplazar etiquetas prohibidas `<View>` en `RemoteViews` (líneas 96, 129 y 197) por `<FrameLayout>` en `android/app/src/main/res/layout/food_tracker_widget_wide.xml` y `lib/assets/android_widgets/food_tracker_widget_wide.xml`.
- [x] (Frontend-UI) **Pruebas de Widgets Frontend:**
  - Crear pruebas de widgets para `JsonFilePickerDialog`, `WhatToEatSheet`, `FastingWindowBentoCard` y `WeeklyDigestCard`.

### 🛡️ 4. Systems-Auditor (Auditoría de Calidad, Integridad y Modularidad)
- [x] (Systems-Auditor) Ejecutar `flutter analyze` garantizando 0 errores y 0 advertencias.
- [x] (Systems-Auditor) Ejecutar 100% de la suite de pruebas unitarias y de widgets (`flutter test`).
- [x] (Systems-Auditor) Auditar estricto cumplimiento modular: todos los archivos creados o modificados deben tener < 300 LoC.
- [x] (Forensic Auditor) Ejecutar auditoría forense de integridad (`teamwork_preview_auditor`) confirmando implementaciones reales sin hardcoding ni fachadas.
- [x] (Systems-Auditor) Emitir `artifacts/audit_reports/audit_report.md` con veredicto `PASS`.

### 🚀 5. DevOps-Engineer (Empaquetado y Certificación de Release)
- [x] (DevOps-Engineer) Verificar sincronización de versión `1.2.4+1` en `pubspec.yaml` y Gradle.
- [x] (DevOps-Engineer) Redactar y formalizar la sección `## [1.2.4] - 2026-10-04` en `artifacts/planning/changelog_v1.md`.
- [x] (DevOps-Engineer) Certificar Quality Gate para cierre formal de la iteración.

---

## 🌟 Iteración v1.2.5: Auto-Reparación Resiliente de Respaldos Truncados, Rediseño Ergonómico de Ayuno Bento y Depuración de Raíz

### 🗄️ 1. Backend-Architect (Resiliencia y Auto-Reparación de Respaldos)
- [x] (Backend-Architect) **Auto-Reparación de JSON Truncado (`BackupNormalizer`):**
  - Implementar `_tryRepairTruncatedJson` en `lib/services/backup_normalizer.dart` (< 300 LoC).
  - Cierre automático de strings incompletos (`Unterminated string`), recorte de separadores huérfanos y cierre LIFO de llaves/corchetes `{`, `[`.
  - Crear suite `test/services/backup_normalizer_test.dart` validando recuperación de JSON cortado abruptamente.
  - Generar copia de seguridad reparada en `Downloads/food_tracker_backup_restaurado.json` con las 11 comidas, perfil y pesos intactos.

### 🎨 2. Frontend-UI (Rediseño y Alineación Ergonómica de Ayuno Intermitente)
- [x] (Frontend-UI) **Alineación de Tarjeta Bento de Ayuno (`FastingWindowBentoCard`):**
  - Refactorizar `lib/widgets/dashboard/fasting_window_bento_card.dart` (< 300 LoC, 281 LoC).
  - Estado colapsado: diseño en `Row` con `Expanded` de 2 líneas de texto y botón pill `Iniciar v` a la derecha sin superposición.
  - Estado expandido: cabecera superior con botón `Colapsar ^` alineado a la derecha, cuerpo principal con anillo 52px y botón centrado verticalmente.

### 🛡️ 3. Systems-Auditor (Quality Gate & LoC Audit)
- [x] (Systems-Auditor) Corregir teardown de timer en `test/widgets/fasting_window_bento_card_test.dart`.
- [x] (Systems-Auditor) Auditar cumplimiento estricto del límite modular: 100% de los archivos < 300 LoC.
- [x] (Systems-Auditor) Verificar que la suite de pruebas (469 tests) pase al 100% con 0 fallos y linter limpio en CI.
- [x] (Systems-Auditor) Ratificar `veredicto: PASS` en `artifacts/audit_reports/audit_report.md`.

### 🚀 4. DevOps-Engineer (Depuración de Raíz, Versionado & Release v1.2.5)
- [x] (DevOps-Engineer) Incrementar versión en `pubspec.yaml` a `1.2.5+1`.
- [x] (DevOps-Engineer) Depurar archivos obsoletos, imágenes de captura y respaldos de la raíz del proyecto.
- [x] (DevOps-Engineer) Documentar la versión en `artifacts/planning/changelog_v1.md` bajo `[1.2.5] - 2026-10-04`.
- [x] (DevOps-Engineer) Compilar y publicar release oficial `v1.2.5` en GitHub Releases.

---

## 🌟 Iteración v1.3.0: Auto-Actualizador In-App Sincronizado con GitHub, Microinteracciones Hápticas/Elásticas y Refinamiento Visual ADB

### 🧭 1. Project-Planner (Master Tech Lead & Orquestador)
- [x] (Project-Planner) Auditar la aplicación en vivo en dispositivo físico Android mediante Android CLI y capturas de pantalla ADB.
- [x] (Project-Planner) Consolidar requerimientos de auto-actualización in-app sincronizada con GitHub Releases en `prompt_draft.md`.
- [x] (Project-Planner) Definir catálogo de microinteracciones (`microinteractions`) y refinamientos visuales de la auditoría.
- [x] (Project-Planner) Despachar subagentes (`Backend-Architect`, `Frontend-UI`, `Systems-Auditor`, `DevOps-Engineer`).
- [x] (Project-Planner) Monitorear el Quality Gate y presentar los entregables finales al usuario.

### 🗄️ 2. Backend-Architect (Servicio de Actualización, Cliente GitHub y MethodChannel)
- [x] (Backend-Architect) Diseñar e implementar `AppUpdateService` (`lib/services/app_update_service.dart` < 250 LoC):
  - Consulta `https://api.github.com/repos/VICTOREB13/App-Food-Tracker/releases/latest`.
  - Parseo de `GitHubReleaseModel` (tag, título, changelog en markdown, asset URL de `Victor-Engineer-Food-Tracker-Android.apk`).
  - Comparador de versiones semánticas (SemVer): `isUpdateAvailable(String currentVersion, String latestTag)`.
  - Descarga progresiva de bytes del APK en directorio temporal/caché con reporte de progreso (`onProgress(double ratio, int bytes, int total)`).
- [x] (Backend-Architect) Implementar `AppInstallerService` (`lib/services/app_installer_service.dart` < 150 LoC):
  - Invocación de MethodChannel `com.victorengineer.foodtracker/app_installer`.
  - Fallback con `url_launcher` hacia la URL web del release si falla la instalación nativa.
- [x] (Backend-Architect / Android) Configurar canal nativo en `MainActivity.kt`:
  - Manejador de método `installApk(filePath: String)` que despacha `Intent.ACTION_VIEW` con `FileProvider` y `FLAG_GRANT_READ_URI_PERMISSION`.
  - Agregar permiso `REQUEST_INSTALL_PACKAGES` y `FileProvider` en `AndroidManifest.xml` y `res/xml/file_paths.xml`.
- [x] (Backend-Architect) Registrar `IAppUpdateService` en `service_locator.dart`.
- [x] (Backend-Architect) Crear suite unitaria `test/services/app_update_service_test.dart`.

### 🎨 3. Frontend-UI (Diálogo de Actualización, Ajustes, Microinteracciones y Polish Visual)
- [x] (Frontend-UI) Diseñar diálogo modal de actualización `InAppUpdateDialog` (`lib/widgets/settings/in_app_update_dialog.dart` < 250 LoC):
  - Visualización de nueva versión, badge de release, notas en markdown, botón "Actualizar Ahora" con barra de progreso reactiva y botón "Ver en GitHub".
- [x] (Frontend-UI) Integrar verificación no intrusiva de actualización en `DashboardScreen` y tarjeta "Actualizaciones de la Aplicación" en `SettingsScreen`.
- [x] (Frontend-UI) Construir widget reutilizable `VeBounceable` (`lib/widgets/common/ve_bounceable.dart` < 120 LoC):
  - Efecto de rebote elástico táctil (`Transform.scale: 0.96` en toque con `Curves.easeOutBack`).
  - Integrar en FAB `+`, botón `Iniciar` de ayuno y tarjetas de acción del FAB.
- [x] (Frontend-UI) Construir contador numérico animado `VeAnimatedCounter` (`lib/widgets/common/ve_animated_counter.dart` < 120 LoC) e integrarlo en el resumen de calorías y macronutrientes del Dashboard.
- [x] (Frontend-UI) Incorporar feedback háptico (`HapticFeedback.lightImpact()` y `selectionClick()`) en FAB (`+250ml Agua`, `Rápida`), botones de ayuno, y selectores de fecha/período.
- [x] (Frontend-UI) Implementar animación de respiración sutil ("Breathing Glow") en el anillo y badge de ayuno cuando esté activo.
- [x] (Frontend-UI) Corregir detalles visuales de la auditoría ADB:
  - Eliminar flecha `<-` en el Dashboard (`VeAppBar.automaticallyImplyLeading: false`).
  - Ajustar etiqueta y ancho en `PantryItemEditorDialog` para evitar `"Peso n..."`.
  - Reorganizar cabecera en `WeeklyDigestCard` para mostrar `"RESUMEN SEMANAL"` sin elipsis.
  - Ajustar visualización y scroll horizontal de chips en `PantryScreen`.

### 🛡️ 4. Systems-Auditor (Auditoría de Calidad, LoC y Suite Automatizada)
- [x] (Systems-Auditor) Auditar que el 100% de los archivos creados o modificados tengan estrictamente < 300 LoC.
- [x] (Systems-Auditor) Ejecutar `flutter analyze` y asegurar 0 errores y 0 warnings.
- [x] (Systems-Auditor) Ejecutar la suite completa de pruebas unitarias y de widgets (`flutter test`).
- [x] (Systems-Auditor) Actualizar `artifacts/audit_reports/audit_report.md` con veredicto formal `PASS`.

### 🚀 5. DevOps-Engineer (Versionado v1.3.0, Changelog y Release)
- [x] (DevOps-Engineer) Incrementar versión en `pubspec.yaml` a `1.3.0+1`.
- [x] (DevOps-Engineer) Documentar la versión en `artifacts/planning/changelog_v1.md` bajo `[1.3.0] - 2026-10-05`.
- [x] (DevOps-Engineer) Crear y publicar el tag anotado `v1.3.0` en GitHub Actions para compilar el APK oficial.

---

## 🌟 Iteración v1.3.1: Alta Precisión Volumétrica Gemini Vision, Resiliencia de Timeouts, Persistencia Atómica e i18n Nativo

### 🧭 1. Project-Planner (Master Tech Lead & Orquestador)
- [x] (Project-Planner) Diagnosticar causa raíz de pérdida de imagen en cambio de tipo de comida y falta de soporte i18n en inglés.
- [x] (Project-Planner) Formular la estrategia de alta precisión para Gemini Vision (inversión de orden causal y razonamiento físico 3D).
- [x] (Project-Planner) Consolidar requerimientos de timeouts (90s-120s) y UX de progreso en `prompt_draft.md`.
- [x] (Project-Planner) Erradicar de raíz el anti-patrón de condicionales de idioma (`isSpanish`).
- [x] (Project-Planner) Orquestar la delegación a subagentes (`Backend-Architect`, `Frontend-UI`, `Systems-Auditor`, `DevOps-Engineer`).

### 🗄️ 2. Backend-Architect (Precisión de IA, Modelos y Timeouts)
- [x] (Backend-Architect) Reestructurar esquema de respuesta JSON y prompt del sistema en `lib/services/gemini_resilience_helper.dart` para forzar razonamiento causal:
  - Vajilla/plato de referencia métrica.
  - Geometría 3D y volumen ($cm^3$).
  - Densidad física ($g/cm^3$) y estado de cocción.
  - Brillo de grasa/aceites ocultos.
  - Masa derivada en gramos y macronutrientes consecuentes.
- [x] (Backend-Architect) Actualizar catálogo de modelos en `lib/services/gemini_model_service.dart`:
  - Deprecar/desactivar `gemini-2.0-flash`.
  - Establecer `gemini-3.8-flash` como modelo predeterminado y `gemini-3.1-pro` como modo de alta precisión.
  - Configurar soporte de `thinking_budget: 1024`.
- [x] (Backend-Architect) Aumentar timeout en `lib/services/gemini_vision_service.dart` de 35s a 90s (con tolerancia hasta 120s para modelos con pensamiento profundo).
- [x] (Backend-Architect) Actualizar pruebas unitarias en `test/services/` para validar el nuevo esquema y modelos.

### 🎨 3. Frontend-UI (Persistencia Atómica, Pacing de Carga e i18n Completo)
- [x] (Frontend-UI) Corregir persistencia de imagen en cambio de tipo de comida (Bug 1):
  - `MealDetailScreen.onMealTypeChanged`: solo actualizar estado local `_mealType` sin renombrar prematuramente en disco.
  - `meal_detail_actions.dart` (`saveMealEntry`): ejecutar el renombrado atómico en disco sincronizado con la transacción SQLite al guardar.
- [x] (Frontend-UI) Erradicar 100% de condicionales `isSpanish` en todos los widgets y pantallas.
- [x] (Frontend-UI) Añadir todas las claves y traducciones requeridas a `lib/l10n/app_es.arb` y `lib/l10n/app_en.arb`.
- [x] (Frontend-UI) Ejecutar `flutter gen-l10n` y consumir `AppLocalizations.of(context)!` en todas las interfaces.
- [x] (Frontend-UI) Diseñar pacing fluido y realista del anillo de carga en `MealDetailScreen` (fases de 0%-20%, 20%-45%, 45%-70%, 70%-85%, 85%-95%, 100%) sin saltos bruscos ni bloqueos en 88%.
- [x] (Frontend-UI) Garantizar inicialización de `initializeDateFormatting()` para todos los locales en `lib/main.dart`.

### 🛡️ 4. Systems-Auditor (Auditoría de Calidad, LoC y Suite Completa)
- [x] (Systems-Auditor) Auditar que el 100% de los archivos creados o modificados tengan estrictamente < 300 LoC.
- [x] (Systems-Auditor) Ejecutar `flutter analyze` y asegurar 0 errores y 0 warnings.
- [x] (Systems-Auditor) Ejecutar la suite completa de pruebas unitarias y de widgets (`flutter test`).
- [x] (Systems-Auditor) Actualizar `artifacts/audit_reports/audit_report.md` con veredicto formal `PASS`.

### 🚀 5. DevOps-Engineer (Versionado v1.3.1, Changelog y Release)
- [x] (DevOps-Engineer) Incrementar versión en `pubspec.yaml` a `1.3.1+1`.
- [x] (DevOps-Engineer) Documentar la versión en `artifacts/planning/changelog_v1.md` bajo `[1.3.1] - 2026-10-06`.
- [x] (DevOps-Engineer) Crear y publicar el tag anotado `v1.3.1` en GitHub Actions para compilar el APK oficial.

---

## 🌟 Iteración v1.3.2: Resiliencia de Inferencia Gemini Streaming, Descargas Resumibles GitHub HTTP 206 y Pulido de Contraste UI

### 🧭 1. Project-Planner (Master Tech Lead & Orquestador)
- [x] (Project-Planner) Diagnosticar fallos esporádicos en llamadas extensas a Gemini (cierres NAT de operadoras móviles por inactividad durante razonamiento profundo).
- [x] (Project-Planner) Diseñar solución de streaming continuo (`model.generateContentStream`) con acumulación progresiva en buffer y cupo ampliado de salida (`maxOutputTokens: 8192`).
- [x] (Project-Planner) Diseñar soporte para descargas resumibles con `Range: bytes=` y `HTTP 206 Partial Content` para el instalador de actualizaciones GitHub.
- [x] (Project-Planner) Coordinar sincronización de todos los artefactos de arquitectura, especificación de API, tareas y auditoría.

### 🗄️ 2. Backend-Architect (Streaming, Cascada de Respaldo y Descargas Resumibles)
- [x] (Backend-Architect) Migrar `GeminiVisionService` a `model.generateContentStream` acumulando chunks en `StringBuffer` y fijar `maxOutputTokens: 8192`.
- [x] (Backend-Architect) Habilitar `supportsThinking` para modelos `gemini-3` (`gemini-3.8-flash` y `gemini-3.1-pro`) en `GeminiModelService`.
- [x] (Backend-Architect) Actualizar `GeminiResilienceHelper`: fallback a `gemini-2.5-flash`, retardo escalonado `[2s, 5s, 10s]` con jitter y detección ampliada de errores retriables (500, 502, 504, `HttpException`, `HandshakeException`, respuestas vacías).
- [x] (Backend-Architect) Implementar `Range: bytes=$existingBytes-` y manejo de `HTTP 206 Partial Content` en `AppUpdateService.downloadApk` con archivos `.part` y renombrado atómico.
- [x] (Backend-Architect) Crear `lib/core/constants/app_constants.dart` y centralizar `appVersion = '1.3.2'`.

### 🎨 3. Frontend-UI (Pacing, Diálogo de Actualizaciones y Contraste de UI)
- [x] (Frontend-UI) Corregir frontera en `MealAnalysisPacing.getStageMessage` (0.95 mantiene `analysisStageMacros`, $\ge 1.0$ muestra `analysisStageComplete`).
- [x] (Frontend-UI) Sanitizar mensajes de error en `InAppUpdateDialog` eliminando URLs firmadas de AWS/Azure, añadir `SingleChildScrollView` y cancelación de descargas.
- [x] (Frontend-UI) Corregir contraste de `SnackBarAction` en `DashboardScreen` con `AppColors.primaryLight` y configurar `snackBarTheme` en `AppTheme`.
- [x] (Frontend-UI) Añadir claves bilingües `updateAvailable` y `viewUpdateAction` en `AppLocalizations`.
- [x] (Frontend-UI) Desacoplar versiones hardcodeadas `'1.3.0'` en `DashboardScreen` y `AppUpdateCard` usando `AppConstants.appVersion`.

### 🛡️ 4. Systems-Auditor (Pruebas Unitarias, Calidad y Verificación de LoC)
- [x] (Systems-Auditor) Crear y actualizar pruebas unitarias en `gemini_model_service_test.dart`, `gemini_vision_service_test.dart`, `gemini_resilience_helper_test.dart`, `app_update_service_test.dart`, `meal_analysis_pacing_test.dart`, `in_app_update_dialog_test.dart` y `app_update_card_test.dart`.
- [x] (Systems-Auditor) Auditar que el 100% de los archivos creados o modificados tengan estrictamente < 300 LoC.
- [x] (Systems-Auditor) Emitir veredicto formal `PASS` en `artifacts/audit_reports/audit_report.md`.

### 🚀 5. DevOps-Engineer (Versionado v1.3.2 y Changelog)
- [x] (DevOps-Engineer) Incrementar versión en `pubspec.yaml` a `1.3.2+1`.
- [x] (DevOps-Engineer) Documentar la versión en `artifacts/planning/changelog_v1.md` bajo `[1.3.2] - 2026-10-06`.

---

## 🌟 Iteración v1.3.3: Inferencia en Streaming con Razonamiento Desacoplado y Cola Resiliente Multi-Comida

### 🧭 1. Project-Planner (Master Tech Lead & Orquestador)
- [x] (Project-Planner) Diagnosticar la causa raíz del 50%–70% de fallos en producción (deadlock de constrained grammar por 10 campos geométricos y descarte 100% en capa de dominio).
- [x] (Project-Planner) Diseñar la arquitectura de Razonamiento Desacoplado (*Decoupled Chain-of-Thought*) con campo `razonamiento_volumetrico` inicial en texto libre.
- [x] (Project-Planner) Confirmar preservación de Streaming continuo (`model.generateContentStream` acumulando en `StringBuffer`) para neutralizar caídas por timeout de sockets NAT en móviles.
- [x] (Project-Planner) Especificar escala de imagen nativa de 768px (1 tile = 258 tokens vs 1,032 tokens a 1024px) y orden multimodal `TextPart` antes de `DataPart`.
- [x] (Project-Planner) Diseñar la solución a la cola resiliente multi-comida: preservación de tareas fallidas/activas (`visibleTasks`) y tarjetas concurrentes independientes en UI.
- [x] (Project-Planner) Redactar y publicar el plan en `artifacts/planning/implementation_plan.md` y desglosar tareas atómicas en `artifacts/planning/task.md`.

### 🗄️ 2. Backend-Architect (Servicios de Visión, Resiliencia, Modelos y Cola)
- [x] (Backend-Architect) Podar `mealAnalysisSchema` en `GeminiResilienceHelper`: desacoplar deducción causal en `razonamiento_volumetrico` y erradicar 10 campos geométricos en desuso.
- [x] (Backend-Architect) Reformular `baseSystemInstruction` con instrucciones positivas, soporte oficial para comidas unitarias (1 ítem) y bloque Few-Shot representativo.
- [x] (Backend-Architect) Añadir captura de `FormatException` en `GeminiResilienceHelper.isRetriableError` para activar reintento transparente con fallback a `gemini-2.5-flash`.
- [x] (Backend-Architect) Mantener `GeminiVisionService` con streaming continuo acumulando en `StringBuffer`.
- [x] (Backend-Architect) Enviar `TextPart(prompt)` antes de `DataPart('image/jpeg', bytes)` en `GeminiVisionService`.
- [x] (Backend-Architect) Configurar `targetMaxDimension: 768` en `GeminiVisionService._prepareImageBytes` para alineación nativa de tiles (258 tokens).
- [x] (Backend-Architect) Eliminar inyección de `thinking_budget` en `GeminiModelService.buildCallConfig` y `resolveThinkingBudget` para prevenir error `HTTP 400 INVALID_ARGUMENT` en Gemini 3.
- [x] (Backend-Architect) Actualizar `AnalysisQueueService` con `visibleTasks`, persistencia inmediata en SQLite y procesamiento ordenado FIFO.
- [x] (Backend-Architect) Asegurar que el 100% de los archivos modificados cumplan estrictamente `< 300 LoC`.

### 🎨 3. Frontend-UI (Banner de Progreso y Tarjetas Multi-Tarea)
- [x] (Frontend-UI) Actualizar `AnalysisProgressBanner` para renderizar concurrentemente todas las tareas de `visibleTasks` en tarjetas independientes.
- [x] (Frontend-UI) Preservar visibilidad y botones de acción (`[Editar manualmente]`, `[Reintentar]`, `[Abrir plato]`, `[Cerrar]`) ante subida concurrente de múltiples comidas.
- [x] (Frontend-UI) Asegurar que `analysis_progress_banner.dart` cumpla estrictamente `< 300 LoC`.

### 🚀 4. DevOps-Engineer (Versionado y Sincronización de Artefactos)
- [x] (DevOps-Engineer) Actualizar `AppConstants.appVersion = '1.3.3'` en `lib/core/constants/app_constants.dart`.
- [x] (DevOps-Engineer) Incrementar versión en `pubspec.yaml` a `version: 1.3.3+1`.
- [x] (DevOps-Engineer) Actualizar `artifacts/planning/changelog_v1.md` documentando la versión `## [1.3.3] - 2026-10-07`.
- [x] (DevOps-Engineer) Actualizar `artifacts/project_overview.md`, `artifacts/architecture/architecture.md`, `artifacts/architecture/abstractions.md` y `artifacts/architecture/api_spec.md`.
- [x] (DevOps-Engineer) Ejecutar git commit, push a origin main y creación y push del tag `v1.3.3`.

### 🛡️ 5. Systems-Auditor (Pruebas Automatizadas y Quality Gate)
- [x] (Systems-Auditor) Actualizar pruebas en `test/services/gemini_resilience_helper_test.dart` y `test/services/gemini_model_service_test.dart`.
- [x] (Systems-Auditor) Agregar pruebas en `test/services/analysis_queue_service_test.dart` y `test/widgets/analysis_progress_banner_test.dart` para concurrencia multi-tarea.
- [x] (Systems-Auditor) Auditar que el 100% de archivos modificados en `lib/` tengan estrictamente < 300 LoC (0 archivos >= 300).
- [x] (Systems-Auditor) Emitir veredicto formal `PASS` en `artifacts/audit_reports/audit_report.md`.

### 🔬 6. Autovalidación de la IA y Diagnóstico de Fallo en CI Release v1.3.3
- [x] (Backend-Architect) Añadir `porcentaje_certeza` y `margen_error_kcal` al `mealAnalysisSchema` en `GeminiResilienceHelper`, omitiendo "nivel" y "observación".
- [x] (Backend-Architect) Restaurar frases clínicas volumétricas obligatorias en `baseSystemInstruction` para satisfacer suites adversariales.
- [x] (Backend-Architect) Extraer `MealDecomposer` (< 300 LoC) y extender `MealAnalysisResult` con deserialización tolerante a fallos y strings decimales.
- [x] (Backend-Architect) Extender `Meal` con getters `confidencePercentage` y `calorieErrorMargin`, sanitización de markdown fences con `_cleanJson`, e inmutabilidad en `recalculateFromItems`.
- [x] (Frontend-UI) Crear `MealAiValidationChips` con chips semánticos reactivos de certeza (`Icons.verified_outlined`) y margen (`Icons.tune`), integrándolo en `MealDetailScreen`.
- [x] (Systems-Auditor) Corregir aserción de versión dinámica en `test/widgets/app_update_card_test.dart` (`AppConstants.appVersion`).
- [x] (Systems-Auditor) Corregir timeout y thinking para Gemini 3 en `GeminiModelService.supportsThinking` y alinear `test/services/gemini_model_service_test.dart`.
- [x] (Systems-Auditor) Crear suites dedicadas: `meal_ai_validation_chips_test.dart`, `gemini_self_validation_parsing_test.dart`, `meal_self_validation_test.dart`.
- [x] (Systems-Auditor) Verificar que el 100% de los archivos modificados cumplan estrictamente `< 300 LoC`.

---

## 📜 Historial de Iteraciones Previas (Completadas)

### [1.1.0] - Generación Omnicanal de Precisión Visual, Volumétrica y Nutricional
- [x] Todas las tareas completadas y verificadas con 69 suites de prueba (100% PASS).

### [1.0.4] - Inyección de Dependencias, DAOs Modulares, l10n y Result Type
- [x] Todas las tareas completadas y verificadas con 53 suites de prueba (367 tests PASS).

### [1.0.3] - Robustez, Resiliencia, Salvaguarda de Condimentos y Rango SQLite
- [x] Todas las tareas completadas y verificadas en CI/CD.

### [1.0.2] - Desglose Fino de Ingredientes y Cola Asíncrona con Anillo
- [x] Todas las tareas completadas y publicadas en release.
