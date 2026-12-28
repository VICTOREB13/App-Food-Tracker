---
title: "Servicios Externos y Canales Nativos"
tipo: api_spec
estado: activo
fecha: 2026-12-27
tags: [api_spec, usda, open-food-facts, github-releases, method-channel, widgets, notificaciones, exportacion]
---

# Servicios Externos y Canales Nativos

Contratos de las APIs externas consumidas bajo demanda (USDA FoodData Central, Open Food Facts y GitHub Releases) y de los canales nativos de plataforma (widgets, notificaciones, exportación clínica y `MethodChannel`). La aplicación no expone servidor HTTP/RPC entrante.

Documentos relacionados: [Índice de API](../api_spec.md) · [Arquitectura](../architecture.md) · [Persistencia Local SQLite v8 y Puertos](./sqlite_persistence.md) · [Gemini REST API y Decision Gate](./gemini_ai.md).

## Modelos

### Widgets nativos y deep links

`HomeWidgetService` (`lib/core/services/platform/home_widget_service.dart`) sincroniza cinco proveedores Android (`FoodTrackerCompactWidgetProvider`, `FoodTrackerWideWidgetProvider`, `FoodTrackerStreakWidgetProvider`, `FoodTrackerActionsWidgetProvider`, `FoodTrackerFastingWidgetProvider`) dentro del grupo `group.com.victorengineer.foodtracker` en Android/iOS. Claves de `SharedPreferences`: `calories_consumed`, `calories_target`, `calories_left`, `protein_consumed`, `protein_left`, `carbs_consumed`, `carbs_left`, `fat_consumed`, `fat_left`, `streak_count` (int), `fasting_active` (bool), `fasting_time_formatted` (string), `fasting_target_hours` (int) y `app_locale_code`. Los textos localizados se resuelven con `HomeWidgetStrings` (`lib/core/services/platform/home_widget_strings.dart`).

Los deep links con esquema `foodtracker://` se reenvían al manejador registrado en `init(onDeepLink: ...)`; `DashboardView._handleWidgetDeepLink` (`lib/features/dashboard/dashboard.view.dart`) reconoce las acciones `scan_food`, `scan_barcode`, `new_meal`, `quick_meal`, `add_water`, `metrics` y `fasting`.

### Notificaciones locales

`NotificationService` (`lib/core/services/platform/notification_service.dart`) implementa `INotificationService`: `init()`, `showMealAnalysisCompleted({mealName, calories, title, body})`, `showMealAnalysisFailed({error, title, body})`, `scheduleFastingCompleted({scheduledTime, targetHours, title, body})`, `cancelFastingReminder()` y `cancelAllNotifications()`. Canales: `meal_analysis_channel` («Análisis de Comidas») y `fasting_reminder_channel` («Ayuno Intermitente»). Identificadores: `mealCompletedNotificationId = 2001`, `mealFailedNotificationId = 2002`, `fastingNotificationId = 1001`. Programa alarmas exactas con `AndroidScheduleMode.exactAllowWhileIdle` y degrada a programación inexacta si el sistema lo rechaza. Los textos se localizan con `SettingsProfileController.currentLocale`.

### Exportación clínica y hoja de compartir

- `IClinicalPdfExportService`: `generateClinicalPdf({meals}) -> Future<Uint8List>` y `exportClinicalPdfFile({startDate, endDate, targetDirectoryPath}) -> Future<File>`.
- `IClinicalExcelExportService`: `generateClinicalCsv({meals}) -> String` y `exportClinicalCsv({startDate, endDate}) -> Future<String>`; `exportClinicalCsvFile(...)` guarda CSV RFC 4180 con BOM UTF-8.
- `AccessibleStorageResolver` (`lib/core/services/storage/accessible_storage_resolver.dart`) resuelve `/storage/emulated/0/Documents/FoodTracker` en Android (con respaldo en almacenamiento externo de la app) y documentos de la app en escritorio.
- `ClinicalShareService` (`lib/core/services/export/clinical_share_service.dart`) resuelve MIME por extensión (`.pdf`, `.csv`, `.json`, `.png`, `.jpg`/`.jpeg`, por defecto `application/octet-stream`) y abre la hoja nativa de compartir o el visor del sistema.

## Endpoints

La aplicación no expone servidor HTTP/RPC entrante: todos los endpoints de este dominio son APIs externas consumidas bajo demanda o canales nativos de plataforma.

### USDA FoodData Central

Servicio: `UsdaFoodDataService` (`lib/core/services/nutrition/usda_food_data_service.dart`). Base: `https://api.nal.usda.gov/fdc/v1`. La clave API es BYOK (`usda_api_key`).

| Método y ruta | Contrato |
| --- | --- |
| `GET /foods/search?api_key={key}&query={q}&pageSize={n}&dataType=Branded,Foundation,SR Legacy` | `searchFoods(query, {pageSize = 10, apiKey})` con `pageSize` limitado a 1–100 y timeout de 10 s. |
| `GET /foods/search?api_key={key}&query={barcode}&dataType=Branded&pageSize=5` | `fetchByBarcode(barcode, {apiKey})` con coincidencia exacta de GTIN de 14 dígitos. Reintenta EAN-13 con cero inicial hacia UPC-A de 12 dígitos y UPC-A de 12 hacia EAN-13 con cero inicial. |
| `GET /food/{fdcId}?api_key={key}&format=full` | `fetchFoodDetails(fdcId, {apiKey})`, timeout de 10 s. |

Los resultados se normalizan con `UsdaFoodItem.fromFdcJson`/`fromJson`; `nutrientsPer100g: true` normaliza los nutrientes por 100 g de los resultados de `/foods/search`. Límite local deslizante de `maxRequestsPerHour = 1000` solicitudes por hora y lectura de la cabecera `x-ratelimit-remaining` (`lastRemainingRequests`). Errores: `UsdaAuthenticationException` (HTTP 403), `UsdaRateLimitException` (HTTP 429, mensaje «Límite de solicitudes USDA excedido (1,000 req/hora).»), y `null`/lista vacía ante timeout u otros fallos. `fetchProductWithFallback` intenta USDA y luego Open Food Facts.

### Open Food Facts

Servicio: `OpenFoodFactsService` (`lib/core/services/nutrition/open_food_facts_service.dart`). Cabecera `User-Agent: VictorEngineerFoodTracker - Flutter - Version 1.0`.

| Método y ruta | Contrato |
| --- | --- |
| `GET https://world.openfoodfacts.org/api/v2/product/{barcode}.json` | `fetchProductByBarcode(barcode)` con timeout de 10 s. Requiere `status == 1` y objeto `product`. Mapea `product_name_es`, `product_name`, `generic_name_es`, `generic_name`, `brands`, primera `categories` y `nutriments` (`energy-kcal_100g`, `energy-kcal`, `energy-kcal_serving`, `proteins_*`, `carbohydrates_*`, `fat_*`). |
| `GET https://world.openfoodfacts.org/cgi/search.pl?search_terms={encoded}&search_simple=1&action=process&json=1&page_size={n}` | `searchProductsByText(query, {pageSize = 8})` con timeout de 8 s. Mapea fibra, sodio en mg (`sodium * 1000` o `salt * 400`), azúcar y código de barras. |

`BarcodeLookupService` (`lib/features/food_entry/services/barcode_lookup_service.dart`) consulta primero `barcode_cache` en SQLite (90 días para hits, 14 días para caché negativa) y luego orquesta la cascada USDA → Open Food Facts preservando `barcode`, `brand`, `fiber`, `sodium` y `sugar`. `NutritionCatalogAdapter.lookupBarcode` delega en `BarcodeLookupService` sin saltarse la caché local.

### GitHub Releases y actualización APK

Servicio: `AppUpdateService` (`lib/core/services/platform/app_update_service.dart`).

| Método y ruta | Contrato |
| --- | --- |
| `GET https://api.github.com/repos/VICTOREB13/App-Food-Tracker/releases/latest` | Cabeceras `Accept: application/vnd.github.v3+json`, `User-Agent: VictorEngineer-FoodTracker` e `If-None-Match` (`ETag` / `304 Not Modified`). Caché persistida en archivo (`ReleasesCacheStore`), timeout `10s`, descarga por chunk `30s`, verificación SHA-256 en streaming y poda de APKs viejos; `GitHubReleaseModel.fromJson` prioriza el APK universal sobre variantes `--split-per-abi`. |

- `isUpdateAvailable` compara versiones semánticas tras eliminar prefijos `v`/`V` y sufijos `+build`/`-prerelease`.
- `downloadApk({downloadUrl, versionTag, onProgress, client, destinationDirectory})` guarda en `<temp>/updates/update_v<tagSaneado>.apk` con archivo parcial `.part`:
  - Si existe `.part` no vacío envía `Range: bytes=<tamañoExistente>-`.
  - HTTP 206: añade el fragmento y calcula el total con `Content-Range`.
  - HTTP 416: elimina `.part` y reintenta con `GET` completo.
  - HTTP 200: sobrescribe el archivo parcial.
  - Cualquier respuesta no 2xx lanza `HttpException`.
  - Al completar, elimina el APK destino previo y renombra `.part` al archivo final de forma atómica.

### Canales nativos de plataforma (MethodChannel)

Canal `com.victorengineer.foodtracker/app_installer`:

| Método | Parámetros | Retorno | Consumidor |
| --- | --- | --- | --- |
| `installApk` | `{filePath}` | `bool` (solo Android) | `AppInstallerService` (`lib/core/services/platform/app_installer_service.dart`) |
| `canRequestPackageInstalls` | ninguno | `bool` | `AppInstallerService` |
| `openInstallPermissionSettings` | ninguno | `bool` | `AppInstallerService` |
| `shareFile` | `{filePath, mimeType, title}` | `bool` | `ClinicalShareService` (`lib/core/services/export/clinical_share_service.dart`) |
| `openFile` | `{filePath, mimeType}` | `bool` | `ClinicalShareService` |

`AppInstallerService.openWebRelease(url)` abre la release web con el lanzador externo cuando la instalación nativa no está disponible. En escritorio, `ClinicalShareService.openFile` abre el archivo con el visor del sistema.

Canal `com.victorengineer.foodtracker/voice_recorder` (`VoiceRecorderHandler.kt`, permiso `android.permission.RECORD_AUDIO`):

| Método | Parámetros | Retorno | Consumidor |
| --- | --- | --- | --- |
| `start` | ninguno | `bool` (solicita permiso runtime si falta) | `PlatformChannelVoiceRecorder` |
| `getAmplitude` | ninguno | `double` (`0.0–1.0`) | `PlatformChannelVoiceRecorder` |
| `stop` | ninguno | `Uint8List?` (`MPEG_4`/AAC, máx. `180 s` / `2 MB`) | `PlatformChannelVoiceRecorder` |
| `cancel` | ninguno | `void` (cancela permiso pendiente y borra `.m4a`) | `PlatformChannelVoiceRecorder` |

Canal `com.victorengineer.foodtracker/media_store` (`MediaStoreHandler.kt`):

| Método | Parámetros | Retorno | Consumidor |
| --- | --- | --- | --- |
| `saveImageToPublicGallery` | `{bytes, relativePath, displayName, mimeType}` | `String?` (ruta pública) | `MealImageStorageResolver` |
| `deletePublicImage` | `{filePath}` | `bool` | `MealImageStorageResolver` |
| `scanFile` | `{filePath}` | `bool` | `MealImageStorageResolver` |

Canal `com.victorengineer.foodtracker/background_analysis` (`BackgroundAnalysisHandler.kt` + `AnalysisForegroundService.kt`, `dataSync`):

| Método | Parámetros | Retorno | Consumidor |
| --- | --- | --- | --- |
| `start` | `{title, text}` | `bool` | `BackgroundAnalysisService` |
| `update` | `{title, text}` | `bool` | `BackgroundAnalysisService` |
| `stop` | ninguno | `bool` | `BackgroundAnalysisService` |
| `isMeteredNetwork` | ninguno | `bool` | `BackgroundAnalysisService` |
| `isOnline` | ninguno | `bool` | `BackgroundAnalysisService` |

Canal `com.victorengineer.foodtracker/image_transform` (`ImageTransformHandler.kt`):

| Método | Parámetros | Retorno | Consumidor |
| --- | --- | --- | --- |
| `transformFile` | `{inputPath, maxDimension, quality, thumbnailMaxDimension?, outputPath?}` | `Map` (bytes/rutas y dimensiones) | `NativeImageTransformBridge` |
| `transformBytes` | `{bytes, maxDimension, quality, thumbnailMaxDimension?}` | `Map` (bytes/dimensiones) | `NativeImageTransformBridge` |

Canal `com.victorengineer.foodtracker/speech_recognizer` (`SpeechRecognizerHandler.kt`, `EXTRA_PREFER_OFFLINE`):

| Método | Parámetros | Retorno | Consumidor |
| --- | --- | --- | --- |
| `isAvailable` | ninguno | `bool` | `SpeechRecognitionService` |
| `startListening` | `{language, preferOffline, timeoutMs}` | `String?` (transcripción + `onPartialResult`) | `SpeechRecognitionService` |
| `stopListening` | ninguno | `bool` | `SpeechRecognitionService` |
| `cancel` | ninguno | `bool` | `SpeechRecognitionService` |

Canal `com.victorengineer.foodtracker/mlkit` (`MlKitHandler.kt`, ML Kit bundled 100 % offline + `BarcodeScannerActivity.kt`):

| Método | Parámetros | Retorno | Consumidor |
| --- | --- | --- | --- |
| `isAvailable` | ninguno | `bool` | `MlKitService` |
| `ocrFromPath` | `{path}` | `{text, blocks}` | `MlKitService` |
| `ocrFromBytes` | `{bytes}` | `{text, blocks}` | `MlKitService` |
| `scanBarcodeFromPath` | `{path}` | `String?` | `MlKitService` |
| `scanBarcodeFromCamera` | ninguno | `String?` (`RESULT_OK` / `null` manual) | `MlKitService` |
