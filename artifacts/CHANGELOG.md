---
title: Changelog
tipo: changelog
estado: activo
fecha: 2026-12-29
tags: [changelog, releases, trazabilidad, food-tracker, flutter, v2]
---

# Changelog

Todos los cambios notables de **Victor Engineer - Food Tracker** se documentan en este archivo. El historial de la serie 1.x se archivó en [CHANGELOG_v1.md](./CHANGELOG_v1.md).

El formato se basa en [Keep a Changelog](https://keepachangelog.com/es-ES/1.0.0/) y este proyecto se adhiere a [Versionado Semántico](https://semver.org/lang/es/).

## [Unreleased]

- Sin cambios pendientes.

## [2.0.0] - 2026-12-29

### Added
- **Actualizador in-app ABI-aware y `versionCode` unificado (#80):** `ApkAsset` + `GitHubReleaseModel.selectAssetForAbis` (`arm64-v8a`, `armeabi-v7a`, `x86_64`, fallback `universal`), handler nativo `getSupportedAbis` en `MainActivity.kt`, descargas aisladas por ABI (`update_v<tag>_<abi>.apk` / `.part`), verificación SHA-256 estricta, insignia de variante en `InAppUpdateDialog` y `versionCode = 10000 + run_number` unificado en los 4 APKs (validado con `aapt2 dump badging` en CI).
- **Arquitectura Hexagonal estricta y guard de fronteras CI (#89, #91):** nuevas raíces `lib/core/domain/` (13 entidades puras), `lib/core/services/{media,nutrition}/` (8 servicios transversales) y composition root `lib/app/di/service_locator.dart` con `LocaleProvider` y `AnalysisQueueService.onMealCommitted`; `test/architecture/import_boundaries_test.dart` exige `0` imports `core/ -> features/` y `0` imports laterales internos entre slices.
- **Pipeline nativo single-pass y `VisionPayloadPreparer` (#92):** `ImageTransformHandler.kt` (pool de 2 hilos) genera en una sola decodificación JPEG principal `q74`, miniatura gate `512 px` y métricas `dHash`/luminancia/blur en Kotlin; `VisionPayloadPreparer` unifica `quality: 74` y evita recompresiones; multiángulo y OCR usan `file.path` (`MlKitService.ocrFromPath`).
- **Primitivas UI WCAG AA y 8 nuevos Goldens `Alchemist` (#94, #88, #81):** tokens `AppColors.primaryFill`/`successFill`/`aiFill`/`warningText`/`cardShadow`/`dockShadow`, `VeBottomSheetScaffold` (radio 22, drag handle, `SafeArea` + `viewInsets.bottom`), `VeDialogSurface`/`VeDialogHeader`, `parseLocalizedDouble`, 19+ claves ES/EN nuevas y 9 Golden Tests `Alchemist` CI deterministas (Light/Dark, `320dp`/`360dp`).

### Changed
- **Refrescamiento integral UI/UX 60 FPS (#94, #88, #81):** `VeFloatingBottomDock` opaco con `RepaintBoundary` (sin `BackdropFilter` blur jank) y scroll continuo en `AppShellView`; `CustomScrollView` + `SliverList.builder` en Dashboard (sin `%` duplicado, `DashboardFabMenu` lavanda); *Record Weight* movido a `VeAppBar` en Métricas (sin `IntrinsicHeight`, ordenación memoizada); acciones de Despensa en `VeAppBar` con filtro cacheado y `ListView.builder`; etiquetas sin truncados en Ajustes; `PopScope` en `UserProfileView` y `MealDetailView`; confirmaciones destructivas en `food_entry` y `dishware_settings`; Wavelogs aislado en `ValueNotifier<List<double>>` + `RepaintBoundary` con reloj a `1 Hz`; objetivos `>= 48 dp` y piso tipográfico `>= 11 px`.
- **Limpieza de código legado y runtime (#91, #93):** retirado `SettingsController` alias y todos los consumidores de producción de `MealController`, eliminados 3 archivos muertos y 4 interfaces sin consumidor, migrados `74 → 0` accesos directos `.instance` sin guarda en UI; deduplicados broadcasts in-flight en `HomeWidgetService`, único `notifyListeners()` en `DashboardController._loadAll()`, refresco único y retención acotada (20 tareas inactivas) en `AnalysisQueueService`, lookup FTS5 en `local_speech_meal_saver`, `close()` en los 5 clientes HTTP, dispose de `_ledCurve` y **`0` `Future.delayed(`** en `lib/`.

### Fixed
- **Almacenamiento seguro, Backup v4 y SQLite (#90):** `EncryptedStorageAdapter` delega íntegramente en `SecureStorageService` (elimina bypass de caché), `deleteAll()` limpia `_prefKeys` migradas, guardia `identical()` en `_inFlightReads`, mutación de caché solo tras escritura confirmada, borrado de copias legadas en Keystore tras migrar, reemplazo limpio de `user_profile` en Backup v4 (`ORDER BY updated_at DESC`), `txn.batch()` en `meal_images`, `pruneExpired()` programado en arranque para `ai_cache`/`barcode_cache`, `createIndices(db)` en `onUpgrade`, verificación de `PRAGMA recursive_triggers == 1` y guardia FTS5 contra errores transitorios (`SQLITE_BUSY`).
- **Voz BYOK y bugs reales en dispositivo TECNO CL6 (#82):** `analyzeMealText` añadido a `IAiVisionPort` y enrutamiento completo de voz/texto vía `AiVisionProviderFactory` (sin `GeminiVisionService` hardcodeado); `SettingsProfileController.loadLocale()` ahora emite `notifyListeners()` (corrige salto EN→ES al abrir Ajustes); rango inclusivo exacto de 30 días en Métricas (corrige `31 of 30`); carga real de `DailyGoals` en Métricas (corrige `Target: 2000 kcal`); `DateFormat` respeta el locale activo en `WeightHistoryBentoCard`.
