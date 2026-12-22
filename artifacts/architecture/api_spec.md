---
title: Especificación de Contrato de Datos y APIs Externas
tipo: api_spec
proyecto: App_Food_Tracker
estado: activo
fecha: 2026-12-21
tags: [proyecto, api, datos, sqlite, puertos, gemini, nutricion, local-first]
---

# Especificación de Contrato de Datos y APIs Externas

Victor Engineer - Food Tracker es una aplicación **local-first**: todo el estado de negocio vive en SQLite local y la red solo se utiliza para servicios externos consumidos bajo demanda (Gemini REST, USDA FoodData Central, Open Food Facts y GitHub Releases). Este documento fija el esquema relacional, los modelos inmutables, los puertos y adaptadores hexagonales y los contratos HTTP consumidos.

Documentos relacionados: [Visión general](../project_overview.md) · [Arquitectura](./architecture.md) · [Sistema de Diseño](./design_system.md).

## Modelos

### 1. Esquema relacional SQLite (versión 4)

`DatabaseConnectionFactory` (`lib/core/database/daos/database_connection_factory.dart`) abre `app_food_tracker.db` en el directorio de documentos de la app (escritorio con `sqflite_common_ffi`; móvil con `getDatabasesPath` y respaldo en documentos), en versión 4 de esquema, y ejecuta los pragmas `journal_mode = WAL`, `synchronous = NORMAL` y `foreign_keys = ON`.

`DatabaseSchema` (`lib/core/database/daos/database_schema.dart`) define 8 tablas y 11 índices:

```sql
CREATE TABLE IF NOT EXISTS meals (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  meal_type TEXT NOT NULL,
  date TEXT NOT NULL,
  image_path TEXT,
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
  is_favorite INTEGER NOT NULL DEFAULT 0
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

CREATE INDEX IF NOT EXISTS idx_meals_date ON meals(date);
CREATE INDEX IF NOT EXISTS idx_meals_meal_type ON meals(meal_type);
CREATE INDEX IF NOT EXISTS idx_meals_date_type ON meals(date, meal_type);
CREATE INDEX IF NOT EXISTS idx_meal_items_meal_id ON meal_items(meal_id);
CREATE INDEX IF NOT EXISTS idx_pantry_name ON pantry_items(name COLLATE NOCASE);
CREATE INDEX IF NOT EXISTS idx_pantry_category ON pantry_items(category);
CREATE INDEX IF NOT EXISTS idx_pantry_favorite ON pantry_items(is_favorite);
CREATE INDEX IF NOT EXISTS idx_weight_logs_date ON weight_logs(date);
CREATE INDEX IF NOT EXISTS idx_calibrated_dishware_default ON calibrated_dishware(is_default);
CREATE INDEX IF NOT EXISTS idx_meal_templates_meal_type ON meal_templates(meal_type);
CREATE INDEX IF NOT EXISTS idx_fasting_logs_start ON fasting_logs(start_time);
```

**Migraciones incrementales (`DatabaseSchema.onUpgrade`):**

- `oldVersion < 2`: crea `weight_logs`, `user_profile` e `idx_weight_logs_date`.
- `oldVersion < 3`: agrega `fiber`, `sodium`, `sugar` a `meals` y `meal_items`; agrega `serving_size`, `serving_unit`, `fiber`, `sodium`, `sugar`, `barcode`, `nutrition_label_image_path`, `is_verified_by_user`, `match_keywords` a `pantry_items`; crea `calibrated_dishware`, `meal_templates`, `fasting_logs` y sus índices.
- `oldVersion < 4`: agrega `package_weight`, `expiration_date`, `stock_quantity` a `pantry_items`.

**Persistencia de comidas:** `MealDao.upsertMeal` (`lib/core/database/daos/meal_dao.dart`) hace upsert de la fila `meals` y, dentro de la misma transacción, borra e inserta las filas de `meal_items` derivadas de `meal.items`. La columna `meals.ai_breakdown_json` conserva el desglose completo con `plato`, `items`, `totales` y metadatos opcionales (`porcentaje_certeza`, `margen_error_kcal`, `is_partial`, `model_used`, `is_fallback`, `thinking_level`, `razonamiento_volumetrico`).

### 2. Modelos de dominio inmutables

Los modelos se construyen con validación y saneamiento mediante `ModelSanitizer` (`lib/core/models/model_sanitizer.dart`): truncado de cadenas, límites numéricos y sentinel para `copyWith` con campos anulables.

| Modelo | Archivo | Campos y notas clave |
| --- | --- | --- |
| `Meal` | `lib/features/food_entry/models/meal.dart` | `id`, `name`, `mealType`, `date`, `imagePath`, `calories`, `protein`, `carbs`, `fat`, `fiber`, `sodium`, `sugar`, `notes`, `aiBreakdownJson`. Tipos válidos: `Desayuno`, `Almuerzo`, `Cena`, `Snack`. Expone `items` (`List<FoodItem>`), `isPartial`, `modelUsed`, `isFallback`, `thinkingLevel`. |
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
| `IAiVisionPort` (`lib/core/ports/ai_vision_port.dart`) | `analyzeMealPhoto`, `reanalyzeWithIngredientSubstitution`, `analyzeSpeechMeal`, `analyzeVideoFramesMeal`, `reanalyzeMealWithPrompt`, `formatUserFriendlyError`. | `GeminiAiVisionAdapter` (`lib/core/adapters/gemini_ai_vision_adapter.dart`) |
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

#### 4.2 Respaldo JSON local

`DataBackupController` (`lib/features/data_backup/data_backup.controller.dart`) y `BackupService` (`lib/features/data_backup/services/backup_service.dart`) exportan un archivo `food_tracker_backup_yyyyMMdd_HHmmss.json` en `/storage/emulated/0/Download/FoodTrackerBackups` en Android o en el subdirectorio `backups` de documentos en otras plataformas.

```json
{
  "app": "Victor Engineer Food Tracker",
  "version": "2.0.0",
  "schema_version": 2,
  "export_date": "2026-12-21T10:00:00.000",
  "meals_count": 0,
  "pantry_count": 0,
  "weight_logs_count": 0,
  "has_user_profile": false,
  "meals": [],
  "pantry_items": [],
  "weight_logs": [],
  "user_profile": null
}
```

La restauración normaliza el archivo en segundo plano con `Isolate.run(() => BackupNormalizer.decodeAndNormalize(raw))` (`lib/features/data_backup/services/backup_normalizer.dart`). El normalizador repara JSON truncado, traduce claves legadas en español y desenvuelve arreglos raíz. La escritura se ejecuta en una única transacción SQLite con inserciones en lote y `ConflictAlgorithm.replace` sobre `meals`, `pantry_items`, `weight_logs` y `user_profile`; el resultado reporta `imported_meals`, `imported_pantry`, `imported_weight_logs` e `imported_user_profile`. `DataBackupController.repairTruncatedJson` expone la reparación manual.

#### 4.3 Widgets nativos y deep links

`HomeWidgetService` (`lib/core/services/platform/home_widget_service.dart`) sincroniza cinco proveedores Android (`FoodTrackerCompactWidgetProvider`, `FoodTrackerWideWidgetProvider`, `FoodTrackerStreakWidgetProvider`, `FoodTrackerActionsWidgetProvider`, `FoodTrackerFastingWidgetProvider`) dentro del grupo `group.com.victorengineer.foodtracker` en Android/iOS. Claves de `SharedPreferences`: `calories_consumed`, `calories_target`, `calories_left`, `protein_consumed`, `protein_left`, `carbs_consumed`, `carbs_left`, `fat_consumed`, `fat_left`, `streak_count` (int), `fasting_active` (bool), `fasting_time_formatted` (string), `fasting_target_hours` (int) y `app_locale_code`. Los textos localizados se resuelven con `HomeWidgetStrings` (`lib/core/services/platform/home_widget_strings.dart`).

Los deep links con esquema `foodtracker://` se reenvían al manejador registrado en `init(onDeepLink: ...)`; `DashboardView._handleWidgetDeepLink` (`lib/features/dashboard/dashboard.view.dart`) reconoce las acciones `scan_food`, `scan_barcode`, `new_meal`, `quick_meal`, `add_water`, `metrics` y `fasting`.

#### 4.4 Notificaciones locales

`NotificationService` (`lib/core/services/platform/notification_service.dart`) implementa `INotificationService`: `init()`, `showMealAnalysisCompleted({mealName, calories, title, body})`, `showMealAnalysisFailed({error, title, body})`, `scheduleFastingCompleted({scheduledTime, targetHours, title, body})`, `cancelFastingReminder()` y `cancelAllNotifications()`. Canales: `meal_analysis_channel` («Análisis de Comidas») y `fasting_reminder_channel` («Ayuno Intermitente»). Identificadores: `mealCompletedNotificationId = 2001`, `mealFailedNotificationId = 2002`, `fastingNotificationId = 1001`. Programa alarmas exactas con `AndroidScheduleMode.exactAllowWhileIdle` y degrada a programación inexacta si el sistema lo rechaza. Los textos se localizan con `SettingsProfileController.currentLocale`.

#### 4.5 Exportación clínica y hoja de compartir

- `IClinicalPdfExportService`: `generateClinicalPdf({meals}) -> Future<Uint8List>` y `exportClinicalPdfFile({startDate, endDate, targetDirectoryPath}) -> Future<File>`.
- `IClinicalExcelExportService`: `generateClinicalCsv({meals}) -> String` y `exportClinicalCsv({startDate, endDate}) -> Future<String>`; `exportClinicalCsvFile(...)` guarda CSV RFC 4180 con BOM UTF-8.
- `AccessibleStorageResolver` (`lib/core/services/storage/accessible_storage_resolver.dart`) resuelve `/storage/emulated/0/Documents/FoodTracker` en Android (con respaldo en almacenamiento externo de la app) y documentos de la app en escritorio.
- `ClinicalShareService` (`lib/core/services/export/clinical_share_service.dart`) resuelve MIME por extensión (`.pdf`, `.csv`, `.json`, `.png`, `.jpg`/`.jpeg`, por defecto `application/octet-stream`) y abre la hoja nativa de compartir o el visor del sistema.

#### 4.6 Asesor longitudinal de patrones

`DietAdvisorService` (`lib/core/services/ai/diet_advisor_service.dart`) implementa `IDietAdvisorService.getDietPatternInsights({days = 7, forceRefresh = false})`. Mantiene caché en memoria por número de días con TTL de 60 minutos. Con comidas vacías o sin clave API devuelve `DietPatternInsight.fallback(days: days)`. Usa el modelo seleccionado por el usuario o `gemini-3.8-flash`, con `temperature: 0.3`, `maxOutputTokens: 4096`, `responseMimeType: application/json` y timeout de 40 s. El JSON esperado contiene `days_analyzed`, `fat_insight`, `protein_insight`, `fiber_insight`, `sodium_insight`, `visual_hand_menu`, `suggested_swaps` y `general_summary`; los bloques de código o JSON truncado se reparan con `JsonRepairHelper` antes de caer al fallback.

#### 4.7 Localización

`AppLocalizations` (`lib/l10n/app_localizations.dart`) es 100 % Dart puro, con locales `es` y `en` y dominios en `lib/l10n/domains/`, `lib/l10n/es/` y `lib/l10n/en/`. Las claves canónicas de tipo de comida (`Desayuno`, `Almuerzo`, `Cena`, `Snack`) permanecen invariantes en SQLite y se traducen solo en presentación.

## Endpoints

### 1. Estado local-first: sin servidor HTTP/RPC expuesto

La aplicación **no expone ningún servidor HTTP ni RPC entrante** y no publica rutas como `GET /api/...`. Todas las lecturas y escrituras de negocio se resuelven contra SQLite local a través de `IDatabasePort` y sus DAOs. Los contratos de esta sección describen exclusivamente las APIs externas que el cliente consume y los canales nativos de plataforma.

### 2. Gemini REST API

Cliente: `GeminiRestClient` (`lib/core/services/ai/gemini_rest_client.dart`). Base: `https://generativelanguage.googleapis.com/v1beta`. Cabeceras: `Content-Type: application/json` y `x-goog-api-key: <apiKey>` (en el listado de modelos la clave viaja como query `key`).

**Modelos y normalización:**

- `normalizeModelId` elimina el prefijo `models/` y mapea `gemini-3.1-pro` a `gemini-3.1-pro-preview`.
- Valores por defecto de visión: `gemini-3.8-flash` para análisis diario, `gemini-3.1-pro-preview` para análisis clínico, respaldo primario `gemini-3.6-flash` y respaldo secundario `gemini-3.5-flash-lite`.
- `GeminiVisionFilter` (`lib/core/services/ai/gemini_vision_filter.dart`) mantiene el catálogo offline de respaldo (`gemini-3.8-flash`, `gemini-3.6-flash`, `gemini-3.1-pro`, `gemini-3.5-flash-lite`) y descarta modelos legados de las familias Gemini 1 y 2.
- `GeminiModelService` (`lib/core/services/ai/gemini_model_service.dart`) lista modelos disponibles con `GET https://generativelanguage.googleapis.com/v1beta/models?key=<apiKey>&pageSize=100`.

**Niveles de pensamiento:** `validThinkingLevels = {AUTO, OFF, MINIMAL, LOW, MEDIUM, HIGH, XHIGH}`. `resolveEffectiveThinkingLevel` omite `thinkingConfig` cuando el nivel es `OFF`; en modelos Lite solo admite niveles explícitos distintos de `AUTO` y limita `XHIGH` a `HIGH`; los modelos de razonamiento (`gemini-3`, `gemini-4`, `pro`, `thinking`) usan `MEDIUM` por defecto; `XHIGH` solo se envía en la familia `gemini-4` y en el resto se rebaja a `HIGH`; `MINIMAL` se limita a `LOW` en modelos 3.8 y `pro`. `buildGenerationConfig` produce `temperature`, `maxOutputTokens` (16384 por defecto en visión), `responseMimeType`, `responseSchema` opcional y `thinkingConfig: { thinkingLevel }`.

| Método y ruta | Uso y contrato |
| --- | --- |
| `POST /models/{model}:generateContent` | Generación unaria. Timeout base 90 s (120 s en modo clínico). Se usa como respaldo de streaming, en el asesor dietético y en el escáner de etiquetas. La respuesta se extrae de `candidates[0].content.parts[].text`. |
| `POST /models/{model}:streamGenerateContent?alt=sse` | Streaming SSE con cabeceras `Accept: text/event-stream` y `Cache-Control: no-cache`. El cliente procesa líneas `data:`; si el flujo se corta tras recibir fragmentos lanza error para reintentar, y si no llega ningún fragmento cae automáticamente a `generateContent` unario. |
| `POST /decisions` | Pre-gate de visión con modelo `gemini-decision-1` y timeout de 5000 ms. Cuerpo: `{model, input: [{type: "image", mimeType: "image/jpeg", data: "<base64>"}, {type: "text", text: "Contexto del usuario: \"<notas>\"."}], questions}`. La imagen se compacta a JPEG de hasta 768 px, calidad 85 y 220 KB máximos. |
| `POST /cachedContents` | Crea caché de contexto con timeout de 15 s. Cuerpo: `{model: "models/<model>", ttl: "<segundos>s", contents: [{role: "user", parts: [{text: "<contexto>"}]}]}`. |
| `GET /{name}` | Consulta una caché existente por su nombre devuelto (`name`), timeout 10 s. |
| `DELETE /{name}` | Elimina una caché remota, timeout 10 s (`purgeActiveCache`). |

**Preguntas del Decision Gate (`DecisionGateService`, `lib/core/services/ai/decision_gate_service.dart`):**

1. `is_food` (tipo `noul`): «Does this image clearly show food or a beverage intended for human consumption?».
2. `image_quality` (tipo `choice`): `high`, `medium`, `low`.
3. `dish_complexity` (tipo `choice`): `simple`, `medium`, `complex`, `extreme` con criterios adjuntos.
4. `meal_category` (tipo `choice`): `breakfast`, `lunch`, `dinner`, `snack`.

Las respuestas se leen del mapa `answers`, de un mapa plano `is_food`/`isFood` o del JSON embebido en el texto de `candidates`. Cualquier fallo (clave ausente, timeout, excepción) devuelve `DecisionGateResult.failOpen()` para no bloquear el registro de comidas. El resultado alimenta `recommendedThinkingLevel` y se reutiliza como `precomputedDecision` en el análisis posterior.

**Caché de contexto (`GeminiCacheService`, `lib/core/services/ai/gemini_cache_service.dart`):** umbral mínimo de 32768 tokens con estimación `ceil(longitud / 3.8)`; combina `masterPrompt` y `pantryContext`, firma `'${model}_${combinedContext.hashCode}'` y TTL de 60 minutos. Si el contexto no alcanza el umbral o falta la clave API, no crea caché y continúa sin ella.

#### 2.1 Esquema JSON del análisis de comida

`mealAnalysisSchema` en `GeminiResilienceHelper` (`lib/core/services/ai/gemini_resilience_helper.dart`) define:

- Raíz (objeto): requeridos `razonamiento_volumetrico`, `plato`, `items`; opcionales enteros `porcentaje_certeza` y `margen_error_kcal`.
- Elementos de `items`: requeridos `alimento`, `gramos_estimados`, `calorias`, `proteinas_g`, `carbohidratos_g`, `grasas_g`; opcionales `fibra_g`, `sodio_mg`, `azucar_g` y `justificacion_visual`.

El prompt de sistema base (`baseSystemInstruction`) aplica razonamiento volumétrico causal en ES/EN antes de estimar la masa: referencias de puño, palma, pulgar y dos manos; factores de cocción para arroz/pasta (x2.5–3), merma de carnes (−20 a −25 %) y grasas ocultas (+5 a +10 g). `buildSystemPrompt({masterPrompt, pantryContext, language})` inyecta el prompt maestro y el contexto de despensa; `buildUserPrompt({userContext, dishwareDiameterCm, dishDepthCm, dishShape, language})` añade contexto del usuario, diámetro, profundidad y forma de la vajilla calibrada. `MealAnalysisResult.fromJsonString` tolera claves heredadas en español y JSON truncado.

**Contexto de despensa (`PantryDao.getPantryPromptContext`):** consulta `pantry_items` con límite 40, ordenada por `is_verified_by_user DESC, is_favorite DESC, rowid DESC`, y construye la cadena `Despensa del usuario: ...` con formato `Marca Nombre (kcal/porción, P: ..g, C: ..g, F: ..g, Fib: ..g, Na: ..mg, Az: ..g | keywords)` separado por `; `.

#### 2.2 Flujos de inferencia multimodal

- **Foto simple (`analyzeMealPhoto`):** recibe `rawImageBytes`, `userContext`, `overrideModel`, `overrideMasterPrompt`, `dishwareDiameterCm`, `dishDepthCm`, `dishShape`, `pantryContext`, `precomputedDecision`, `thinkingLevel`, `maxOutputTokens` y `language = 'es'`. Aplica orientación EXIF (`bakeOrientation`), omite recompresión en JPEG ya compactos (≤ 768 px) y comprime en isolate a 768 px con calidad 85 (`ImageProcessingService`, `lib/features/food_entry/services/image_processing_service.dart`). Envía las partes de texto antes de la parte `inline_data` JPEG y ejecuta el Decision Gate si no hay `precomputedDecision`.
- **Sustitución de ingrediente (`reanalyzeWithIngredientSubstitution`):** recibe `rawImageBytes`, `currentItems`, `oldIngredient`, `newIngredient`, `userNotes`, vajilla, despensa, modelo, nivel de pensamiento, tokens y idioma; usa `buildSubstitutionUserPrompt`.
- **Voz (`analyzeSpeechMeal`):** recibe `audioBytes`, `mimeType`, `userNotes`, `overrideModel`, `pantryContext`, `thinkingLevel`, `maxOutputTokens` y `language`. El puerto declara `mimeType = 'audio/m4a'` por defecto; `GeminiVisionService` usa `audio/mp3` si no se especifica. Usa `buildSpeechUserPrompt`.
- **Multiángulo (`analyzeVideoFramesMeal`):** recibe `frameBytesList`, `userNotes`, vajilla, despensa, modelo, `precomputedDecision`, nivel de pensamiento, tokens y idioma. `GeminiVisionService` procesa como máximo 3 fotogramas (`frameBytesList.take(3)`), evalúa el Decision Gate sobre el primer fotograma cuando no hay decisión previa y usa `buildVideoFramesUserPrompt({framesCount, userNotes, dishwareDiameterCm, dishDepthCm, dishShape, language})`.
- **Reanálisis con prompt libre (`reanalyzeMealWithPrompt`)** y **formateo de errores (`formatUserFriendlyError`)**: expuestos por `IAiVisionPort` y `GeminiAiVisionAdapter`.

**Cola de análisis (`AnalysisQueueService`, `lib/features/food_entry/services/analysis_queue_service.dart`):** encola `AnalysisTask` con estados `queued`, `processing`, `waitingConfirmation`, `completed` y `failed`. El flujo multiángulo se inicia con `pickMultiAngleMealImages` y `enqueueMultiAngleMealAnalysis`; la tarea conserva `extraFrameBytes` y `decisionResult`, y el procesamiento invoca `analyzeVideoFramesMeal` con `frameBytesList: [bytes, ...extraFrameBytes]` y `precomputedDecision: task.decisionResult`. `DashboardFabMenu` expone la acción `Multi-Angle`/`Multi-Angulo`.

**Resiliencia (`GeminiResilienceHelper`):** `executeWithRetry` realiza hasta 3 intentos con esperas de 2 s, 5 s y 10 s más jitter de 0–500 ms, y cambia al modelo secundario de respaldo desde el intento posterior al primero. Se reintentan `SocketException`, `TimeoutException`, `HttpException`, `HandshakeException`, `FormatException`, respuestas HTTP 429/500/502/503/504, cuotas agotadas, límites de tasa, respuestas vacías, reinicios de red y errores de sistema 104/10054. `resolveThinkingConfig` devuelve `{thinkingLevel: custom ?? 'MEDIUM'}` y omite `thinkingConfig` en modelos Lite.

### 3. USDA FoodData Central

Servicio: `UsdaFoodDataService` (`lib/core/services/nutrition/usda_food_data_service.dart`). Base: `https://api.nal.usda.gov/fdc/v1`. La clave API es BYOK (`usda_api_key`).

| Método y ruta | Contrato |
| --- | --- |
| `GET /foods/search?api_key={key}&query={q}&pageSize={n}&dataType=Branded,Foundation,SR Legacy` | `searchFoods(query, {pageSize = 10, apiKey})` con `pageSize` limitado a 1–100 y timeout de 10 s. |
| `GET /foods/search?api_key={key}&query={barcode}&dataType=Branded&pageSize=5` | `fetchByBarcode(barcode, {apiKey})` con coincidencia exacta de GTIN de 14 dígitos. Reintenta EAN-13 con cero inicial hacia UPC-A de 12 dígitos y UPC-A de 12 hacia EAN-13 con cero inicial. |
| `GET /food/{fdcId}?api_key={key}&format=full` | `fetchFoodDetails(fdcId, {apiKey})`, timeout de 10 s. |

Los resultados se normalizan con `UsdaFoodItem.fromFdcJson`/`fromJson`; `nutrientsPer100g: true` normaliza los nutrientes por 100 g de los resultados de `/foods/search`. Límite local deslizante de `maxRequestsPerHour = 1000` solicitudes por hora y lectura de la cabecera `x-ratelimit-remaining` (`lastRemainingRequests`). Errores: `UsdaAuthenticationException` (HTTP 403), `UsdaRateLimitException` (HTTP 429, mensaje «Límite de solicitudes USDA excedido (1,000 req/hora).»), y `null`/lista vacía ante timeout u otros fallos. `fetchProductWithFallback` intenta USDA y luego Open Food Facts.

### 4. Open Food Facts

Servicio: `OpenFoodFactsService` (`lib/core/services/nutrition/open_food_facts_service.dart`). Cabecera `User-Agent: VictorEngineerFoodTracker - Flutter - Version 1.0`.

| Método y ruta | Contrato |
| --- | --- |
| `GET https://world.openfoodfacts.org/api/v2/product/{barcode}.json` | `fetchProductByBarcode(barcode)` con timeout de 10 s. Requiere `status == 1` y objeto `product`. Mapea `product_name_es`, `product_name`, `generic_name_es`, `generic_name`, `brands`, primera `categories` y `nutriments` (`energy-kcal_100g`, `energy-kcal`, `energy-kcal_serving`, `proteins_*`, `carbohydrates_*`, `fat_*`). |
| `GET https://world.openfoodfacts.org/cgi/search.pl?search_terms={encoded}&search_simple=1&action=process&json=1&page_size={n}` | `searchProductsByText(query, {pageSize = 8})` con timeout de 8 s. Mapea fibra, sodio en mg (`sodium * 1000` o `salt * 400`), azúcar y código de barras. |

`BarcodeLookupService` (`lib/features/food_entry/services/barcode_lookup_service.dart`) orquesta la cascada USDA → Open Food Facts y devuelve `BarcodeLookupResult{item, source}` con `BarcodeSource.usda` o `BarcodeSource.openFoodFacts`.

### 5. GitHub Releases y actualización APK

Servicio: `AppUpdateService` (`lib/core/services/platform/app_update_service.dart`).

| Endpoint | Contrato |
| --- | --- |
| `GET https://api.github.com/repos/VICTOREB13/App-Food-Tracker/releases/latest` | Cabeceras `Accept: application/vnd.github.v3+json` y `User-Agent: VictorEngineer-FoodTracker`. Respuesta 200: `GitHubReleaseModel.fromJson`; 404: `null`; otro código: `HttpException('Error al consultar actualizaciones en GitHub (HTTP <code>)')`. |

- `isUpdateAvailable` compara versiones semánticas tras eliminar prefijos `v`/`V` y sufijos `+build`/`-prerelease`.
- `downloadApk({downloadUrl, versionTag, onProgress, client, destinationDirectory})` guarda en `<temp>/updates/update_v<tagSaneado>.apk` con archivo parcial `.part`:
  - Si existe `.part` no vacío envía `Range: bytes=<tamañoExistente>-`.
  - HTTP 206: añade el fragmento y calcula el total con `Content-Range`.
  - HTTP 416: elimina `.part` y reintenta con `GET` completo.
  - HTTP 200: sobrescribe el archivo parcial.
  - Cualquier respuesta no 2xx lanza `HttpException`.
  - Al completar, elimina el APK destino previo y renombra `.part` al archivo final de forma atómica.

### 6. Canales nativos de plataforma (MethodChannel)

Canal `com.victorengineer.foodtracker/app_installer`:

| Método | Parámetros | Retorno | Consumidor |
| --- | --- | --- | --- |
| `installApk` | `{filePath}` | `bool` (solo Android) | `AppInstallerService` (`lib/core/services/platform/app_installer_service.dart`) |
| `canRequestPackageInstalls` | ninguno | `bool` | `AppInstallerService` |
| `openInstallPermissionSettings` | ninguno | `bool` | `AppInstallerService` |
| `shareFile` | `{filePath, mimeType, title}` | `bool` | `ClinicalShareService` (`lib/core/services/export/clinical_share_service.dart`) |
| `openFile` | `{filePath, mimeType}` | `bool` | `ClinicalShareService` |

`AppInstallerService.openWebRelease(url)` abre la release web con el lanzador externo cuando la instalación nativa no está disponible. En escritorio, `ClinicalShareService.openFile` abre el archivo con el visor del sistema.
