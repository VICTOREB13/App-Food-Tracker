---
title: "Especificación de Contratos de API y Datos"
tipo: api_spec
estado: activo
fecha: 2026-12-23
tags: [api_spec, contratos, local-first, sqlite, puertos, gemini, nutricion, canales-nativos]
---

# Especificación de Contratos de API y Datos

Victor Engineer - Food Tracker es una aplicación **local-first**: todo el estado de negocio vive en SQLite local y la red solo se utiliza para servicios externos consumidos bajo demanda (Gemini REST, USDA FoodData Central, Open Food Facts y GitHub Releases).

La aplicación **no expone ningún servidor HTTP ni RPC entrante** y no publica rutas como `GET /api/...`. Todas las lecturas y escrituras de negocio se resuelven contra SQLite local a través de `IDatabasePort` y sus DAOs. La especificación fija el esquema relacional, los modelos inmutables, los puertos y adaptadores hexagonales y los contratos HTTP consumidos; este documento actúa como índice particionado por dominio.

Documentos relacionados: [Arquitectura](./architecture.md) · [Sistema de Diseño](./design_system.md) · [Resumen del Proyecto](../project_overview.md).

## Índice

- [Persistencia Local SQLite v5 y Puertos](./api/sqlite_persistence.md)
- [Gemini REST API y Decision Gate](./api/gemini_ai.md)
- [Servicios Externos y Canales Nativos](./api/external_services.md)

## Dominios

### Persistencia Local SQLite v5 y Puertos

- [Persistencia Local SQLite v5 y Puertos](./api/sqlite_persistence.md): esquema relacional SQLite versión 5 con 10 tablas (`meal_images` y `analysis_queue` integradas), 18 índices, `date_key`, escapado `LIKE`, caché `Expando` y pragmas `journal_mode = WAL`, `synchronous = NORMAL` y `foreign_keys = ON`.
- Migraciones incrementales (`oldVersion < 2`, `< 3`, `< 4`, `< 5`), modelos de dominio inmutables (`MealImage` incluido) y los 5 puertos hexagonales con sus adaptadores.
- Contratos internos de claves seguras, respaldo JSON local y localización.

### Gemini REST API y Decision Gate

- [Gemini REST API y Decision Gate](./api/gemini_ai.md): cliente `GeminiRestClient` sobre `https://generativelanguage.googleapis.com/v1beta` con streaming SSE y respaldo unario.
- Decision Gate con `gemini-decision-2` (solo Gemini en modo `AUTO`), caché LRU local + caché remota consciente de modelo, telemetría de tokens cacheados y flujos multimodales (foto, voz, sustitución y multiángulo).
- Proveedores BYOK compatibles con OpenAI (`OpenRouter`, `OpenCode Go` y `OpenCode API`) vía `OpenAiCompatibleRestClient`.
- Cola de análisis `AnalysisQueueService`, resiliencia con hasta 3 intentos y asesor longitudinal de patrones.

### Servicios Externos y Canales Nativos

- [Servicios Externos y Canales Nativos](./api/external_services.md): USDA FoodData Central, Open Food Facts y GitHub Releases con actualización APK reanudable.
- Widgets nativos con deep links `foodtracker://`, notificaciones locales, exportación clínica PDF/CSV y canales `MethodChannel`.

### Referencias relacionadas

- [Arquitectura](./architecture.md)
- [Sistema de Diseño](./design_system.md)
- [Resumen del Proyecto](../project_overview.md)
