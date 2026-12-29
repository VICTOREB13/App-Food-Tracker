---
title: "Victor Engineer - Food Tracker: Arquitectura"
tipo: arquitectura
stack_pack: stack-mobile
estado: activo
fecha: 2026-12-29
tags: [proyecto, arquitectura, local-first, hexagonal, vsa, micro-mvc, sqlite-wal, gemini, adr]
---

# Arquitectura

**Victor Engineer - Food Tracker** es un monolito modular **local-first** en Flutter organizado en tres raíces: `lib/core/` (infraestructura, contratos y adaptadores), `lib/features/` (siete slices VSA con Micro-MVC) y `lib/l10n/` (localización ES/EN). Versión vigente: **v1.10.1**.

## Topología

```mermaid
flowchart TB
    subgraph FEATURES["lib/features/ · 7 slices VSA (Micro-MVC)"]
        F_ALL["food_entry · dashboard · biometrics_weight<br/>pantry_inventory · fasting_tracker · data_backup · settings_profile"]
    end

    subgraph CORE["lib/core/ · infraestructura y contratos"]
        DI["di/ · get_it + 5 puertos / 5 adaptadores"]
        DB["database/ · SQLite WAL v8"]
        AI["services/ai/ · visión, decisiones, asesor, caché"]
        NUT["services/nutrition/ · USDA, OFF, ML Kit OCR"]
        PLAT["services/platform/ · widgets, notificaciones, updater"]
        STOR["services/storage/ · SecureStorage + caché"]
        EXP["services/export/ · PDF/CSV en Isolate"]
        UIC["ui/components/ · primitivas compartidas"]
    end

    subgraph L10N["lib/l10n/ · ES/EN Pure Dart"]
        LOC["app_localizations.dart"]
    end

    subgraph EXT["Externos (BYOK) y nativo Android"]
        GEM["Gemini /v1beta + OpenAI-compatible"]
        CAT["USDA · Open Food Facts · GitHub Releases"]
        AND["MethodChannels · AppWidgets · ML Kit"]
    end

    FEATURES --> DI
    FEATURES --> UIC
    FEATURES --> LOC
    DI --> DB
    DI --> AI
    DI --> NUT
    DI --> PLAT
    DI --> STOR
    DI --> EXP
    DB --> SQLITE[("app_food_tracker.db")]
    AI --> GEM
    NUT --> CAT
    PLAT --> CAT
    PLAT --> AND
    STOR --> AND
```

- **`lib/core/`:** contenedor `get_it`, puertos/adaptadores hexagonales, DAOs SQLite WAL, motores de IA/nutrición/exportación, almacenamiento seguro, modelos inmutables, errores `Result<T, Failure>` y primitivas UI.
- **`lib/features/`:** siete slices verticales independientes (`food_entry`, `dashboard`, `biometrics_weight`, `pantry_inventory`, `fasting_tracker`, `data_backup`, `settings_profile`) con vistas, controladores, modelos, servicios, widgets y pruebas co-localizadas.
- **`lib/l10n/`:** fachada `AppLocalizations` en Dart puro segmentada por dominios (`domains/`, `es/`, `en/`), sin generación de código.
- **Nativo Android (`android/.../foodtracker/`):** `AppWidgetProvider` (espejo en `lib/assets/android_widgets/`), servicio foreground, `MediaStore`, grabación/STT de voz, transformación de imágenes y ML Kit empaquetado.
- **Stack:** Flutter/Dart, SQLite WAL (`sqflite` / `sqflite_common_ffi`), `get_it`, `http`, `flutter_secure_storage`, `shared_preferences`, `home_widget`, `flutter_local_notifications`, `pdf`, ML Kit y CameraX. Versiones definidas solo en `pubspec.yaml` y consultadas vía `context7`.

## Fronteras y ADRs

### ADR-01 · Monolito Modular VSA, Micro-MVC y Presupuesto <300 LoC

- Tres raíces (`lib/core/`, `lib/features/`, `lib/l10n/`) sin capas horizontales legadas.
- Cada slice encapsula su dominio con Micro-MVC (`*.view.dart`, `*.controller.dart`, `*.model.dart`, fachada y tests co-localizados) bajo el tope estricto de `< 300 LoC` por archivo Dart en `lib/` (`< 500 LoC` en tests).
- Regla de cruce: los slices consumen `lib/core/` y `lib/l10n/`; `core/database/` y `core/adapters/` nunca importan vistas ni controladores; `dashboard/` solo compone fachadas públicas. `test/` espeja la estructura Hexagonal/VSA de `lib/`.

### ADR-02 · Puertos y Adaptadores Hexagonales (`get_it`)

| Puerto (`lib/core/ports/`) | Adaptador (`lib/core/adapters/`) | Infraestructura |
| :--- | :--- | :--- |
| `IDatabasePort` | `SqfliteDatabaseAdapter` | `DatabaseService` y DAOs SQLite WAL |
| `IAiVisionPort` | `GeminiAiVisionAdapter` | `GeminiVisionService` / BYOK |
| `INutritionCatalogPort` | `NutritionCatalogAdapter` | `BarcodeLookupService`, USDA y Open Food Facts |
| `ISecureStoragePort` | `EncryptedStorageAdapter` | `SecureStorageService` |
| `IAppWidgetSyncPort` | `HomeWidgetSyncAdapter` | `HomeWidgetService` y AppWidgets Android |

- Las dependencias y servicios transversales se resuelven mediante `get_it` y `resolveService<T>(fallback)` (`119 → 0` llamadas directas sin guarda en controladores/helpers de `lib/features/`); las pruebas inyectan dobles de prueba sin tocar infraestructura real.

### ADR-03 · Persistencia Local-First SQLite v8 WAL, FTS5 y Backup v4

- `app_food_tracker.db` abre con inicialización memoizada (`_initFuture`), `busy_timeout = 5000`, `journal_mode = WAL`, `synchronous = NORMAL`, `foreign_keys = ON`, `recursive_triggers = ON`, `temp_store = MEMORY` y `cache_size = -8000`.
- Esquema v8 con 13 tablas (incluye `meal_images`, `analysis_queue`, `barcode_cache`, `food_correction_memory` y `ai_cache`), columnas `meal_items.estimated_grams` y `meals.image_dhash`, FTS5 (`pantry_fts` con triggers y fallback automático a `LIKE`), índices únicos parciales, rangos DST-safe, `txn.batch()` y mantenimiento WAL.
- Modelos `@immutable` con patrón Sentinel y sanitización centralizada; errores tipados vía `Result<T, Failure>`.
- **Backup v4** exporta y restaura las 8 tablas de negocio más `food_correction_memory` (Welford) en JSON auto-reparable e importación transaccional compatible con v1/v2/v3/v4 (excluyendo cachés efímeras).

### ADR-04 · Inferencia BYOK Multi-Proveedor, Decision Gate y Caché Persistente

- Clientes REST propios para **Gemini `/v1beta`** (streaming SSE, respaldo unario, `thinkingLevel` dinámico) y proveedores compatibles con **OpenAI** (`OpenRouter`, `OpenCode Go`, `OpenCode API`), con claves BYOK por proveedor.
- Pre-gate **`gemini-decision-2`** (`POST /v1beta/decisions`, esquema `snake_case`, timeout acotado) ejecutado solo en modo `AUTO` con Gemini sobre redes no medidas; `skipDecisionGate: true` garantiza su omisión real en datos móviles y reanálisis.
- Caché `L1 + L2` persistente en SQLite (`ai_cache`), firma de `GeminiCacheService` en `SharedPreferences`, caché `/models` por 24 h y telemetría de fallos/cuota sin filtrar excepciones crudas en UI.
- **`DietAdvisor`** prioriza diagnóstico determinista local (`< 10 ms / 0 tokens`); la síntesis LLM (`thinkingLevel: 'OFF'`) solo corre bajo acción explícita.
- **`SecureStorageService`** deduplica lecturas concurrentes con caché en memoria; preferencias no secretas residen en `SharedPreferences` y las claves API permanecen exclusivamente en hardware seguro (`EncryptedSharedPreferences`/Keychain).

### ADR-05 · Pipeline de Imagen, Captura Multiángulo, ML Kit Bundled y R8

- `JpegHeaderReader` evita decodificaciones redundantes inspeccionando `SOF`/EXIF; `AnalysisQueueService._enqueue` publica el banner a `0 ms` antes de I/O (`_presaveFutures`), reutiliza `precompressedBytes`/`imageDhash` y nunca decodifica píxeles en el hilo UI.
- `ImageQualityAnalyzer` evalúa resolución, luminancia (sin bloquear alimentos oscuros), blur (*Variance of Laplacian*) y `dHash` 64-bit para reutilizar análisis con `0 tokens`.
- Nativo Android: `ImageTransformHandler.kt` (`BitmapFactory` + `ExifInterface`), `VoiceRecorderHandler.kt` en `ExecutorService`, `MediaStoreHandler.kt` (pool de 2 hilos y borrado API 29+), `AnalysisForegroundService.kt` (`WIFI_MODE_FULL` y `PendingIntent` cacheado) y voz en 2 etapas con `SpeechRecognizerHandler.kt` (`EXTRA_PREFER_OFFLINE`) y fallback a `.m4a`.
- ML Kit empaquetado **100 % offline** desde el primer inicio para OCR de tablas nutricionales (validado con Atwater y fallback solo texto) y escaneo de códigos de barras vía CameraX (`BarcodeScannerActivity.kt`).
- Compilación release con **R8** (`minifyEnabled` + `shrinkResources`, `minSdk = 23` y reglas conservadoras en `proguard-rules.pro`).

### ADR-06 · Bilingüe Pure Dart, Widgets Android, Exports y Actualizador

- Localización ES/EN 100 % Dart puro con claves canónicas de comida invariantes en SQLite y textos sincronizados hacia 5 AppWidgets Android mediante `SharedPreferences` y deep links `foodtracker://`.
- Notificaciones locales de análisis/ayuno, ring-buffer local de observabilidad (`LocalTelemetryService`, 250 eventos sanitizados + diagnóstico en Ajustes), exportación clínica PDF/CSV y parseo de changelog ejecutados en `Isolate.run`.
- Actualizador in-app sobre GitHub Releases con `ETag`/`If-None-Match` (`304`), descarga reanudable, verificación SHA-256 en streaming y priorización del APK universal sobre variantes `--split-per-abi`.

## Referencias

- [Visión general del proyecto](../project_overview.md)
- [Changelog](../CHANGELOG.md)
- [Sistema de Diseño](./design_system.md)
