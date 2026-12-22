---
title: "Victor Engineer - Food Tracker: Visión General"
tipo: overview
estado: activo
fecha: 2026-12-22
tags: [proyecto, overview, local-first, flutter, sqlite-wal, gemini, nutricion, vision-artificial, bilingue, vsa]
---

# Victor Engineer - Food Tracker

Aplicación móvil y de escritorio **local-first** para registrar comidas y controlar macronutrientes y micronutrientes sin báscula. Está construida en **Flutter** sobre **SQLite en modo WAL** y usa IA multimodal únicamente bajo demanda explícita. Versión vigente: **v1.6.0**.

## Alcance

El producto cubre el ciclo completo de seguimiento nutricional diario: captura y análisis de comida, edición del desglose, consulta de métricas, ayuno intermitente, despensa, respaldo local y exportación clínica.

- **Persistencia local-first:** comidas, ingredientes, despensa, vajilla calibrada, plantillas, ayuno, peso y perfil viven en SQLite local con `journal_mode = WAL`, `synchronous = NORMAL` y `foreign_keys = ON`. Las operaciones de lectura y escritura son inmediatas; la red solo interviene en inferencia visual, escaneo de códigos de barras y actualización de la app.
- **Inferencia Gemini REST (`/v1beta`):** cliente HTTP nativo con streaming SSE y fallback unario ante cortes de socket. El pensamiento se configura por niveles (`OFF`, `LOW`, `MEDIUM`, `HIGH`, `XHIGH`) y el modo `AUTO` deriva el esfuerzo desde la complejidad estimada de la comida. Incluye reintentos con backoff, modelo de respaldo, reparación de JSON truncado y telemetría de inferencia.
- **Pre-gate Gemini Decisions (`POST /v1beta/decisions`):** el modelo `gemini-decision-1` evalúa en una llamada las preguntas `is_food`, `image_quality`, `dish_complexity` y `meal_category`. Si la foto no es comida o es borrosa, la interfaz ofrece tomar otra foto o continuar. La decisión se reutiliza en el análisis para evitar llamadas duplicadas.
- **Captura multiángulo (2–3 fotos):** el menú `+` del Dashboard permite registrar un plato desde varios ángulos; la cola encola el trabajo y la inferencia procesa hasta 3 fotogramas con el mismo gate, nivel de pensamiento y prompts bilingües ES/EN, sin cambios en el esquema SQLite.
- **Pipeline de imagen:** orientación EXIF aplicada con `bakeOrientation`, omisión de recompresión en JPEG ya compactos (≤ 768 px) y compresión en isolate a un máximo de 768 px con calidad JPEG 85 para fijar un mosaico de 258 tokens. La foto se conserva aunque falle la inferencia y nunca se elimina automáticamente.
- **Estimación volumétrica y micronutrientes:** el prompt causal deduce primero geometría, volumen y densidad antes de masa y macros, con inyección del diámetro de vajilla calibrada, contexto de despensa y desglose de fibra, sodio y azúcar.
- **Asesor longitudinal de patrones:** `DietAdvisorService` analiza 7, 14 o 30 días de registros locales para detectar déficits de proteína o fibra, exceso de sodio o grasas y sugerir sustituciones; `AiDietPatternSheet` muestra el diagnóstico con porciones de mano y ventanas de caché independientes.
- **Nutrición y respaldo:** búsqueda de código de barras en cascada USDA FoodData Central → Open Food Facts, estimador local de alimentos sin tokens, respaldo JSON con normalizador de esquemas legados y auto-reparación de JSON truncado.
- **Metabolismo clínico:** cálculo de TMB y TDEE con Mifflin-St Jeor y peso corporal ajustado para IMC ≥ 30, onboarding guiado y prompt maestro editable.
- **Bilingüe ES/EN:** localización 100 % Pure Dart organizada por dominios (`lib/l10n/domains/`, `lib/l10n/es/`, `lib/l10n/en/`), sin generación de código y con claves canónicas de comida invariantes en SQLite.
- **Plataforma Android y escritorio:** cinco widgets nativos Android sincronizados por `SharedPreferences` y deep links `foodtracker://`, notificaciones locales, actualizador in-app de GitHub Releases con descargas reanudables, exportación clínica PDF/CSV con hoja de compartir nativa y claves BYOK en `flutter_secure_storage`.
- **Tipografía local-first y sistema Bento UI:** fuente `Allo` (SIL OFL-1.1) empaquetada localmente en cinco pesos estáticos (`400–800`) con cifras tabulares (`AppTypography.numeric`), tarjetas `VeCard` de radio 22 con sombra sutil en modo claro, paleta semántica `MealAccentPalette`, barra proporcional `StackedMacroBar`, tira semanal refinada `WeekCalendarStrip`, dial radial de ayuno de 24 marcas (`FastingTicksDial`), tarjetas `MealTileCard` con franja de acento de 4 dp y miniatura de 52 dp, barra de acciones inferior fija `MealStickyActionDock` y aviso nutricional suave `MealNutritionNoticeBanner`.
- **Arquitectura:** monolito modular con Vertical Slice Architecture en `lib/features/` (7 slices con Micro-MVC y tests co-localizados), puertos y adaptadores hexagonales en `lib/core/` y presupuesto estricto de menos de 300 líneas por archivo Dart.

El detalle de decisiones, fronteras y topología está en [Arquitectura](./architecture/architecture.md). Los contratos de datos y el sistema visual se mantienen en la especificación de API y el sistema de diseño.

## Índice

- [Arquitectura](./architecture/architecture.md)
- [Changelog](./CHANGELOG.md)
- [Especificación de API y Datos](./architecture/api_spec.md)
- [Sistema de Diseño](./architecture/design_system.md)
