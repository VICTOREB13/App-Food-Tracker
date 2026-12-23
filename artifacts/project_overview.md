---
title: "Victor Engineer - Food Tracker: Visión General"
tipo: overview
estado: activo
fecha: 2026-12-23
tags: [proyecto, overview, local-first, flutter, sqlite-wal, gemini, nutricion, vision-artificial, bilingue, vsa]
---

# Victor Engineer - Food Tracker

Aplicación móvil y de escritorio **local-first** para registrar comidas y controlar macronutrientes y micronutrientes sin báscula. Está construida en **Flutter** sobre **SQLite en modo WAL** y usa IA multimodal únicamente bajo demanda explícita. Versión vigente: **v1.8.2**.

## Alcance

El producto cubre el ciclo completo de seguimiento nutricional diario: captura y análisis de comida, edición del desglose, consulta de métricas, ayuno intermitente, despensa, respaldo local y exportación clínica.

- **Persistencia local-first (SQLite v6):** comidas, ingredientes, imágenes multiángulo, despensa, vajilla calibrada, plantillas, ayuno, peso, perfil y cola de análisis viven en SQLite local con `busy_timeout = 5000`, `journal_mode = WAL`, `synchronous = NORMAL` y `foreign_keys = ON`. Incluye búsqueda de despensa sin tildes (`pantry_items.search_text` + `TextNormalizer`), índices únicos parciales para ayuno activo y vajilla por defecto, agregados diarios SQL (`DailyMacroAggregate`) y mantenimiento en `DatabaseMaintenanceHelper` (`wal_checkpoint(TRUNCATE)` pre y post-`VACUUM`, `PRAGMA optimize` y `PRAGMA quick_check`).
- **Inferencia multi-proveedor BYOK:** además de Google Gemini REST (`/v1beta` con streaming SSE y fallback unario), admite proveedores compatibles con OpenAI Chat Completions (`OpenRouter`, `OpenCode Go` y `OpenCode API`) con claves y modelos independientes en almacenamiento seguro. El pensamiento en Gemini admite `OFF`, `LOW`, `MEDIUM`, `HIGH`, `XHIGH` y `AUTO`; incluye reintentos con backoff, reparación de JSON truncado, caché local LRU con SHA-256 (`AiResponseCache`) y telemetría de tokens cacheados (`AiCacheTelemetry`).
- **Pre-gate Gemini Decisions (`POST /v1beta/decisions`):** el modelo `gemini-decision-2` evalúa en una llamada (`mime_type` `snake_case`, `resolution: "medium"`, escape-hatch `other` y timeout `6000 ms`) las preguntas `is_food`, `image_quality`, `dish_complexity` y `meal_category` cuando el proveedor activo es Gemini y el modo es `AUTO`. Maneja `prompt_feedback.block_reason`, lee `total_cached_tokens` y traduce cualquier fallo mediante `DecisionGateReason` a mensajes breves ES/EN (sin filtrar JSON ni excepciones crudas); si la foto no es comida o es borrosa, el `DynamicIslandBanner` ofrece tomar otra foto o continuar.
- **Captura multiángulo persistente y voz nativa:** el menú `+` del Dashboard permite registrar platos con 2–3 fotos (`meal_images` en SQLite v6 con carrusel `PageView` en `MealImageCard` y visor zoomable `FoodImageViewerScreen`) o por voz en `WavelogsBottomSheet` respaldado por el canal nativo Android `VoiceRecorderHandler.kt` (`MediaRecorder`, `RECORD_AUDIO`, límite 180 s / 2 MB).
- **Pipeline de imagen adaptativo sin doble recompresión:** orientación EXIF aplicada con `bakeOrientation`, omisión de recompresión en JPEG compactos y parámetro `highDetail` en `IVisionModelProvider`/`IAiVisionPort` para comprimir una sola vez en isolate a `768 px` (estándar) o `1024 px` (`MEDIA_RESOLUTION_HIGH` en platos `complex`/`extreme` o reanálisis HD). En flujos multiángulo se intercalan etiquetas posicionales (`GeminiResilienceHelper.multiAngleFrameLabel`). Todas las fotos se conservan aunque falle la inferencia y se borran juntas en cascada al eliminar o podar la comida (incluidas referencias huérfanas en `meal_images`).
- **Estimación volumétrica, validación Atwater y memoria de correcciones:** prompts causales con paridad ES/EN (grasa oculta, porciones compartidas, anti-200 g, no duplicar ingredientes entre ángulos), contexto de despensa priorizado por relevancia (`getRelevantPantryPromptContext`), `MealBreakdownCodec` unificado, telemetría `decisionGateFailOpen`/`Reason`, chequeo informativo Atwater (`AtwaterValidator`), memoria local de porciones (`CorrectionMemoryService` con limpieza desde Ajustes), botón de reanálisis HD (`MealAiReanalyzeButton`) y tarjeta colapsable `MealReasoningCard`.
- **Asesor longitudinal de patrones:** `DietAdvisorService` analiza 7, 14 o 30 días de registros locales para detectar déficits de proteína o fibra, exceso de sodio o grasas y sugerir sustituciones; `AiDietPatternSheet` muestra el diagnóstico con porciones de mano y ventanas de caché independientes.
- **Nutrición y respaldo completo v3:** búsqueda de código de barras en cascada USDA FoodData Central → Open Food Facts, estimador local de alimentos sin tokens y respaldo JSON **Backup v3** (`BackupSnapshotHelper`) para las 8 tablas de negocio (`meals`, `meal_images`, `pantry_items`, `weight_logs`, `user_profile`, `fasting_logs`, `calibrated_dishware`, `meal_templates`), con normalizador de esquemas legados, población automática de `search_text` al restaurar, preservación de invariantes y auto-reparación de JSON truncado.
- **Metabolismo clínico:** cálculo de TMB y TDEE con Mifflin-St Jeor y peso corporal ajustado para IMC ≥ 30, onboarding guiado y prompt maestro editable.
- **Bilingüe ES/EN:** localización 100 % Pure Dart organizada por dominios (`lib/l10n/domains/`, `lib/l10n/es/`, `lib/l10n/en/`), sin generación de código y con claves canónicas de comida invariantes en SQLite.
- **Plataforma Android y escritorio:** cinco widgets nativos Android sincronizados por `SharedPreferences` y deep links `foodtracker://`, notificaciones locales, actualizador in-app de GitHub Releases con descargas reanudables y `ChangelogTimelineView` con caché offline, exportación clínica PDF/CSV con hoja de compartir nativa y claves BYOK en `flutter_secure_storage`.
- **Navegación, tipografía y sistema Bento UI:** shell de 4 pestañas con `AppShellView` y `VeFloatingBottomDock`, fuente `Allo` (SIL OFL-1.1) empaquetada localmente en cinco pesos (`400–800`) con cifras tabulares (`AppTypography.numeric`), contraste WCAG AA (`AppColors.textForAccent`), familia lavanda para superficies IA (`VeAiInsightCard`), ajustes agrupados estilo iOS (`SettingsGroupCard`), onboarding con historias, sellos y selectores hápticos de rueda, y tarjetas `VeCard` de radio 22 con sombra sutil en modo claro.
- **Arquitectura y verificación:** monolito modular con Vertical Slice Architecture en `lib/features/` (7 slices con Micro-MVC y tests co-localizados Canonical Triad ejecutados en CI), puertos y adaptadores hexagonales en `lib/core/`, espejo completo `test/` (`test/app/`, `test/core/`, `test/features/<slice>/`, `test/l10n/`, `test/support/` — `916/916 PASS` en CI en `v1.8.2`) y presupuesto estricto de `< 300 LoC` bajo `lib/`.

El detalle de decisiones, fronteras y topología está en [Arquitectura](./architecture/architecture.md). Los contratos de datos y el sistema visual se mantienen en la especificación de API y el sistema de diseño.

## Índice

- [Arquitectura](./architecture/architecture.md)
- [Changelog](./CHANGELOG.md)
- [Especificación de API y Datos](./architecture/api_spec.md)
- [Sistema de Diseño](./architecture/design_system.md)
