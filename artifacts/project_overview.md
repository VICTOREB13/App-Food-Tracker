---
title: "Victor Engineer - Food Tracker: Visión General"
tipo: overview
estado: activo
fecha: 2026-12-27
tags: [proyecto, overview, local-first, flutter, sqlite-wal, gemini, nutricion, vision-artificial, bilingue, vsa]
---

# Victor Engineer - Food Tracker

Aplicación móvil y de escritorio **local-first** para registrar comidas y controlar macronutrientes y micronutrientes sin báscula. Está construida en **Flutter** sobre **SQLite en modo WAL** y usa IA multimodal únicamente bajo demanda explícita. Versión vigente: **v1.9.0**.

## Alcance

El producto cubre el ciclo completo de seguimiento nutricional diario: captura y análisis de comida, edición del desglose, consulta de métricas, ayuno intermitente, despensa, respaldo local y exportación clínica.

- **Persistencia local-first (SQLite v7):** comidas, ingredientes, imágenes multiángulo, despensa, vajilla calibrada, plantillas, ayuno, peso, perfil y cola persistente de análisis (`analysis_queue` v7) viven en SQLite local con `busy_timeout = 5000`, `journal_mode = WAL`, `synchronous = NORMAL` y `foreign_keys = ON`. Incluye rangos seguros ante DST `[startOfDay, nextDayStart)`, propagación honesta de errores en DAOs, búsqueda de despensa sin tildes (`pantry_items.search_text` + `TextNormalizer`), índices únicos parciales para ayuno activo y vajilla por defecto, agregados diarios SQL (`DailyMacroAggregate`) y mantenimiento en `DatabaseMaintenanceHelper`.
- **Inferencia multi-proveedor BYOK:** además de Google Gemini REST (`/v1beta` con streaming SSE y fallback unario), admite proveedores compatibles con OpenAI Chat Completions (`OpenRouter`, `OpenCode Go` y `OpenCode API`) con claves y modelos independientes en almacenamiento seguro. El pensamiento en Gemini admite `OFF`, `LOW`, `MEDIUM`, `HIGH`, `XHIGH` y `AUTO`; incluye reintentos con backoff, reparación de JSON truncado, caché local LRU con SHA-256 (`AiResponseCache`) y telemetría de tokens cacheados (`AiCacheTelemetry`).
- **Pre-gate Gemini Decisions (`POST /v1beta/decisions`) y ahorro de red:** el modelo `gemini-decision-2` evalúa miniaturas `512 px` q70 (`resolution: "low"`, timeout `8000 ms`, cabecera `x-goog-api-key`) en modo `AUTO` solo en redes no medidas (`isMeteredNetwork() == false`); en datos móviles se omite automáticamente para ahorrar subida y latencia. Traduce fallos mediante `DecisionGateReason` y clasifica errores/cuota con `AiErrorMapper` y `AiFallbackReason` (incluyendo alertas dedicadas de tokens/cuota agotados en notificaciones y `fallback_reason` persistido).
- **Captura multiángulo, galería pública `MediaStore` y supervivencia en pantalla apagada:** fotos públicas guardadas en `/storage/emulated/0/Pictures/FoodTracker/images` vía canal nativo `MediaStoreHandler.kt` (compatibilidad de solo lectura para fotos privadas previas al fix), compresión JPEG `q74`, voz nativa `VoiceRecorderHandler.kt` con envío de bytes `.m4a`, y servicio Android `AnalysisForegroundService.kt` (`dataSync`, `PARTIAL_WAKE_LOCK`, `WifiLock`) junto a recuperación persistente y auto-reintento en `AppLifecycleState.resumed`.
- **Pipeline de imagen adaptativo sin doble recompresión:** orientación EXIF aplicada con `bakeOrientation`, omisión de recompresión en JPEG compactos y parámetro `highDetail` en `IVisionModelProvider`/`IAiVisionPort` para comprimir una sola vez en isolate a `768 px` (estándar) o `1024 px` (`MEDIA_RESOLUTION_HIGH` en platos `complex`/`extreme` o reanálisis HD). En flujos multiángulo se intercalan etiquetas posicionales (`GeminiResilienceHelper.multiAngleFrameLabel`). Todas las fotos se conservan aunque falle la inferencia y se borran juntas en cascada al eliminar o podar la comida (incluidas referencias huérfanas en `meal_images`).
- **Estimación volumétrica, validación Atwater y memoria de correcciones:** prompts causales con paridad ES/EN (grasa oculta, porciones compartidas, anti-200 g, no duplicar ingredientes entre ángulos), contexto de despensa priorizado por relevancia (`getRelevantPantryPromptContext`), `MealBreakdownCodec` unificado, telemetría `decisionGateFailOpen`/`Reason`, chequeo informativo Atwater (`AtwaterValidator`), memoria local de porciones (`CorrectionMemoryService` con limpieza desde Ajustes), botón de reanálisis HD (`MealAiReanalyzeButton`) y tarjeta colapsable `MealReasoningCard`.
- **Visión objetiva desacoplada y asesor longitudinal:** `MealVisionPrompts` estima porciones 3D de forma estrictamente objetiva (sin `justificacion_visual`, sin metas calóricas ni déficit, con grasa oculta condicional y referencia anatómica opcional derivada solo de `UserProfile.height`). El `masterPrompt` personalizado y el historial longitudinal (por tipo de comida, semana/fin de semana, platos frecuentes y altos en grasa/sodio) viven en `DietAdvisorService` (`¿Qué debería comer?`) con paridad ES/EN completa.
- **Nutrición y respaldo completo v3:** búsqueda de código de barras en cascada USDA FoodData Central → Open Food Facts, estimador local de alimentos sin tokens y respaldo JSON **Backup v3** (`BackupSnapshotHelper`) para las 8 tablas de negocio (`meals`, `meal_images`, `pantry_items`, `weight_logs`, `user_profile`, `fasting_logs`, `calibrated_dishware`, `meal_templates`), con normalizador de esquemas legados, población automática de `search_text` al restaurar, preservación de invariantes y auto-reparación de JSON truncado.
- **Metabolismo clínico:** cálculo de TMB y TDEE con Mifflin-St Jeor y peso corporal ajustado para IMC ≥ 30, onboarding guiado y prompt maestro editable.
- **Bilingüe ES/EN:** localización 100 % Pure Dart organizada por dominios (`lib/l10n/domains/`, `lib/l10n/es/`, `lib/l10n/en/`), sin generación de código y con claves canónicas de comida invariantes en SQLite.
- **Plataforma Android y escritorio:** cinco widgets nativos Android sincronizados por `SharedPreferences` y deep links `foodtracker://`, notificaciones locales, actualizador in-app de GitHub Releases con descargas reanudables y `ChangelogTimelineView` con caché offline, exportación clínica PDF/CSV con hoja de compartir nativa y claves BYOK en `flutter_secure_storage`.
- **Navegación, tipografía y sistema Bento UI:** shell de 4 pestañas con `AppShellView` y `VeFloatingBottomDock`, fuente `Allo` (SIL OFL-1.1) empaquetada localmente en cinco pesos (`400–800`) con cifras tabulares (`AppTypography.numeric`), contraste WCAG AA (`AppColors.textForAccent`), familia lavanda para superficies IA (`VeAiInsightCard`), ajustes agrupados estilo iOS (`SettingsGroupCard`), onboarding con historias, sellos y selectores hápticos de rueda, y tarjetas `VeCard` de radio 22 con sombra sutil en modo claro.
- **Distribución y verificación:** APK universal junto a variantes opcionales `--split-per-abi` (`arm64-v8a`, `armeabi-v7a`, `x86_64`) con `GitHubReleaseModel` priorizando el universal; arquitectura monolito modular VSA con `1030/1030 PASS` en CI en `v1.9.0` y presupuesto estricto de `< 300 LoC` bajo `lib/`.

El detalle de decisiones, fronteras y topología está en [Arquitectura](./architecture/architecture.md). Los contratos de datos y el sistema visual se mantienen en la especificación de API y el sistema de diseño.

## Índice

- [Arquitectura](./architecture/architecture.md)
- [Changelog](./CHANGELOG.md)
- [Especificación de API y Datos](./architecture/api_spec.md)
- [Sistema de Diseño](./architecture/design_system.md)
