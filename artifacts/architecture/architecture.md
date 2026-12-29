---
title: "Victor Engineer - Food Tracker: Arquitectura"
tipo: arquitectura
stack_pack: stack-mobile
estado: activo
fecha: 2026-12-29
tags: [proyecto, arquitectura, local-first, hexagonal, vsa, micro-mvc, sqlite-wal, gemini, adr]
---

# Arquitectura

**Victor Engineer - Food Tracker** es un monolito modular **local-first** en Flutter organizado en cuatro raíces: `lib/app/` (composition root `di/`), `lib/core/` (dominio compartido, contratos, infraestructura y adaptadores), `lib/features/` (siete slices VSA con Micro-MVC) y `lib/l10n/` (localización ES/EN). Versión vigente: **v2.0.0**.

## Topología

```mermaid
flowchart TB
    subgraph APP["lib/app/ · composition root"]
        DI["di/service_locator.dart · get_it + LocaleProvider"]
    end

    subgraph FEATURES["lib/features/ · 7 slices VSA (Micro-MVC)"]
        F_ALL["food_entry · dashboard · biometrics_weight<br/>pantry_inventory · fasting_tracker · data_backup · settings_profile"]
    end

    subgraph CORE["lib/core/ · dominio, puertos e infraestructura"]
        DOM["domain/ · 13 entidades puras"]
        PORTS["ports/ + adapters/ · 5 puertos limpios (sin sqflite)"]
        DB["database/ · SQLite WAL v8 + FTS5"]
        AI["services/ai/ · visión, decisiones, asesor, VisionPayloadPreparer"]
        MED["services/media/ · single-pass + calidad + dHash"]
        NUT["services/nutrition/ · USDA, OFF, ML Kit OCR"]
        PLAT["services/platform/ · widgets, updater ABI, notificaciones"]
        STOR["services/storage/ · SecureStorage + caché"]
        EXP["services/export/ · PDF/CSV en Isolate"]
        UIC["ui/components/ · primitivas WCAG AA"]
    end

    subgraph L10N["lib/l10n/ · ES/EN Pure Dart"]
        LOC["app_localizations.dart"]
    end

    subgraph EXT["Externos (BYOK) y nativo Android"]
        GEM["Gemini /v1beta + OpenAI-compatible"]
        CAT["USDA · Open Food Facts · GitHub Releases"]
        AND["MethodChannels · AppWidgets · ML Kit"]
    end

    APP --> FEATURES
    APP --> CORE
    FEATURES --> DOM
    FEATURES --> PORTS
    FEATURES --> UIC
    FEATURES --> LOC
    PORTS --> DB
    PORTS --> AI
    PORTS --> MED
    PORTS --> NUT
    PORTS --> PLAT
    PORTS --> STOR
    PORTS --> EXP
    DB --> SQLITE[("app_food_tracker.db")]
    AI --> GEM
    NUT --> CAT
    PLAT --> CAT
    PLAT --> AND
    STOR --> AND
```

- **`lib/app/`:** composition root `lib/app/di/service_locator.dart` (conecta `get_it`, `LocaleProvider` y `AnalysisQueueService.onMealCommitted`).
- **`lib/core/`:** entidades puras (`domain/`), registro `di/service_registry.dart` sin imports de features, puertos/adaptadores hexagonales limpios, DAOs SQLite WAL, motores de IA/media/nutrición/exportación, almacenamiento seguro y primitivas UI WCAG AA.
- **`lib/features/`:** siete slices verticales independientes (`food_entry`, `dashboard`, `biometrics_weight`, `pantry_inventory`, `fasting_tracker`, `data_backup`, `settings_profile`) con vistas, controladores, modelos, servicios, widgets y pruebas co-localizadas.
- **`lib/l10n/`:** fachada `AppLocalizations` en Dart puro segmentada por dominios (`domains/`, `es/`, `en/`), sin generación de código.
- **Nativo Android (`android/.../foodtracker/`):** `AppWidgetProvider` (espejo en `lib/assets/android_widgets/`), servicio foreground, `MediaStore`, grabación/STT de voz, transformación de imágenes y ML Kit empaquetado.
- **Stack:** Flutter/Dart, SQLite WAL (`sqflite` / `sqflite_common_ffi`), `get_it`, `http`, `flutter_secure_storage`, `shared_preferences`, `home_widget`, `flutter_local_notifications`, `pdf`, ML Kit y CameraX. Versiones definidas solo en `pubspec.yaml` y consultadas vía `context7`.

## Fronteras y ADRs

### ADR-01 · Monolito Modular VSA, Micro-MVC y Presupuesto <300 LoC

- Cuatro raíces (`lib/app/`, `lib/core/`, `lib/features/`, `lib/l10n/`) con `lib/core/domain/` (13 entidades compartidas) y servicios transversales en `lib/core/services/{media,nutrition}/`.
- Cada slice encapsula su dominio con Micro-MVC (`*.view.dart`, `*.controller.dart`, `*.model.dart`, fachada y tests co-localizados) bajo el tope estricto de `< 300 LoC` por archivo Dart en `lib/` (`< 500 LoC` en tests generales, `<= 300 LoC` en suites de slice).
- **Guard CI (`test/architecture/import_boundaries_test.dart`):** exige **`0`** imports `lib/core/ → lib/features/` y **`0`** imports laterales internos entre slices (solo barriles `<slice>.dart`, `core/domain/` o `core/services/`). `SettingsController` retirado y `MealController` sin consumidores de producción.

### ADR-02 · Puertos y Adaptadores Hexagonales (`get_it`)

| Puerto (`lib/core/ports/`) | Adaptador (`lib/core/adapters/`) | Infraestructura |
| :--- | :--- | :--- |
| `IDatabasePort` | `SqfliteDatabaseAdapter` | `DatabaseService` y DAOs SQLite WAL |
| `IAiVisionPort` | `GeminiAiVisionAdapter` | `GeminiVisionService` / BYOK |
| `INutritionCatalogPort` | `NutritionCatalogAdapter` | `BarcodeLookupService`, USDA y Open Food Facts |
| `ISecureStoragePort` | `EncryptedStorageAdapter` | `SecureStorageService` |
| `IAppWidgetSyncPort` | `HomeWidgetSyncAdapter` | `HomeWidgetService` y AppWidgets Android |

- Las dependencias se resuelven vía `lib/app/di/service_locator.dart` y `resolveService<T>(fallback)` (`0` accesos directos `.instance` sin guarda en UI y controladores de `lib/features/`). `IDatabasePort` no fuga `sqflite.Database`, `IAiVisionPort` incluye `analyzeMealText`, e `ISecureStoragePort` expone `getThinkingLevel`/`getMaxOutputTokens`. `EncryptedStorageAdapter` delega íntegramente en `SecureStorageService`.

### ADR-03 · Persistencia Local-First SQLite v8 WAL, FTS5 y Backup v4

- `app_food_tracker.db` abre con inicialización memoizada (`_initFuture`), `busy_timeout = 5000`, `journal_mode = WAL`, `synchronous = NORMAL`, `foreign_keys = ON`, `recursive_triggers = ON`, `temp_store = MEMORY` y `cache_size = -8000`.
- Esquema v8 con 13 tablas (incluye `meal_images`, `analysis_queue`, `barcode_cache`, `food_correction_memory` y `ai_cache`), columnas `meal_items.estimated_grams` y `meals.image_dhash`, FTS5 (`pantry_fts` con triggers y fallback automático a `LIKE`), índices únicos parciales, rangos DST-safe, `txn.batch()` y mantenimiento WAL.
- Modelos `@immutable` con patrón Sentinel y sanitización centralizada; errores tipados vía `Result<T, Failure>`.
- **SQLite v8 y endurecimiento v2:** migración `onUpgrade` ejecuta `createIndices(db)`, `PRAGMA recursive_triggers` se verifica `== 1` antes de activar FTS5, `PantryDao` ignora errores transitorios (`SQLITE_BUSY`) sin desactivar FTS5, `ai_cache`/`barcode_cache` ejecutan `pruneExpired()` en arranque, `meal_images` usa `txn.batch()` y **Backup v4** reemplaza el singleton `user_profile` antes de insertar (`ORDER BY updated_at DESC`).

### ADR-04 · Inferencia BYOK Multi-Proveedor, Decision Gate y Caché Persistente

- Clientes REST propios para **Gemini `/v1beta`** (streaming SSE, respaldo unario, `thinkingLevel` dinámico) y proveedores compatibles con **OpenAI** (`OpenRouter`, `OpenCode Go`, `OpenCode API`), con claves BYOK por proveedor.
- Pre-gate **`gemini-decision-2`** (`POST /v1beta/decisions`, esquema `snake_case`, timeout acotado) ejecutado solo en modo `AUTO` con Gemini sobre redes no medidas; `skipDecisionGate: true` garantiza su omisión real en datos móviles y reanálisis.
- Caché `L1 + L2` persistente en SQLite (`ai_cache`), firma de `GeminiCacheService` en `SharedPreferences`, caché `/models` por 24 h y telemetría de fallos/cuota sin filtrar excepciones crudas en UI.
- **`DietAdvisor`** prioriza diagnóstico determinista local (`< 10 ms / 0 tokens`); la síntesis LLM (`thinkingLevel: 'OFF'`) solo corre bajo acción explícita.
- **`SecureStorageService`** deduplica lecturas con `identical()` en `_inFlightReads`, muta caché solo tras confirmar disco, limpia `_prefKeys` en `deleteAll()` y borra copias legadas en Keystore tras migrar. `VoiceMealAnalyzer` enruta voz/texto vía `IAiVisionPort`/`AiVisionProviderFactory` (fallo limpio si el proveedor OpenAI-compatible no soporta audio).

### ADR-05 · Pipeline de Imagen, Captura Multiángulo, ML Kit Bundled y R8

- `JpegHeaderReader` evita decodificaciones redundantes inspeccionando `SOF`/EXIF; `AnalysisQueueService._enqueue` publica el banner a `0 ms` antes de I/O (`_presaveFutures`), reutiliza `precompressedBytes`/`imageDhash` y nunca decodifica píxeles en el hilo UI.
- `ImageQualityAnalyzer` evalúa resolución, luminancia (sin bloquear alimentos oscuros), blur (*Variance of Laplacian*) y `dHash` 64-bit para reutilizar análisis con `0 tokens`.
- Nativo Android: `ImageTransformHandler.kt` (pool de **2 hilos**, pasada única que emite JPEG principal `q74`, miniatura gate `512 px` y métricas `dHash`/luminancia/blur en Kotlin), `VisionPayloadPreparer` unificado (`quality: 74`), rutas `file.path` en multiángulo y OCR (`MlKitService.ocrFromPath`), `VoiceRecorderHandler.kt`, `MediaStoreHandler.kt`, `AnalysisForegroundService.kt` y voz en 2 etapas con FTS5 (`SpeechRecognizerHandler.kt`).
- **Actualizador ABI-aware:** `GitHubReleaseModel.selectAssetForAbis` + `MainActivity.kt` `getSupportedAbis()`, temporales aislados por ABI, SHA-256 estricto y `versionCode` unificado (`10000 + run_number` vía `versionCodeOverride` + verificación `aapt2` en CI).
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
