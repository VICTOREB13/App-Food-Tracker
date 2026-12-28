---
title: "Victor Engineer - Food Tracker: Arquitectura"
tipo: arquitectura
stack_pack: stack-mobile
estado: activo
fecha: 2026-12-27
tags: [proyecto, arquitectura, local-first, hexagonal, vsa, micro-mvc, sqlite-wal, gemini, adr]
---

# Arquitectura

**Victor Engineer - Food Tracker** es un monolito modular local-first en Flutter. Su código se organiza en tres raíces: `lib/core/` (infraestructura, contratos y adaptadores), `lib/features/` (siete rebanadas verticales con Micro-MVC) y `lib/l10n/` (localización bilingüe ES/EN). Versión vigente: **v1.10.0**.

## Topología

```mermaid
flowchart TB
    subgraph FEATURES["lib/features/ · 7 slices VSA con Micro-MVC"]
        F_FOOD["food_entry/<br/>comidas, análisis, barcode, imágenes"]
        F_DASH["dashboard/<br/>resumen, recomendaciones, ¿qué comer?"]
        F_BIO["biometrics_weight/<br/>peso, métricas, metabolismo"]
        F_PANTRY["pantry_inventory/<br/>despensa y escalado"]
        F_FAST["fasting_tracker/<br/>ayuno intermitente"]
        F_BACKUP["data_backup/<br/>exportar e importar JSON"]
        F_SET["settings_profile/<br/>ajustes, perfil, onboarding"]
    end

    subgraph CORE["lib/core/ · infraestructura, contratos y adaptadores"]
        DI["di/service_locator.dart"]
        PORTS["ports/ · 5 puertos"]
        ADAPTERS["adapters/ · 5 adaptadores"]
        DB["database/ y daos/<br/>SQLite WAL + DatabaseService"]
        AI["services/ai/<br/>REST, visión, decisiones, dieta"]
        NUT["services/nutrition/<br/>USDA, Open Food Facts, etiquetas"]
        PLAT["services/platform/<br/>widgets, notificaciones, updater"]
        STOR["services/storage/<br/>SecureStorage, rutas accesibles"]
        EXP["services/export/<br/>PDF, Excel, compartir"]
        UIC["ui/components/<br/>VeCard, VeLoadingRing, ..."]
        ERR["errors/ y models/<br/>Result, Failure, sanitizadores"]
    end

    subgraph L10N["lib/l10n/ · bilingüe ES/EN Pure Dart"]
        LOC["app_localizations.dart<br/>domains/, es/, en/"]
    end

    subgraph EXT["Servicios externos · BYOK"]
        GEM["Gemini REST /v1beta<br/>+ OpenRouter / OpenCode Go / API"]
        USDA["USDA FoodData Central"]
        OFF["Open Food Facts"]
        GH["GitHub Releases"]
        AW["AppWidgets Android<br/>SharedPreferences"]
    end

    FEATURES --> DI
    FEATURES --> UIC
    FEATURES --> LOC
    FEATURES --> ERR
    DI --> PORTS
    PORTS --> ADAPTERS
    ADAPTERS --> DB
    ADAPTERS --> AI
    ADAPTERS --> NUT
    ADAPTERS --> STOR
    ADAPTERS --> PLAT
    DI --> EXP
    AI --> GEM
    NUT --> USDA
    NUT --> OFF
    PLAT --> GH
    PLAT --> AW
    DB --> SQLITE[("app_food_tracker.db")]
```

### Estructura de directorios

- **`lib/core/`**: `di/service_locator.dart`, `ports/`, `adapters/`, `database/` con `daos/`, `services/` (`ai/`, `nutrition/`, `platform/`, `storage/`, `export/`, `theme/`), `models/`, `errors/`, `interfaces/`, `ui/components/`, `utils/` y `constants/app_constants.dart`.
- **`lib/features/`**: `biometrics_weight/`, `dashboard/`, `data_backup/`, `fasting_tracker/`, `food_entry/`, `pantry_inventory/` y `settings_profile/`. Cada slice contiene su fachada `<slice>.dart`, su vista `<slice>.view.dart`, su controlador `<slice>.controller.dart`, su modelo `<slice>.model.dart`, su suite `<slice>_test.dart` y, cuando aplica, `models/`, `services/` y `widgets/` propios.
- **`lib/l10n/`**: fachada `app_localizations.dart`, contratos por dominio en `domains/`, implementaciones concretas en `es/` y `en/`.
- **Fuera de `lib/`**: `android/app/src/main/kotlin/com/victorengineer/foodtracker/` aloja `MainActivity.kt`, `VoiceRecorderHandler.kt`, `MediaStoreHandler.kt`, `AnalysisForegroundService.kt`, `BackgroundAnalysisHandler.kt`, `ImageTransformHandler.kt`, `SpeechRecognizerHandler.kt`, `MlKitHandler.kt`, `BarcodeScannerActivity.kt` y los cinco `AppWidgetProvider`; `lib/assets/android_widgets/` mantiene la copia espejo de layouts, recursos y proveedores nativos.

### Stack tecnológico

- **Interfaz:** Flutter con `material_ui`, `cupertino_ui`, tipografía local-first `Allo` (`lib/assets/fonts/`), `flutter_svg`, `intl` y `flutter_localizations`.
- **Persistencia:** `sqflite` en móvil, `sqflite_common_ffi` en escritorio y tests, `path`, `path_provider` y `shared_preferences`.
- **Inyección de dependencias:** `get_it` como contenedor central en `lib/core/di/service_locator.dart`.
- **Red e IA:** `http` en los clientes propios `GeminiRestClient` y `OpenAiCompatibleRestClient`; sin SDK de IA de terceros.
- **Seguridad:** `flutter_secure_storage` para claves BYOK y secretos.
- **Multimedia, archivos y sistema:** `image_picker`, `image`, `file_picker`, `pdf`, `home_widget`, `flutter_local_notifications`, `timezone` y `url_launcher`.

Las versiones de dependencias se declaran solo en `pubspec.yaml`; la documentación vigente de terceros se consulta mediante `context7`.

## Fronteras y ADRs

Las decisiones siguientes son las vigentes en `main`.

### ADR-01 · Monolito modular con Vertical Slice Architecture y Micro-MVC

- Tres raíces de código (`lib/core/`, `lib/features/`, `lib/l10n/`) sin carpetas horizontales legadas.
- Siete rebanadas verticales autosuficientes: `biometrics_weight`, `dashboard`, `data_backup`, `fasting_tracker`, `food_entry`, `pantry_inventory` y `settings_profile`.
- Cada slice implementa Micro-MVC interno: vista (`*.view.dart`), controlador (`*.controller.dart`), modelo (`*.model.dart`), fachada de reexportación (`<slice>.dart`), widgets y servicios de dominio propios, y pruebas TDD co-localizadas (`<slice>_test.dart`).
- Ejemplos de vistas por slice: `food_entry/meal_detail.view.dart`, `food_entry/dishware_settings.view.dart`, `biometrics_weight/metrics.view.dart`, `settings_profile/user_profile.view.dart` y `settings_profile/onboarding.view.dart`.

### ADR-02 · Puertos y adaptadores hexagonales pragmáticos

| Puerto en `lib/core/ports/` | Adaptador en `lib/core/adapters/` | Implementación de infraestructura |
| :--- | :--- | :--- |
| `IDatabasePort` (`database_port.dart`) | `SqfliteDatabaseAdapter` | `DatabaseService` y DAOs SQLite WAL |
| `IAiVisionPort` (`ai_vision_port.dart`) | `GeminiAiVisionAdapter` | `GeminiVisionService` |
| `INutritionCatalogPort` (`nutrition_catalog_port.dart`) | `NutritionCatalogAdapter` | `BarcodeLookupService`, USDA y Open Food Facts |
| `ISecureStoragePort` (`secure_storage_port.dart`) | `EncryptedStorageAdapter` | `SecureStorageService` |
| `IAppWidgetSyncPort` (`app_widget_sync_port.dart`) | `HomeWidgetSyncAdapter` | `HomeWidgetService` y widgets nativos |

- `service_locator.dart` registra puertos, adaptadores, DAOs, servicios y controladores; los controladores reciben dependencias por constructor y caen al localizador solo como valor por defecto.
- Los contratos de servicios transversales viven en `lib/core/interfaces/` (`IDecisionGateService`, `IDietAdvisorService`, `INutritionalRecommendationService`, `IOfflineFoodEstimatorService`, `INutritionLabelScannerService`, `IClinicalPdfExportService`, `IClinicalExcelExportService`, `IAppUpdateService`, `IAppInstallerService`, `INotificationService`, `IVisionModelProvider`, `IImageProcessingService` y las interfaces de DAOs).
- Los tests sustituyen puertos por dobles de prueba (por ejemplo `_FakeSecureStoragePort` y `_FakeAppWidgetSyncPort`) sin tocar infraestructura real.

### ADR-03 · Presupuesto estricto de menos de 300 líneas por archivo Dart

- El 100 % de los archivos Dart bajo `lib/` cumple el límite de `< 300 LoC`; el archivo más extenso no supera las 297 líneas.
- Las pantallas, servicios y widgets grandes se descomponen en módulos atómicos: `meal_image_file_namer.dart`, `meal_image_storage_resolver.dart`, `meal_decomposer.dart`, catálogos de recomendaciones por comida, pasos de onboarding y tarjetas Bento independientes.
- El límite aplica también a tests co-localizados dentro de `lib/features/`.

### ADR-04 · Local-first y SQLite WAL con inicialización memoizada

- Todo el estado transaccional es local; la red solo se invoca bajo demanda explícita (visión Gemini, códigos de barras, comprobación de actualizaciones).
- `DatabaseConnectionFactory` (`lib/core/database/daos/database_connection_factory.dart`) abre la base `app_food_tracker.db` en la versión 6 del esquema y aplica `PRAGMA busy_timeout = 5000;`, `PRAGMA journal_mode = WAL;`, `PRAGMA synchronous = NORMAL;` y `PRAGMA foreign_keys = ON;`.
- `DatabaseService` (`lib/core/database/database_service.dart`) memoiza la inicialización en `_initFuture` para impedir carreras en arranques en frío simultáneos y limpia el futuro ante error.
- `DatabaseSchema` (`lib/core/database/daos/database_schema.dart`) ejecuta migraciones idempotentes. Tablas de dominio: `meals`, `meal_items`, `pantry_items`, `weight_logs`, `user_profile`, `calibrated_dishware`, `meal_templates` y `fasting_logs`, con columnas de micronutrientes `fiber`, `sodium` y `sugar` e índices B-Tree para fecha, tipo de comida, despensa y ayuno.
- `AnalysisQueueService` gestiona su propia tabla `analysis_queue` con retención limitada de tareas completadas.
- DAOs atómicos en `lib/core/database/daos/`: `meal_dao.dart`, `weight_log_dao.dart`, `user_profile_dao.dart`, `pantry_dao.dart`, `dishware_dao.dart`, `meal_template_dao.dart` y `fasting_dao.dart`. Las consultas por rango están indexadas y no generan N+1.

### ADR-05 · Modelos inmutables con patrón Sentinel y sanitización centralizada

- Los modelos de dominio son `@immutable` y sus métodos `copyWith` usan `static const Object _sentinel = Object()` para distinguir entre omitir un campo opcional y asignarlo explícitamente a `null` (por ejemplo `Meal` en `lib/features/food_entry/models/meal.dart` y `DietPatternInsight` en `lib/core/models/diet_pattern_insight.dart`).
- `ModelSanitizer` (`lib/core/models/model_sanitizer.dart`) acota textos y números, elimina `NaN` e infinitos, trunca cadenas largas y analiza fechas ISO de forma tolerante a fallos.
- `JsonRepairHelper` (`lib/core/models/json_repair_helper.dart`) cierra cadenas y equilibra llaves y corchetes de JSON truncado; cuando interviene, `MealAnalysisResult.isPartial` queda en `true` y la UI lo indica.

### ADR-06 · Manejo funcional de errores con `Result<T, Failure>`

- `lib/core/errors/result.dart` define el tipo suma sellado `Result<T, E extends Failure>` con variantes `Success` y `FailureResult`, y combinadores `fold`, `map`, `flatMap` y `guardAsync`.
- `lib/core/errors/failures.dart` concentra la jerarquía tipada de fallos por dominio; `gemini_api_exception.dart` tipa los errores HTTP de Gemini.
- Los puertos y DAOs exponen variantes seguras (`upsertMealResult`, `getMealsByRangeResult`, `insertPantryItemResult`, etc.) que evitan excepciones sin control en controladores y vistas.

### ADR-07 · Cliente nativo Gemini REST `/v1beta` con streaming, resiliencia y pensamiento dinámico

- `GeminiRestClient` (`lib/core/services/ai/gemini_rest_client.dart`) consume `https://generativelanguage.googleapis.com/v1beta` mediante `http`: `generateContent` unario, `streamGenerateContent?alt=sse` para streaming SSE, `postDecision` para decisiones y `cachedContents` para caché de contexto.
- Ante un corte de socket durante el streaming, `GeminiVisionService` conmuta al fallback unario; `GeminiResilienceHelper` aplica reintentos escalonados `[2s, 5s, 10s]` con jitter, clasifica errores transitorios (HTTP 500/502/504, `HttpException`, `HandshakeException`, sockets cortados, respuestas vacías) y usa un modelo de respaldo configurado (`fallbackModel`).
- `thinkingConfig.thinkingLevel` admite `OFF`, `LOW`, `MEDIUM`, `HIGH`, `XHIGH` y `AUTO`; `AUTO` deriva el esfuerzo desde `DecisionGateResult`. En modelos que no lo soportan se omite `thinkingConfig`; al caer a un modelo Lite se purgan `thinkingConfig` y `cachedContent` para evitar errores `HTTP 400 INVALID_ARGUMENT`. En modelos de la familia 3.x, `XHIGH` se acota a `HIGH`.
- El presupuesto de salida es configurable (`4k`, `8k`, `16k` tokens) y los modelos de razonamiento usan timeout ampliado de 180 s.
- `GeminiVisionService` (`lib/core/services/ai/gemini_vision_service.dart`) expone `analyzeMealPhoto`, `analyzeMealText`, `analyzeVideoFramesMeal`, sustitución de ingredientes y reanálisis. Los prompts son bilingües ES/EN, densos y causales: geometría, volumen, densidad, cocción y grasas ocultas antes de masa y macronutrientes.
- `GeminiCacheService` (`lib/core/services/ai/gemini_cache_service.dart`) cachea prompt maestro y despensa en `/v1beta/cachedContents` con TTL de una hora y vuelve al prompt en línea si el payload no alcanza el mínimo de la API.
- `GeminiModelService` y `GeminiVisionFilter` (`lib/core/services/ai/`) consultan el catálogo remoto de modelos con catálogo de contingencia local.

### ADR-08 · Pre-gate multimodal con `POST /v1beta/decisions`

- `DecisionGateService` (`lib/core/services/ai/decision_gate_service.dart`) implementa `IDecisionGateService` y llama a `POST /v1beta/decisions` con el modelo `gemini-decision-2` usando exclusivamente la clave BYOK del usuario.
- Se ejecuta solo cuando el proveedor activo es Gemini y el modo de pensamiento es `AUTO` (`AiVisionProviderFactory.shouldRunDecisionGate(provider)`). Los proveedores compatibles con OpenAI y los modos manuales omiten esta llamada.
- El payload envía entrada multimodal en esquema **`snake_case`** (`type: "image"`, `mime_type` detectado por magic bytes JPEG/PNG/WebP, `data` base64 hasta 350 KB / 768 px, `resolution: "medium"` y notas en inglés `User context: ...`) y cuatro preguntas tipadas: `is_food` (`noul`), `image_quality` (`choice`), `dish_complexity` (`choice` con escape-hatch `other`) y `meal_category` (`choice` con escape-hatch `other`). La respuesta se normaliza con `DecisionGateResult.fromDecisionsAnswers` (priorizando `noul` y `choice` oficiales, con respaldo en `selected_option` y argmax `probabilities`).
- Maneja `prompt_feedback.block_reason` cuando `answers` llega vacío, lee `usage.total_cached_tokens` en `GeminiPayloadCodec.extractDecisionUsage`, usa timeout de `6000 ms` sin doble envoltura y falla abierto usando códigos estables de `DecisionGateReason` (`lib/core/services/ai/decision_gate_reason.dart`). Los widgets `MealReasoningCard` y `MealAiValidationChips` traducen códigos y errores crudos legados a frases breves ES/EN sin filtrar JSON ni excepciones.
- `AnalysisQueueService` calcula la decisión una vez y la pasa como `precomputedDecision` a `GeminiVisionService`, evitando llamadas duplicadas.
- `DynamicIslandBanner` y `AnalysisBannerActions` (envueltos por `AnalysisProgressBanner` en `lib/features/dashboard/widgets/`) muestran la advertencia interactiva con las acciones de retomar foto o analizar de todos modos.

### ADR-09 · Captura multiángulo de 2–3 fotos y cola asíncrona sin congelamientos

- `DashboardView` conecta `DashboardFabMenu.onVideoScan` con `_handleMultiAngleScan`: `pickMultiAngleMealImages` (`lib/features/food_entry/widgets/meal_image_picker.dart`) obtiene entre 2 y 3 imágenes y las envía a `AnalysisQueueService.enqueueMultiAngleMealAnalysis` (`lib/features/food_entry/services/analysis_queue_service.dart`).
- La cola invoca `GeminiVisionService.analyzeVideoFramesMeal`, que limita la entrada a 3 fotogramas y propaga Decision Gate, `thinkingLevel`, `maxOutputTokens` y prompts ES/EN. No requiere cambios en el esquema SQLite.
- Las capturas se persisten antes de llamar a la IA. Si el análisis falla, la foto permanece intacta, la tarea queda en estado `failed` y el usuario puede reintentar, abrir el plato o editarlo manualmente.
- El progreso se anima en memoria con un `Timer.periodic` de 500 ms (0.45 a 0.90) y `notifyListeners()`, sin escrituras SQLite por tick; `MealAnalysisPacing` resuelve las etapas localizadas. Al completar, la cola notifica a `NotificationService` y refresca los controladores reactivos.

### ADR-10 · Pipeline de imagen: EXIF, anti-recompresión, tiling 768 px y privacidad

- `ImageProcessingService` (`lib/features/food_entry/services/image_processing_service.dart`) aplica `img.bakeOrientation` cuando la orientación EXIF es distinta de 1, redimensiona a un máximo de 768 px y comprime en JPEG con calidad 85 dentro de un isolate (`compressAndResizeAsync`).
- Si la entrada ya es un JPEG de hasta 768 px sin rotación pendiente y no supera 350 KB, se devuelven los bytes originales sin recodificar (anti-recompresión).
- El límite de 768 px mantiene la imagen en un único mosaico de 258 tokens y reduce el peso de subida.
- `MealImageFileNamer` y `MealImageStorageResolver` (`lib/features/food_entry/services/`) rigen nombres y rutas; `StorageModeCard` permite elegir almacenamiento público (`/Pictures/FoodTracker`) o privado en el sandbox de la app mediante `StorageMode`. La persistencia de la foto en disco y el guardado en SQLite se sincronizan de forma atómica al guardar una comida.

### ADR-11 · Cascada nutricional USDA → Open Food Facts y estimación local

- `BarcodeLookupService` (`lib/features/food_entry/services/barcode_lookup_service.dart`) consulta primero `UsdaFoodDataService` (`lib/core/services/nutrition/usda_food_data_service.dart`) contra `https://api.nal.usda.gov/fdc/v1/`: normaliza el GTIN a 14 dígitos, convierte kilojulios a kilocalorías con factor 4.184 y aplica un límite deslizante de 1000 peticiones por hora.
- Si no hay coincidencia o falta la clave USDA, conmuta a `OpenFoodFactsService` (`lib/core/services/nutrition/open_food_facts_service.dart`, API v2) con timeout defensivo de 10 s.
- `UsdaNutrientParser` y `UsdaFoodItem` (`lib/core/models/`) interpretan nutrientes y normalizan por 100 g; `FoodSearchCoordinator` conserva fibra y sodio al convertir a `FoodItem` o `PantryItem`.
- `OfflineFoodEstimatorService` (`lib/features/food_entry/services/offline_food_estimator_service.dart`) resuelve estimaciones locales con un catálogo normalizado de más de 50 alimentos por 100 g en pocos milisegundos y sin consumo de tokens.
- `NutritionLabelScannerService` (`lib/core/services/nutrition/nutrition_label_scanner_service.dart`) analiza etiquetas nutricionales mediante `GeminiRestClient` con el mismo pipeline de imagen de 768 px.

### ADR-12 · Respaldo JSON v3 completo (8 tablas), auto-reparable y transaccional

- `BackupService`, `BackupNormalizer` y `BackupSnapshotHelper` viven en `lib/features/data_backup/services/`; la selección de archivos usa el selector nativo SAF mediante `file_picker` y `JsonFilePickerDialog`.
- `BackupSnapshotHelper.buildExportSnapshot` exporta el esquema v3 (`version: '3.0.0'`, `schema_version: 3`) cubriendo las 8 tablas de negocio (`meals`, `meal_images`, `pantry_items`, `weight_logs`, `user_profile`, `fasting_logs`, `calibrated_dishware`, `meal_templates`) y `BackupMetadata` registra sus 4 nuevos contadores opcionales.
- `BackupNormalizer` decodifica y normaliza en `Isolate.run`, acepta mapas o listas crudas, traduce claves legadas (`comidas`, `despensa`, `perfil`, `pesos`, `plantillas`, `ayuno`, `vajilla`), elimina spreads crudos `...i` en normalizadores v3 para evitar fugas de alias camelCase y produce el mapa canónico compatible con v1/v2/v3.
- `_tryRepairTruncatedJson` cierra cadenas sin terminar, descarta separadores huérfanos y equilibra llaves y corchetes en orden LIFO para rescatar respaldos cortados.
- `BackupSnapshotHelper.restoreSnapshot` ejecuta una única transacción con `txn.batch()` y `batch.commit(noResult: true)` (`ConflictAlgorithm.replace`): filtra columnas contra el esquema real, preserva `meal_images` en respaldos v1/v2 o reemplaza validando FK en v3 (saneando `id` vacíos), reconstruye `meal_items` bajo `foreign_keys = ON`, aplica invariante de fila única activa/por defecto en `fasting_logs` y `calibrated_dishware`, y puebla `pantry_items.search_text` mediante `TextNormalizer.buildPantrySearchText`.

### ADR-13 · Seguridad BYOK, custodia en hardware e identidad Android

- `SecureStorageService` (`lib/core/services/storage/secure_storage_service.dart`) guarda claves de Gemini y USDA, modelo seleccionado, prompt maestro, metas diarias y modo de almacenamiento con `flutter_secure_storage` (`EncryptedSharedPreferences` en Android, Keychain en iOS). No existen claves embebidas en el código.
- `EncryptedStorageAdapter` implementa `ISecureStoragePort`; `AccessibleStorageResolver` (`lib/core/services/storage/accessible_storage_resolver.dart`) resuelve directorios de exportación accesibles (`/Documents/FoodTracker`).
- Android fija `applicationId` y `namespace` en `com.victorengineer.foodtracker`, usa un Keystore RSA 2048 permanente (`lib/assets/keystore/release.keystore`) y `useLegacyPackaging = false` para alineación de páginas de 16 KB; los accesos al Keystore tienen timeouts defensivos de 2 s con caída a SQLite local.
- `AppConstants.appVersion` (`lib/core/constants/app_constants.dart`) lee `APP_VERSION` en compilación con valor por defecto `1.10.0`, en sintonía con `pubspec.yaml`.

### ADR-14 · Localización bilingüe ES/EN 100 % Pure Dart

- `lib/l10n/app_localizations.dart` expone la fachada no nulable `AppLocalizations.of(context)` con respaldo interno a `AppLocalizationsEs`.
- Los contratos se segregan por dominio en `lib/l10n/domains/` con herencia encadenada (`core` → `dashboard` → `meal` → `metrics` → `profile` → `settings`); las implementaciones concretas viven en `lib/l10n/es/` y `lib/l10n/en/` con un agregador por idioma.
- `toLocalizedMealType(context)` traduce las claves canónicas de comida guardadas en SQLite sin modificar los registros; no se usa generación de código `.arb`.
- Los widgets Android consumen cadenas localizadas desde `SharedPreferences` mediante `HomeWidgetStrings` (28 claves `label_*` y `widget_*`), sincronizadas en arranque y cambio de idioma; no existen directorios `values-xx/` duplicados por idioma.

### ADR-15 · Widgets nativos Android desacoplados y deep links

- Cinco proveedores nativos en `android/app/src/main/kotlin/com/victorengineer/foodtracker/` (con espejo en `lib/assets/android_widgets/`): `FoodTrackerCompactWidgetProvider` (2x2), `FoodTrackerWideWidgetProvider` (4x2), `FoodTrackerStreakWidgetProvider` (2x2), `FoodTrackerActionsWidgetProvider` (2x2) y `FoodTrackerFastingWidgetProvider` (2x2).
- `HomeWidgetService`, `HomeWidgetStrings` y `HomeWidgetSyncAdapter` sincronizan datos y textos vía `SharedPreferences` y `home_widget`; los totales de los widgets se calculan siempre para el día actual con `DateTime.now()`, aislando la navegación histórica de la UI.
- Los layouts nativos usan `FrameLayout` y recursos de tema claro/oscuro (`values` y `values-night`) con la misma paleta de macros que Flutter.
- Los deep links `foodtracker://scan_food`, `foodtracker://scan_barcode` y `foodtracker://new_meal` se atienden en `MainActivity` para registrar comidas desde el launcher con un toque.

### ADR-16 · Motor metabólico clínico, prompt maestro y despensa proporcional

- `MetabolicCalculator` (`lib/features/biometrics_weight/services/metabolic_calculator.dart`) implementa Mifflin-St Jeor para TMB y TDEE, ajuste por actividad y pasos, y Peso Corporal Ajustado para IMC ≥ 30; distribuye macronutrientes con proteína objetivo, grasa mínima y carbohidratos de balance.
- `MetabolicPromptGenerator` (`lib/features/biometrics_weight/services/metabolic_prompt_generator.dart`) sintetiza el prompt maestro; `MasterPromptBottomSheet` y `MasterPromptBentoTrigger` (`lib/features/settings_profile/widgets/profile/`) permiten verlo, editarlo, copiarlo y restaurarlo.
- `PantryItem` (`lib/features/pantry_inventory/models/pantry_item.dart`) almacena porción de referencia (`servingSize`), unidad y peso de empaque (`packageWeight`), y escala calorías y macros con `toScaledFoodItem(gramsConsumed)`.
- `PantryDao.getPantryPromptContext()` entrega al prompt de IA solo los 40 productos verificados o favoritos más relevantes, con micronutrientes.

### ADR-17 · Asesor longitudinal de patrones alimentarios y recomendaciones modulares

- `DietAdvisorService` (`lib/core/services/ai/diet_advisor_service.dart`) implementa `IDietAdvisorService` (`lib/core/interfaces/diet_advisor_service_interface.dart`) y analiza registros SQLite de 7, 14 o 30 días para detectar patrones de grasas o frituras, déficit de proteína, fibra y exceso de sodio.
- `DietPatternInsight` (`lib/core/models/diet_pattern_insight.dart`) es inmutable, usa patrón Sentinel, serialización completa y `ModelSanitizer`; el servicio mantiene caché en memoria por ventana de días, aplica respaldo determinista sin clave o red y repara JSON truncado con `JsonRepairHelper`.
- `AiDietPatternSheet` (`lib/features/dashboard/widgets/recommendations/ai_diet_pattern_sheet.dart`) presenta el diagnóstico con selector de período, porciones visuales de mano, sustituciones y snacks locales.
- `NutritionalRecommendationService` (`lib/features/dashboard/services/nutritional_recommendation_service.dart`) y los catálogos modulares en `lib/features/dashboard/services/recommendations/` (`breakfast_dish_catalog.dart`, `lunch_dish_catalog.dart`, `dinner_dish_catalog.dart`, `snack_dish_catalog.dart`, `recommendation_dish_catalog.dart`, `recommendation_filter_engine.dart`) alimentan `WhatToEatSheet` con platos ajustados al presupuesto calórico restante.

### ADR-18 · Exportación clínica, notificaciones y actualizador in-app

- `ClinicalPdfExportService` y `ClinicalExcelExportService` (`lib/core/services/export/`) generan reportes tabulares de macros, micronutrientes, promedios y cronología de comidas en `/Documents/FoodTracker`; `ClinicalExportDialog` permite elegir formato.
- `ClinicalShareService` (`lib/core/services/export/clinical_share_service.dart`) usa `MainActivity.kt` para compartir (`ACTION_SEND`) y abrir (`ACTION_VIEW`) archivos con `FileProvider` y `FLAG_GRANT_READ_URI_PERMISSION`.
- `NotificationService` (`lib/core/services/platform/notification_service.dart`) gestiona canales locales para el fin del análisis de comida y alarmas exactas de ayuno con `flutter_local_notifications` y `timezone`.
- `AppUpdateService` (`lib/core/services/platform/app_update_service.dart`) consulta GitHub Releases (`fetchReleases()` con caché TTL de 15 min y fallback offline), compara versiones SemVer y descarga el APK con reanudación (`Range`, `HTTP 206`, archivo `.apk.part` y renombrado atómico); `AppInstallerService` envía la instalación por el `MethodChannel("com.victorengineer.foodtracker/app_installer")`. `InAppUpdateDialog` y `ChangelogTimelineView` (`lib/features/settings_profile/changelog_timeline.view.dart`) muestran secciones colapsables y línea de tiempo desde GitHub.

### ADR-19 · Reglas de cruce entre slices

- Las slices dependen de `lib/core/` (puertos, interfaces, servicios, modelos compartidos, errores, componentes) y de `lib/l10n/`; la infraestructura concreta se resuelve en los adaptadores y en `service_locator.dart`.
- `lib/core/adapters/` y `lib/core/database/` conocen únicamente modelos de dominio de las slices; nunca importan vistas ni controladores. `lib/core/services/` contiene motores técnicos sin estado de presentación.
- La persistencia tiene un único punto de escritura: `DatabaseService` y sus DAOs detrás de `IDatabasePort`. Ninguna slice abre su propia conexión SQLite ni duplica consultas.
- `dashboard/` actúa como compositor de la pantalla principal: consume fachadas, modelos y servicios públicos de otras slices (`food_entry/`, `biometrics_weight/`, `fasting_tracker/`, `pantry_inventory/`, `settings_profile/`) y de `lib/core/`; cada slice conserva la propiedad de su dominio y su persistencia.
- Las actualizaciones reactivas viajan de controlador a vista con `ChangeNotifier`; la finalización de tareas en `AnalysisQueueService` dispara recargas en `DashboardController` y `FoodEntryController`. El código compartido por más de una slice vive en `lib/core/` o `lib/l10n/`.

### ADR-20 · Inferencia multi-proveedor BYOK, caché LRU y telemetría

- `AiInferenceProvider` (`lib/core/models/ai_inference_provider.dart`) y `AiVisionProviderFactory` (`lib/core/services/ai/ai_vision_provider_factory.dart`) abstraen cuatro proveedores: `gemini`, `openRouter`, `openCodeGo` y `openCodeApi`.
- `OpenAiCompatibleRestClient`, `OpenAiCompatibleVisionService` y `OpenAiCompatibleModelService` (`lib/core/services/ai/`) hablan Chat Completions con claves y modelos independientes en `SecureStorageService`; los proveedores no-Gemini omiten `DecisionGateService`.
- `AiResponseCache` (`LRU 32` + TTL con hashes SHA-256 puros en Dart mediante `sha256_util.dart`), `AiCacheTelemetry` (ventana de 100 muestras con lectura de `cachedContentTokenCount` y `prompt_tokens_details.cached_tokens`), `GeminiPayloadCodec` y `AiErrorMapper` unifican caché, telemetría y errores.
- `GeminiCacheService` calcula umbrales por familia (`4096`/`2048`/`32768`), preserva `systemInstruction` y se apoya en el orden determinista de `PantryDao.getPantryPromptContext()`.

### ADR-21 · Shell de navegación, voz Wavelogs y espejo 100 % de pruebas Hexagonal/VSA

- `AppShellView` (`lib/features/dashboard/app_shell.view.dart`) aloja `VeFloatingBottomDock` (`lib/core/ui/components/ve_floating_bottom_dock.dart`, 4 pestañas con `IndexedStack` perezoso).
- `WavelogsBottomSheet` (`lib/features/dashboard/widgets/voice/wavelogs_bottom_sheet.dart`) usa `IVoiceAudioRecorder` (`lib/features/dashboard/services/voice_audio_recorder_service.dart`) conectado al canal nativo Android `VoiceRecorderHandler.kt` (`com.victorengineer.foodtracker/voice_recorder`, `MediaRecorder` AAC 16 kHz / 32 kbps, límite 180 s / 2 MB, permiso runtime `RECORD_AUDIO` y degradación limpia si se deniega).
- **Arquitectura de pruebas y CI/CD:** las carpetas horizontales legadas fueron eliminadas; `test/` es ahora un espejo completo de `lib/` (`test/app/`, `test/core/{database,di,errors,models,services/*,ui}/`, `test/features/<slice>/{controllers,models,services,screens,widgets}/`, `test/l10n/`, `test/support/`), junto con las `7` suites Canonical Triad co-localizadas en `lib/features/*/*_test.dart` (`916/916 PASS` en CI en `v1.8.2`).

### ADR-22 · SQLite v6, persistencia multi-imagen, mantenimiento WAL y precisión de inferencia

- `DatabaseConnectionFactory` abre SQLite en versión `6` con `PRAGMA busy_timeout = 5000;`: tabla `meal_images` (`ON DELETE CASCADE`, índice `(meal_id, sort_order)`), columna `meals.date_key` indexada, `analysis_queue` integrada en `DatabaseSchema` con `extra_image_paths` e índice `(status, created_at)`, columna `pantry_items.search_text` con backfill e índice `idx_pantry_search_text`, índices únicos parciales `idx_fasting_logs_single_active` e `idx_dishware_single_default` (con deduplicación previa y guardas de existencia en `FastingDao`/`DishwareDao`), migraciones parciales seguras (`_tableExists`), escapado `LIKE` (`ESCAPE '\'`) en `PantryDao` y caché `Expando` de columnas (sin cachear tablas vacías). Total: 10 tablas y 21 índices.
- `TextNormalizer` (`lib/core/utils/text_normalizer.dart`) normaliza tildes/diacríticos y tokeniza búsquedas locales en `PantryDao` y en `BackupSnapshotHelper.restoreSnapshot`. `MealDao.getDailyMacroAggregates(start, end)` entrega agregados diarios `DailyMacroAggregate` (`lib/core/models/daily_macro_aggregate.dart`) con rangos seguros ante cambios de horario (DST) y `getMealsOlderThanWithImages` incluye filas huérfanas de `meal_images` (`OR EXISTS`).
- `DatabaseMaintenanceHelper` (`lib/core/database/daos/database_maintenance_helper.dart`) ejecuta `wal_checkpoint(TRUNCATE)` antes y después de `VACUUM`, `PRAGMA optimize` y `PRAGMA quick_check`; `DatabaseMaintenanceCard` muestra pills de tamaño WAL e integridad y un botón para limpiar `CorrectionMemoryService`.
- `IVisionModelProvider`, `IAiVisionPort` y `GeminiAiVisionAdapter` exponen `bool highDetail = false` para evitar doble recompresión `768 <-> 1024 px` en `AnalysisQueueService` (que conserva `rawImageBytes` tras `waitingConfirmation`, valida estado en `confirmAndAnalyze` y limpia buffers en `catch`/`dismissTask`). `GeminiResilienceHelper.multiAngleFrameLabel` intercala etiquetas posicionales antes de cada ángulo en `GeminiVisionService` y `OpenAiCompatibleVisionService`.
- `AnalysisQueueService` y `MealDetailActions` consumen `DatabaseService.instance.getRelevantPantryPromptContext(contextHint: ...)` para priorizar ítems de despensa coincidentes con la comida actual. `MealBreakdownCodec` (`lib/features/food_entry/models/meal_breakdown_codec.dart`) centraliza codificación/decodificación de `aiBreakdownJson` con paridad total respecto a `MealTelemetry.parse`.
- `AnalysisQueueService` guarda los 2–3 ángulos en disco antes de invocar la IA y localiza todas sus etapas vía `AppLocalizations`. `MealDetailView` integra `MealReasoningSection` (`MealTelemetry.parse`, `MealAiValidationChips`, `MealReasoningCard` colapsable y `AtwaterValidator.validateItems`), `MealAiReanalyzeButton` (reanálisis estándar y HD) y difiere `recordCorrection` hasta `_saveMeal()`.
- `MealImageCard` y `FoodImageViewerScreen` renderizan carrusel `PageView` con badge `1/3` y `TransformationController` con bloqueo de scroll cuando el zoom supera `1.01`.

### ADR-23 · Procesamiento on-device, SQLite v8, ML Kit bundled y R8 (`v1.10.0`)

- **SQLite v8 (`database_schema_v8.dart`):** migración idempotente `7 -> 8` añadiendo `barcode_cache`, `food_correction_memory` (Welford `avg_grams`/`m2`/`count` + densidad verificada por 100g) y `ai_cache`, más columnas `meal_items.estimated_grams` y `meals.image_dhash` (índice parcial `idx_meals_image_dhash`), `PRAGMA temp_store = MEMORY`, `PRAGMA cache_size = -8000`, drop de índices duplicados (`idx_meals_date_type`, `idx_fasting_logs_active`, `idx_calibrated_dishware_default`), `txn.batch()` en `upsertMeal`, `getDistinctMealDates` index-only, `getReferencedImagePaths()` e `includeImages: false` en exportaciones.
- **Fast-path JPEG y deduplicación perceptual:** `JpegHeaderReader` evita decodificaciones redundantes inspeccionando marcadores `SOF`/EXIF `0x0112`; `_compressedCache` reutiliza bytes en RAM en `AnalysisQueueService`; `ImageQualityAnalyzer` calcula calidad (resolución, luminancia, *Variance of Laplacian*) y `dHash` 64-bit dentro de `ImageProcessingService.compressAndAnalyzeAsync` para ofrecer reutilización de 0 tokens.
- **IA resiliente, caché persistente y `DietAdvisor` determinista:** `skipDecisionGate` corrige el bypass real en redes medidas y reanálisis de `MealDetailView`; `AiPersistentCache` + `VisionCacheHelper` (`L1 + L2`) y `GeminiCacheService` persisten firmas y respuestas en SQLite/`SharedPreferences` (incl. `/models` por 24h); `DietAdvisorDeterministicBuilder` entrega diagnóstico local `<10 ms / 0 tokens` y deja la síntesis LLM (`thinkingLevel: 'OFF'`, `maxOutputTokens: 1024`) bajo acción explícita; `SecureStorageService` añade caché en memoria concurrente y separa preferencias no secretas en `SharedPreferences`.
- **Android nativo, ML Kit bundled y R8:** `ImageTransformHandler.kt` (`BitmapFactory` + `ExifInterface`), `VoiceRecorderHandler.kt` en `ExecutorService`, `MediaStoreHandler.kt` (pool de 2 hilos + borrado API 29+), `AnalysisForegroundService.kt` (`WIFI_MODE_FULL` + `PendingIntent` cacheado), `SpeechRecognizerHandler.kt` (voz en 2 etapas `EXTRA_PREFER_OFFLINE` + `LocalSpeechMealParser`), `MlKitHandler.kt` + `BarcodeScannerActivity.kt` (`com.google.mlkit:text-recognition:16.0.1`, `barcode-scanning:17.3.0`, CameraX 1.3.4, 100 % offline desde el arranque) y R8 (`minifyEnabled true`, `shrinkResources true`, `minSdk = 23`, `proguard-rules.pro`).
- **Exports en isolate y updater seguro:** PDF/CSV/`ChangelogParser` ejecutan en `Isolate.run` con `RegExp` hoisteadas; `AppUpdateService` / `ReleasesCacheStore` implementan `ETag`/`If-None-Match` (`304`), SHA-256 en streaming, poda de APKs viejos y cierre de `http.Client`.

## Flujos clave

1. **Captura → análisis → persistencia:** cámara o galería (1 foto o 2–3 ángulos) → persistencia inmediata de la foto → `AnalysisQueueService` (cola en memoria + `analysis_queue`) → `ImageProcessingService` (EXIF, 768 px, anti-recompresión) → `DecisionGateService` (`POST /v1beta/decisions`) → `GeminiVisionService` vía `GeminiRestClient` (`/v1beta`) → `MealAnalysisResult` → confirmación del usuario → transacción SQLite atómica y sincronización de widgets.
2. **Importación de respaldo:** selector SAF (`file_picker`) → `BackupNormalizer` en `Isolate.run` → reparación y mapeo de claves → `BackupService` escribe con `txn.batch()` → refresco reactivo de controladores.
3. **Exportación clínica:** `MetricsView` → `ClinicalExportDialog` → `ClinicalPdfExportService` o `ClinicalExcelExportService` → `ClinicalShareService` para compartir o abrir el archivo.

## Referencias

- [Visión general del proyecto](../project_overview.md)
- [Changelog](../CHANGELOG.md)
- [Especificación de API y Datos](./api_spec.md)
- [Sistema de Diseño](./design_system.md)
