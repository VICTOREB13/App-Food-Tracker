---
title: "Especificación de Contratos de API y Datos"
tipo: api_spec
estado: activo
fecha: 2026-12-27
tags: [api_spec, contratos, local-first, sqlite, puertos, gemini, nutricion, canales-nativos]
---

# Especificación de Contratos de API y Datos

Victor Engineer - Food Tracker es una aplicación **local-first**: todo el estado de negocio vive en SQLite local y la red solo se utiliza para servicios externos consumidos bajo demanda (Gemini REST, USDA FoodData Central, Open Food Facts y GitHub Releases).

La aplicación **no expone ningún servidor HTTP ni RPC entrante** y no publica rutas como `GET /api/...`. Todas las lecturas y escrituras de negocio se resuelven contra SQLite local a través de `IDatabasePort` y sus DAOs. La especificación fija el esquema relacional, los modelos inmutables, los puertos y adaptadores hexagonales y los contratos HTTP consumidos; este documento actúa como índice particionado por dominio.

Documentos relacionados: [Arquitectura](./architecture.md) · [Sistema de Diseño](./design_system.md) · [Resumen del Proyecto](../project_overview.md).

## Índice

- [Persistencia Local SQLite v8 y Puertos](./api/sqlite_persistence.md)
- [Gemini REST API y Decision Gate](./api/gemini_ai.md)
- [Servicios Externos y Canales Nativos](./api/external_services.md)

## Dominios

### Persistencia Local SQLite v8 y Puertos

- [Persistencia Local SQLite v8 y Puertos](./api/sqlite_persistence.md): esquema relacional SQLite versión 8 con 13 tablas (incluyendo `barcode_cache`, `food_correction_memory` y `ai_cache`), columnas `meal_items.estimated_grams` y `meals.image_dhash`, `PRAGMA temp_store = MEMORY` y `cache_size = -8000`, drop de índices duplicados, rangos DST-safe `[startOfDay, nextDayStart)`, mantenimiento WAL y Backup v3 de 8 tablas.
- Migraciones incrementales (`oldVersion < 2` hasta `< 8`), modelos de dominio inmutables (`MealImage`, `DailyMacroAggregate`, `CorrectionMemoryEntry`, `BackupMetadata` v3) y los 5 puertos hexagonales (`highDetail` y `skipDecisionGate` en visión).
- Contratos internos de claves seguras, respaldo JSON v3 y localización.

### Gemini REST API y Decision Gate

- [Gemini REST API y Decision Gate](./api/gemini_ai.md): cliente `GeminiRestClient` sobre `https://generativelanguage.googleapis.com/v1beta` con streaming SSE y respaldo unario.
- Decision Gate con `gemini-decision-2` (solo Gemini en modo `AUTO`, respetando `skipDecisionGate`), `JpegHeaderReader`, `ImageQualityAnalyzer` (`dHash` 64-bit), `AiPersistentCache` (`L1 + L2`), firma `GeminiCacheService` en `SharedPreferences`, `/models` 24h y `DietAdvisorDeterministicBuilder` (`<10 ms / 0 tokens`).
- Proveedores BYOK compatibles con OpenAI (`OpenRouter`, `OpenCode Go` y `OpenCode API`) vía `OpenAiCompatibleRestClient`.
- Cola de análisis `AnalysisQueueService`, resiliencia con hasta 3 intentos y asesor longitudinal de patrones.

### Servicios Externos y Canales Nativos

- [Servicios Externos y Canales Nativos](./api/external_services.md): USDA FoodData Central, Open Food Facts (`barcode_cache` 90d/14d) y GitHub Releases con `ETag`/`304`, SHA-256 en streaming y descarga APK reanudable.
- Widgets nativos con deep links `foodtracker://`, notificaciones locales, exportación clínica PDF/CSV en `Isolate.run` y canales `MethodChannel` (`image_transform`, `speech_recognizer`, `mlkit`, `media_store`, `voice_recorder`, `background_analysis`, `app_installer`).

### Referencias relacionadas

- [Arquitectura](./architecture.md)
- [Sistema de Diseño](./design_system.md)
- [Resumen del Proyecto](../project_overview.md)
