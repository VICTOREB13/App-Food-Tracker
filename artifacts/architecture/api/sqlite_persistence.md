---
title: "Persistencia Local SQLite v8 y Puertos"
tipo: api_spec
estado: activo
fecha: 2026-12-27
tags: [api_spec, sqlite, puertos, adaptadores, modelos, respaldo, localizacion]
---

# Persistencia Local SQLite v8 y Puertos

Victor Engineer - Food Tracker es una aplicación **local-first**: todo el estado de negocio vive en SQLite local. Este dominio fija el esquema relacional, los modelos inmutables, los puertos y adaptadores hexagonales y los contratos internos de persistencia, respaldo y localización.

Documentos relacionados: [Índice de API](../api_spec.md) · [Arquitectura](../architecture.md) · [Visión general](../../project_overview.md).

## Modelos

### 1. Esquema relacional SQLite (versión 8)

`DatabaseConnectionFactory` (`lib/core/database/daos/database_connection_factory.dart`) abre `app_food_tracker.db` en el directorio de documentos de la app (escritorio con `sqflite_common_ffi`; móvil con `getDatabasesPath` y respaldo en documentos), en versión 8 de esquema (`database_schema_v8.dart`), y ejecuta los pragmas `busy_timeout = 5000`, `journal_mode = WAL`, `synchronous = NORMAL`, `foreign_keys = ON`, `temp_store = MEMORY` y `cache_size = -8000`. Las consultas por fecha usan rangos DST-safe `[startOfDay, nextDayStart)` y los DAOs propagan excepciones reales.

`DatabaseSchema` (`lib/core/database/daos/database_schema.dart`) y `database_schema_v8.dart` definen 13 tablas (sumando `barcode_cache`, `food_correction_memory` y `ai_cache`), columnas `meal_items.estimated_grams` y `meals.image_dhash` (índice parcial `idx_meals_image_dhash`) y eliminan los índices duplicados `idx_meals_date_type`, `idx_fasting_logs_active` y `idx_calibrated_dishware_default`:

```sql
CREATE TABLE IF NOT EXISTS meals (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  meal_type TEXT NOT NULL,
  date TEXT NOT NULL,
  image_path TEXT,
  date_key TEXT,
  calories REAL NOT NULL,
  protein REAL NOT NULL,
  carbs REAL NOT NULL,
  fat REAL NOT NULL,
  fiber REAL NOT NULL DEFAULT 0.0,
  sodium REAL NOT NULL DEFAULT 0.0,
  sugar REAL NOT NULL DEFAULT 0.0,
  notes TEXT,
  ai_breakdown_json TEXT
);

CREATE TABLE IF NOT EXISTS meal_items (
  id TEXT PRIMARY KEY,
  meal_id TEXT NOT NULL,
  name TEXT NOT NULL,
  calories REAL NOT NULL,
  protein REAL NOT NULL,
  carbs REAL NOT NULL,
  fat REAL NOT NULL,
  fiber REAL NOT NULL DEFAULT 0.0,
  sodium REAL NOT NULL DEFAULT 0.0,
  sugar REAL NOT NULL DEFAULT 0.0,
  FOREIGN KEY (meal_id) REFERENCES meals (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS pantry_items (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  brand TEXT,
  category TEXT,
  calories REAL NOT NULL,
  protein REAL NOT NULL,
  carbs REAL NOT NULL,
  fat REAL NOT NULL,
  serving_size REAL DEFAULT 100.0,
  serving_unit TEXT DEFAULT 'g',
  package_weight REAL,
  expiration_date TEXT,
  stock_quantity REAL,
  fiber REAL DEFAULT 0.0,
  sodium REAL DEFAULT 0.0,
  sugar REAL DEFAULT 0.0,
  barcode TEXT,
  nutrition_label_image_path TEXT,
  is_verified_by_user INTEGER DEFAULT 0,
  match_keywords TEXT,
  is_favorite INTEGER NOT NULL DEFAULT 0,
  search_text TEXT
);

CREATE TABLE IF NOT EXISTS weight_logs (
  id TEXT PRIMARY KEY,
  date TEXT NOT NULL,
  weight REAL NOT NULL,
  notes TEXT
);

CREATE TABLE IF NOT EXISTS user_profile (
  id TEXT PRIMARY KEY,
  name TEXT,
  age INTEGER NOT NULL,
  gender TEXT NOT NULL,
  height REAL NOT NULL,
  weight REAL NOT NULL,
  activity_level TEXT NOT NULL,
  body_goal TEXT NOT NULL,
  estimated_steps INTEGER NOT NULL DEFAULT 8000,
  bmr REAL NOT NULL,
  tdee REAL NOT NULL,
  target_calories REAL NOT NULL,
  target_protein REAL NOT NULL,
  target_carbs REAL NOT NULL,
  target_fat REAL NOT NULL,
  master_prompt TEXT,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS calibrated_dishware (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  diameter_cm REAL NOT NULL,
  depth_cm REAL DEFAULT 0.0,
  shape TEXT NOT NULL DEFAULT 'circle',
  is_default INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS meal_templates (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  meal_type TEXT NOT NULL,
  calories REAL NOT NULL,
  protein REAL NOT NULL,
  carbs REAL NOT NULL,
  fat REAL NOT NULL,
  fiber REAL DEFAULT 0.0,
  sodium REAL DEFAULT 0.0,
  sugar REAL DEFAULT 0.0,
  items_json TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS fasting_logs (
  id TEXT PRIMARY KEY,
  start_time TEXT NOT NULL,
  target_hours REAL NOT NULL DEFAULT 16.0,
  end_time TEXT,
  is_active INTEGER NOT NULL DEFAULT 1,
  notes TEXT
);

CREATE TABLE IF NOT EXISTS meal_images (
  id TEXT PRIMARY KEY,
  meal_id TEXT NOT NULL,
  image_path TEXT NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0,
  angle_label TEXT,
  created_at TEXT NOT NULL,
  FOREIGN KEY (meal_id) REFERENCES meals (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS analysis_queue (
  id TEXT PRIMARY KEY,
  image_path TEXT NOT NULL,
  extra_image_paths TEXT,
  meal_type TEXT NOT NULL,
  date TEXT NOT NULL,
  status TEXT NOT NULL,
  progress REAL NOT NULL DEFAULT 0.0,
  stage TEXT NOT NULL DEFAULT 'En cola',
  error TEXT,
  result_meal_id TEXT,
  created_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_meals_date ON meals(date);
CREATE INDEX IF NOT EXISTS idx_meals_date_key ON meals(date_key);
CREATE INDEX IF NOT EXISTS idx_meals_image_path ON meals(image_path) WHERE image_path IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_meals_meal_type ON meals(meal_type);
CREATE INDEX IF NOT EXISTS idx_meals_date_type ON meals(date, meal_type);
CREATE INDEX IF NOT EXISTS idx_meal_items_meal_id ON meal_items(meal_id);
CREATE INDEX IF NOT EXISTS idx_meal_images_meal_order ON meal_images(meal_id, sort_order);
CREATE INDEX IF NOT EXISTS idx_analysis_queue_status_created ON analysis_queue(status, created_at);
CREATE INDEX IF NOT EXISTS idx_pantry_name ON pantry_items(name COLLATE NOCASE);
CREATE INDEX IF NOT EXISTS idx_pantry_brand ON pantry_items(brand COLLATE NOCASE);
CREATE INDEX IF NOT EXISTS idx_pantry_barcode ON pantry_items(barcode);
CREATE INDEX IF NOT EXISTS idx_pantry_category ON pantry_items(category);
CREATE INDEX IF NOT EXISTS idx_pantry_favorite ON pantry_items(is_favorite);
CREATE INDEX IF NOT EXISTS idx_pantry_search_text ON pantry_items(search_text);
CREATE INDEX IF NOT EXISTS idx_weight_logs_date ON weight_logs(date);
CREATE INDEX IF NOT EXISTS idx_calibrated_dishware_default ON calibrated_dishware(is_default);
CREATE UNIQUE INDEX IF NOT EXISTS idx_dishware_single_default ON calibrated_dishware(is_default) WHERE is_default = 1;
CREATE INDEX IF NOT EXISTS idx_meal_templates_meal_type ON meal_templates(meal_type);
CREATE INDEX IF NOT EXISTS idx_fasting_logs_start ON fasting_logs(start_time);
CREATE INDEX IF NOT EXISTS idx_fasting_logs_active ON fasting_logs(is_active);
CREATE UNIQUE INDEX IF NOT EXISTS idx_fasting_logs_single_active ON fasting_logs(is_active) WHERE is_active = 1;
```

**Migraciones incrementales (`DatabaseSchema.onUpgrade`):**

- `oldVersion < 2`: crea `weight_logs`, `user_profile` e `idx_weight_logs_date`.
- `oldVersion < 3`: agrega `fiber`, `sodium`, `sugar` a `meals` y `meal_items`; agrega `serving_size`, `serving_unit`, `fiber`, `sodium`, `sugar`, `barcode`, `nutrition_label_image_path`, `is_verified_by_user`, `match_keywords` a `pantry_items`; crea `calibrated_dishware`, `meal_templates`, `fasting_logs` y sus índices.
- `oldVersion < 4`: agrega `package_weight`, `expiration_date`, `stock_quantity` a `pantry_items`.
- `oldVersion < 5`: agrega `meals.date_key` con backfill, crea `meal_images` e integra `analysis_queue` con `extra_image_paths` e índices nuevos (`_tableExists` protege esquemas parciales; `Expando` cachea metadatos de columnas y se invalida al finalizar `onUpgrade`).
- `oldVersion < 6`: agrega `pantry_items.search_text` con backfill vía `TextNormalizer.buildPantrySearchText` e índice `idx_pantry_search_text`; deduplica filas y crea los índices únicos parciales `idx_fasting_logs_single_active` e `idx_dishware_single_default`.

**Persistencia de comidas, agregados SQL y mantenimiento:** `MealDao.upsertMeal` (`lib/core/database/daos/meal_dao.dart`) hace upsert de `meals`, `meal_items` y `meal_images` (`sort_order` 0..n) en una transacción; las lecturas hidratan `extraImagePaths` por lotes (`WHERE meal_id IN (...)` en bloques de 500) sin N+1. `MealDao.getMealsOlderThanWithImages` incluye comidas con filas huérfanas en `meal_images` (`OR EXISTS`) y `MealDao.getDailyMacroAggregates(start, end)` devuelve `List<DailyMacroAggregate>` con rango seguro ante DST (`day + 1`). `PantryDao.getPantryItems` normaliza tildes con `TextNormalizer` y escapa `\`, `%` y `_` con `ESCAPE '\'`. `FastingDao` y `DishwareDao` validan existencia antes de limpiar flags activos/por defecto dentro de transacción. `DatabaseMaintenanceHelper` ejecuta `wal_checkpoint(TRUNCATE)` antes y después de `VACUUM`, `PRAGMA optimize`, `runQuickCheck()` y reporta `wal_size_bytes`, `wal_size_kb` y `quick_check_ok` en `getDatabaseStats()`. `meals.ai_breakdown_json` (gestionado por `MealBreakdownCodec`) conserva `porcentaje_certeza`, `margen_error_kcal`, `is_partial`, `model_used`, `is_fallback`, `thinking_level`, `razonamiento_volumetrico`, `decision_gate_fail_open` y `decision_gate_reason`.

### 2. Modelos de dominio inmutables

Los modelos se construyen con validación y saneamiento mediante `ModelSanitizer` (`lib/core/models/model_sanitizer.dart`): truncado de cadenas, límites numéricos y sentinel para `copyWith` con campos anulables.

| Modelo | Archivo | Campos y notas clave |
| --- | --- | --- |
| `Meal` | `lib/features/food_entry/models/meal.dart` | `id`, `name`, `mealType`, `date`, `dateKey`, `imagePath`, `extraImagePaths`, `allImagePaths`, `calories`, `protein`, `carbs`, `fat`, `fiber`, `sodium`, `sugar`, `notes`, `aiBreakdownJson`. Tipos válidos: `Desayuno`, `Almuerzo`, `Cena`, `Snack`. Expone `items`, `isPartial`, `modelUsed`, `isFallback`, `thinkingLevel`. |
| `MealImage` | `lib/features/food_entry/models/meal_image.dart` | `id`, `mealId`, `imagePath`, `sortOrder`, `angleLabel`, `createdAt`. Mapeo `meal_images` (`ON DELETE CASCADE`). |
| `DailyMacroAggregate` | `lib/core/models/daily_macro_aggregate.dart` | `dateKey`, `mealCount`, `calories`, `protein`, `carbs`, `fat`, `fiber`, `sodium`, `sugar`. Agregado diario calculado en SQLite. |
| `BackupMetadata` | `lib/features/data_backup/data_backup.model.dart` | Metadatos de exportación/importación v3 con `mealsCount`, `pantryCount`, `weightLogsCount`, `hasUserProfile`, `mealImagesCount`, `fastingLogsCount`, `dishwareCount` y `templatesCount`. |
| `FoodItem` | `lib/features/food_entry/models/food_item.dart` | `id`, `name`, `estimatedGrams`, `calories`, `protein`, `carbs`, `fat`, `fiber`, `sodium`, `sugar`, `visualJustification`. Gramos entre 0 y 50000. |
| `MealAnalysisResult` | `lib/features/food_entry/models/meal_analysis_result.dart` | `dishName`, `items`, totales de macros y micronutrientes, `rawJson`, `confidencePercentage`, `calorieErrorMargin`, `isPartial`, `modelUsed`, `isFallback`, `thinkingLevel`, `reasoning`. Parsea con `fromJsonString` y repara JSON truncado con `JsonRepairHelper`. |
| `PantryItem` | `lib/features/pantry_inventory/models/pantry_item.dart` | `id`, `name`, `brand`, `category`, macros por porción, `servingSize`, `servingUnit`, `packageWeight`, `fiber`, `sodium`, `sugar`, `barcode`, `nutritionLabelImagePath`, `isVerifiedByUser`, `matchKeywords`, `isFavorite`, `expirationDate`, `stockQuantity`. `toSqliteMap()` y `toJson()`. |
| `UserProfile` | `lib/features/settings_profile/models/user_profile.dart` | `id`, `name`, `age`, `gender`, `height`, `weight`, `activityLevel`, `bodyGoal`, `estimatedSteps` (por defecto 8000), `bmr`, `tdee`, `targetCalories`, `targetProtein`, `targetCarbs`, `targetFat`, `masterPrompt`, `updatedAt`. |
| `WeightLog` | `lib/features/biometrics_weight/models/weight_log.dart` | `id`, `date`, `weight` (0.1 a 500 kg), `notes`. `toSqliteMap()`. |
| `CalibratedDishware` | `lib/features/food_entry/models/calibrated_dishware.dart` | `id`, `name`, `diameterCm` (1 a 100), `depthCm` (0 a 50), `shape` (por defecto `circle`), `isDefault`, `createdAt`. |
| `MealTemplate` | `lib/features/food_entry/models/meal_template.dart` | `id`, `name`, `mealType`, macros y micronutrientes, `items` (`List<FoodItem>`), `createdAt`. Serializa `items_json`. |
| `FastingLog` | `lib/features/fasting_tracker/models/fasting_log.dart` | `id`, `startTime`, `targetHours` (1 a 168, por defecto 16.0), `endTime`, `isActive`, `notes`. |
| `AnalysisTask` | `lib/core/models/analysis_task.dart` | Estado `AnalysisStatus` (`queued`, `processing`, `waitingConfirmation`, `completed`, `failed`). Incluye `extraFrameBytes`, `dishwareDiameterCm`, `dishDepthCm`, `dishShape`, `decisionResult`, `forceAnalyze`, `isPartial`, `resultMeal`, `progress`, `stage`. `isMultiAngle` es verdadero si `extraFrameBytes` no está vacío. |
| `DecisionGateResult` | `lib/core/interfaces/decision_gate_service_interface.dart` | `isFood`, `imageQuality`, `dishComplexity`, `mealCategory`, `failOpen`, `reason`. `failOpen()` usa `isFood=true`, calidad `high`, complejidad `medium`, categoría `meal`. `isPass` exige `isFood` y calidad distinta de `low`; `recommendedThinkingLevel` mapea `simple` a `LOW`, `medium` a `MEDIUM`, `complex`/`high` a `HIGH`, `extreme` a `XHIGH` (por defecto `MEDIUM`). |
| `DietPatternInsight` | `lib/core/models/diet_pattern_insight.dart` | `daysAnalyzed`, `fatInsight`, `proteinInsight`, `fiberInsight`, `sodiumInsight`, `visualHandMenu`, `suggestedSwaps`, `generalSummary`, `analyzedAt`. Fábrica `fallback(days: ...)`. |
| `DailyGoals` | `lib/core/models/daily_goals.dart` | Límites diarios con valores por defecto `calories=2000`, `protein=140`, `carbs=220`, `fat=65`; rangos de saneamiento 500–10000 kcal y 10–1000 g. |
| `StorageMode` | `lib/core/models/storage_mode.dart` | Enum `public` (galería pública `/Pictures/FoodTracker`) y `private` (directorio privado de la app). |
| `UsdaFoodItem` | `lib/core/models/usda_food_item.dart` | `fdcId`, `description`, `brandOwner`, `brandName`, `gtinUpc`, `dataType`, `servingSize`, `servingSizeUnit`, `householdServingFullText`, `category`, macros, `fiber`, `sodium`, `calcium`, `iron`, `vitaminA`, `vitaminC`. Métodos `fromFdcJson`/`fromJson`, `toPantryItem({isFavorite})`, `toFoodItem({estimatedGrams, visualJustification, nutrientsPer100g})`. |
| `GitHubReleaseModel` | `lib/core/models/github_release_model.dart` | Metadatos de la última release de GitHub (`tag_name`, notas, activos y URL de descarga del APK) con `fromJson`. |
| `GeminiModelInfo` | `lib/core/models/gemini_model_info.dart` | `name`, `displayName`, `description`, `isRecommended`, `recommendationLabel`, `inputTokenLimit`, `outputTokenLimit`. |

### 3. Puertos y adaptadores hexagonales

La inyección de dependencias se centraliza en `getIt` (`lib/core/di/service_locator.dart`) con `setupServiceLocator({isTesting})` y `resetServiceLocator()`. Cada puerto de `lib/core/ports/` tiene su adaptador en `lib/core/adapters/`:

| Puerto | Contrato principal | Adaptador |
| --- | --- | --- |
| `IDatabasePort` (`lib/core/ports/database_port.dart`) | `database`, `init()`, `executeVacuum()`, `getDatabaseStats()`, getters `mealDao`, `weightLogDao`, `userProfileDao`, `pantryDao`, `dishwareDao`, `mealTemplateDao`, `fastingDao`; CRUD con variantes `Result<..., DatabaseFailure>`; `getPantryPromptContext()`; `getPantryItems({query, category, onlyFavorites})`; `getMealsOlderThanWithImages(...)`. | `SqfliteDatabaseAdapter` (`lib/core/adapters/sqflite_database_adapter.dart`) |
| `IAiVisionPort` (`lib/core/ports/ai_vision_port.dart`) | `analyzeMealPhoto` (con `highDetail = false`), `reanalyzeWithIngredientSubstitution`, `analyzeSpeechMeal`, `analyzeVideoFramesMeal` (con `highDetail = false`), `reanalyzeMealWithPrompt`, `formatUserFriendlyError`. | `GeminiAiVisionAdapter` (`lib/core/adapters/gemini_ai_vision_adapter.dart`) |
| `INutritionCatalogPort` (`lib/core/ports/nutrition_catalog_port.dart`) | `lookupBarcode(barcode, {apiKey})` devuelve `BarcodeLookupResult?`; `fetchProductByBarcode(barcode, {apiKey})` devuelve `PantryItem?`; `searchUsdaFoods(query, {pageSize=25, apiKey})`; `fetchUsdaItemByBarcode(barcode, {apiKey})`; `fetchOpenFoodFactsProduct(barcode)`; `lastRemainingRequests`. | `NutritionCatalogAdapter` (`lib/core/adapters/nutrition_catalog_adapter.dart`) |
| `ISecureStoragePort` (`lib/core/ports/secure_storage_port.dart`) | `read`, `write`, `delete`, `containsKey`, `deleteAll`; accesos get/set/delete de clave Gemini, modelo seleccionado, clave USDA, prompt maestro y onboarding; `getDailyGoals`/`setDailyGoals`; `getStorageMode`/`setStorageMode`. | `EncryptedStorageAdapter` (`lib/core/adapters/encrypted_storage_adapter.dart`) |
| `IAppWidgetSyncPort` (`lib/core/ports/app_widget_sync_port.dart`) | Envuelve `HomeWidgetService`: `isPlatformSupported`, `currentLocale`, `setActiveLocale`, `init({onDeepLink})`, `setDeepLinkHandler`, `handleDeepLink` y sincronización de datos. | `HomeWidgetSyncAdapter` (`lib/core/adapters/home_widget_sync_adapter.dart`) |

**Interfaces de servicio relevantes (`lib/core/interfaces/`):**

- `IVisionModelProvider` (`lib/core/interfaces/vision_model_provider_interface.dart`) ← `GeminiVisionService` (`lib/core/services/ai/gemini_vision_service.dart`). Espeja `IAiVisionPort` salvo `reanalyzeMealWithPrompt` y `formatUserFriendlyError`.
- `IDecisionGateService` (`lib/core/interfaces/decision_gate_service_interface.dart`) ← `DecisionGateService` (`lib/core/services/ai/decision_gate_service.dart`).
- `IDietAdvisorService` (`lib/core/interfaces/diet_advisor_service_interface.dart`) ← `DietAdvisorService` (`lib/core/services/ai/diet_advisor_service.dart`).
- `INutritionLabelScannerService` (`lib/core/interfaces/nutrition_label_scanner_service_interface.dart`) ← `NutritionLabelScannerService` (`lib/core/services/nutrition/nutrition_label_scanner_service.dart`).
- `IOfflineFoodEstimatorService` (`lib/core/interfaces/offline_food_estimator_service_interface.dart`) ← `OfflineFoodEstimatorService` (`lib/features/food_entry/services/offline_food_estimator_service.dart`), catálogo embebido de más de 50 alimentos base sin consumo de tokens.
- `IDatabaseService` (`lib/core/interfaces/database_service_interface.dart`) ← `DatabaseService` (`lib/core/database/database_service.dart`).
- `IAppUpdateService` (`lib/core/interfaces/app_update_service_interface.dart`) ← `AppUpdateService` (`lib/core/services/platform/app_update_service.dart`).
- `IAppInstallerService` (`lib/core/interfaces/app_installer_service_interface.dart`) ← `AppInstallerService` (`lib/core/services/platform/app_installer_service.dart`).
- `INotificationService` (`lib/core/interfaces/notification_service_interface.dart`) ← `NotificationService` (`lib/core/services/platform/notification_service.dart`).
- `IClinicalPdfExportService` (`lib/core/interfaces/clinical_pdf_export_service_interface.dart`) ← `ClinicalPdfExportService` (`lib/core/services/export/clinical_pdf_export_service.dart`).
- `IClinicalExcelExportService` (`lib/core/interfaces/clinical_excel_export_service_interface.dart`) ← `ClinicalExcelExportService` (`lib/core/services/export/clinical_excel_export_service.dart`).
- DAOs (`lib/core/interfaces/daos_interfaces.dart`, `lib/core/interfaces/dishware_dao_interface.dart`, `lib/core/interfaces/meal_template_dao_interface.dart`, `lib/core/interfaces/fasting_dao_interface.dart`) implementados en `lib/core/database/daos/` (`meal_dao.dart`, `pantry_dao.dart`, `weight_log_dao.dart`, `user_profile_dao.dart`, `dishware_dao.dart`, `meal_template_dao.dart`, `fasting_dao.dart`).

### 4. Contratos internos de persistencia y servicios

#### 4.1 Claves seguras y preferencias

`SecureStorageService` (`lib/core/services/storage/secure_storage_service.dart`) almacena en almacenamiento cifrado las claves `gemini_api_key`, `gemini_selected_model`, `gemini_thinking_level`, `gemini_max_output_tokens`, `usda_api_key`, `has_completed_onboarding`, `user_master_prompt`, `daily_goals_json` y `storage_mode`. `ThemeManager` (`lib/core/services/theme/theme_manager.dart`) usa `SharedPreferences` con la clave `preferred_theme_mode` (`dark` por defecto, `light`, `system`).

#### 4.2 Respaldo JSON local (esquema v3)

`DataBackupController` (`lib/features/data_backup/data_backup.controller.dart`), `BackupService` y `BackupSnapshotHelper` (`lib/features/data_backup/services/backup_snapshot_helper.dart`) exportan las 8 tablas de negocio en un archivo `food_tracker_backup_yyyyMMdd_HHmmss.json` en `/storage/emulated/0/Download/FoodTrackerBackups` en Android o en el subdirectorio `backups` de documentos en otras plataformas.

```json
{
  "app": "Victor Engineer Food Tracker",
  "version": "3.0.0",
  "schema_version": 3,
  "export_date": "2026-12-23T10:00:00.000",
  "meals_count": 0,
  "meal_images_count": 0,
  "pantry_count": 0,
  "weight_logs_count": 0,
  "has_user_profile": false,
  "fasting_logs_count": 0,
  "calibrated_dishware_count": 0,
  "meal_templates_count": 0,
  "meals": [],
  "meal_images": [],
  "pantry_items": [],
  "weight_logs": [],
  "user_profile": null,
  "fasting_logs": [],
  "calibrated_dishware": [],
  "meal_templates": []
}
```

La restauración normaliza el archivo en segundo plano con `Isolate.run(() => BackupNormalizer.decodeAndNormalize(raw))` (`lib/features/data_backup/services/backup_normalizer.dart`). El normalizador repara JSON truncado, traduce claves legadas en español, elimina spreads crudos `...i` en registros v3 para evitar fugas de alias camelCase y mantiene compatibilidad con v1/v2/v3. `BackupSnapshotHelper.restoreSnapshot` ejecuta una única transacción SQLite con `txn.batch()` y `ConflictAlgorithm.replace`, filtrando columnas contra el esquema real, preservando `meal_images` en respaldos v1/v2 o reemplazándolas tras validar FK en v3 (saneando `id` vacíos), reconstruyendo `meal_items` bajo `foreign_keys = ON`, garantizando un único `fasting_logs.is_active = 1` y un único `calibrated_dishware.is_default = 1`, y poblando `pantry_items.search_text` vía `TextNormalizer.buildPantrySearchText`. Reporta `imported_meals`, `imported_meal_images`, `imported_pantry`, `imported_weight_logs`, `imported_user_profile`, `imported_fasting_logs`, `imported_dishware` e `imported_templates`. `DataBackupController.repairTruncatedJson` expone la reparación manual.

#### 4.3 Localización

`AppLocalizations` (`lib/l10n/app_localizations.dart`) es 100 % Dart puro, con locales `es` y `en` y dominios en `lib/l10n/domains/`, `lib/l10n/es/` y `lib/l10n/en/`. Las claves canónicas de tipo de comida (`Desayuno`, `Almuerzo`, `Cena`, `Snack`) permanecen invariantes en SQLite y se traducen solo en presentación.

## Endpoints

### Estado local-first: sin servidor HTTP/RPC expuesto

La aplicación **no expone ningún servidor HTTP ni RPC entrante** y no publica rutas como `GET /api/...`. Todas las lecturas y escrituras de negocio se resuelven contra SQLite local a través de `IDatabasePort` y sus DAOs. Los contratos de este dominio describen el esquema local, los modelos, los puertos y adaptadores hexagonales y los servicios internos de persistencia; las APIs externas que el cliente consume y los canales nativos de plataforma se documentan en [Gemini REST API y Decision Gate](./gemini_ai.md) y [Servicios Externos y Canales Nativos](./external_services.md).
