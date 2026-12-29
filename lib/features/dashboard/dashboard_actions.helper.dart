import 'dart:io';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/constants/app_constants.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/app_update_service_interface.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/barcode_scanner_dialog.dart';
import 'package:food_tracker/features/biometrics_weight/biometrics_weight.dart';
import 'package:food_tracker/features/dashboard/widgets/api_key_prompt_dialog.dart';
import 'package:food_tracker/features/dashboard/widgets/quick_meal_dialog.dart';
import 'package:food_tracker/features/dashboard/widgets/recommendations/what_to_eat_sheet.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/food_entry/widgets/duplicate_meal_dialog.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_image_picker.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';
import 'package:food_tracker/features/settings_profile/widgets/in_app_update_dialog.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'dashboard.controller.dart';

/// Stateless action and deep-link handlers extracted from [DashboardView].
abstract final class DashboardActionsHelper {
  static bool _hasCheckedForUpdatesInSession = false;

  static void _showSnack(BuildContext context, String text, {Color? bg, int seconds = 4, SnackBarAction? action}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), backgroundColor: bg, duration: Duration(seconds: seconds), action: action));
  }

  static Future<void> checkUpdateSilently(BuildContext context) async {
    if (_hasCheckedForUpdatesInSession) return;
    _hasCheckedForUpdatesInSession = true;
    try {
      if (!getIt.isRegistered<IAppUpdateService>()) return;
      final service = getIt<IAppUpdateService>();
      final release = await service.checkLatestRelease();
      if (!context.mounted || release == null) return;
      if (service.isUpdateAvailable(AppConstants.appVersion, release.tagName)) {
        final l10n = AppLocalizations.of(context);
        _showSnack(context, l10n.updateAvailable(release.tagName), seconds: 8,
            action: SnackBarAction(label: l10n.viewUpdateAction, textColor: AppColors.primaryLight, onPressed: () => showInAppUpdateDialog(context, release: release)));
      }
    } catch (_) {}
  }

  static void handleWidgetDeepLink(BuildContext context, DashboardController controller, Uri uri, {ValueChanged<int>? onNavigateToTab}) {
    final action = uri.host.isNotEmpty ? uri.host : uri.path.replaceAll('/', '');
    switch (action) {
      case 'scan_food': handleAiPhotoScan(context, controller, ImageSource.camera);
      case 'scan_barcode': handleBarcodeScan(context, controller);
      case 'new_meal': openManualEntry(context, controller);
      case 'quick_meal': handleQuickMeal(context, controller);
      case 'add_water': handleQuickWater(context, controller);
      case 'metrics':
        if (onNavigateToTab != null) {
          onNavigateToTab(1);
        } else {
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MetricsScreen()));
        }
      case 'fasting': Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  static Future<bool> _ensureApiKeyOrPrompt(
    BuildContext context, {
    SecureStorageService? storageService,
  }) async {
    final storage = storageService ?? resolveService<SecureStorageService>(() => SecureStorageService.instance);
    final activeProvider = await storage.getAiInferenceProvider();
    final apiKey = await storage.getApiKeyForProvider(activeProvider);
    if (!context.mounted) return false;
    if (apiKey == null || apiKey.trim().isEmpty) {
      showApiKeyPromptDialog(context);
      return false;
    }
    return true;
  }

  static Future<void> handleAiPhotoScan(
    BuildContext context,
    DashboardController controller, [
    ImageSource source = ImageSource.camera,
    SecureStorageService? storageService,
    ImageProcessingService? imageService,
    DatabaseService? databaseService,
    AnalysisQueueService? analysisQueueService,
  ]) async {
    if (!await _ensureApiKeyOrPrompt(context, storageService: storageService)) return;
    XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 85,
      );
      if (file == null || !context.mounted) return;
      final mealType = ImageProcessingService.inferMealTypeByTime();
      final images = imageService ?? resolveService<ImageProcessingService>(() => ImageProcessingService.instance);
      final db = databaseService ?? resolveService<DatabaseService>(() => DatabaseService.instance);
      final queue = analysisQueueService ?? resolveService<AnalysisQueueService>(() => AnalysisQueueService.instance);
      Uint8List? fallbackBytes;
      final ({Uint8List bytes, ImageQualityReport? quality}) preflight;
      if (file.path.trim().isNotEmpty && await File(file.path).exists()) {
        preflight = await images.compressAndAnalyzeFileAsync(file.path);
      } else {
        fallbackBytes = await file.readAsBytes();
        if (!context.mounted) return;
        preflight = await images.compressAndAnalyzeAsync(fallbackBytes);
      }
      if (!context.mounted) return;
      final quality = preflight.quality;
      if (quality != null && context.mounted) {
        final match = await db.findSimilarMealByDhash(quality.dHash);
        if (match != null && context.mounted) {
          final choice = await showDuplicateMealDialog(context, match: match.meal, distance: match.distance);
          if (!context.mounted) return;
          if (choice == DuplicateMealChoice.reuse) {
            final reused = cloneMealForReuse(
              match.meal,
              date: controller.selectedDate,
              mealType: mealType,
              imageDhash: quality.dHash,
            );
            await controller.saveMeal(reused);
            if (context.mounted) {
              _showSnack(context, AppLocalizations.of(context).duplicateMealReusedSnack(reused.name), bg: AppColors.success, seconds: 3);
            }
            return;
          }
        }
        if (quality.hasSoftWarning && context.mounted) {
          _showSnack(context, formatImageQualityWarnings(AppLocalizations.of(context), quality), seconds: 3);
        }
      }
      final rawBytes = fallbackBytes ?? (quality != null ? await file.readAsBytes() : preflight.bytes);
      if (!context.mounted) return;
      await queue.enqueueMealAnalysis(
        rawImageBytes: rawBytes,
        precompressedBytes: preflight.bytes,
        imageDhash: quality?.dHash,
        mealType: mealType,
        date: controller.selectedDate,
      );
      if (context.mounted) _showSnack(context, AppLocalizations.of(context).analyzingMealBackground, bg: AppColors.primary, seconds: 3);
    } catch (e) {
      if (context.mounted) _showSnack(context, AppLocalizations.of(context).genericError('$e'), bg: AppColors.primary);
    } finally {
      final tempPath = file?.path;
      if (tempPath != null && tempPath.isNotEmpty) {
        try {
          final tempFile = File(tempPath);
          if (await tempFile.exists()) await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  static Future<void> handleMultiAngleScan(
    BuildContext context,
    DashboardController controller, {
    SecureStorageService? storageService,
    AnalysisQueueService? analysisQueueService,
  }) async {
    if (!await _ensureApiKeyOrPrompt(context, storageService: storageService) || !context.mounted) return;
    final frames = await pickMultiAngleMealImages(context: context);
    if (frames == null || frames.isEmpty || !context.mounted) return;
    final queue = analysisQueueService ?? resolveService<AnalysisQueueService>(() => AnalysisQueueService.instance);
    await queue.enqueueMultiAngleMealAnalysis(rawFramesBytes: frames, mealType: ImageProcessingService.inferMealTypeByTime(), date: controller.selectedDate);
    if (context.mounted) _showSnack(context, AppLocalizations.of(context).analyzingMealBackground, bg: AppColors.primary, seconds: 3);
  }

  static Future<void> handleBarcodeScan(BuildContext context, DashboardController controller) async {
    final PantryItem? item = await showBarcodeScannerDialog(context);
    if (item == null || !context.mounted) return;
    final brandSuffix = (item.brand != null && item.brand!.trim().isNotEmpty) ? ' (${item.brand!.trim()})' : '';
    final displayName = '${item.name}$brandSuffix';
    final barcodeSuffix = (item.barcode != null && item.barcode!.trim().isNotEmpty) ? ' • ${item.barcode!.trim()}' : '';
    final foodItem = FoodItem(
      name: displayName,
      estimatedGrams: item.servingSize > 0 ? item.servingSize : 100,
      calories: item.calories,
      protein: item.protein,
      carbs: item.carbs,
      fat: item.fat,
      fiber: item.fiber,
      sodium: item.sodium,
      sugar: item.sugar,
      visualJustification: '${AppLocalizations.of(context).barcodeScannedDefaultNote}$barcodeSuffix',
    );
    final meal = Meal(
      name: displayName,
      date: controller.selectedDate,
      calories: item.calories,
      protein: item.protein,
      carbs: item.carbs,
      fat: item.fat,
      fiber: item.fiber,
      sodium: item.sodium,
      sugar: item.sugar,
      notes: (item.barcode != null && item.barcode!.trim().isNotEmpty) ? 'barcode:${item.barcode!.trim()}' : null,
    ).recalculateFromItems([foodItem]);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => MealDetailView(initialMeal: meal)));
  }

  static void openManualEntry(BuildContext context, DashboardController controller, {String? defaultType}) {
    final type = defaultType ?? ImageProcessingService.inferMealTypeByTime(controller.selectedDate);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => MealDetailView(defaultMealType: type)));
  }

  static Future<void> handleQuickWater(BuildContext context, DashboardController controller) async {
    final l10n = AppLocalizations.of(context);
    try {
      await controller.logWater(mealName: l10n.quickWaterMealName, notes: l10n.quickHydrationNote);
      if (context.mounted) _showSnack(context, l10n.waterLoggedSuccess, bg: AppColors.water, seconds: 2);
    } catch (e) {
      if (context.mounted) _showSnack(context, l10n.waterLogError('$e'), bg: AppColors.primary);
    }
  }

  static Future<void> handleQuickMeal(BuildContext context, DashboardController controller) async {
    final quickMeal = await showQuickMealDialog(context, date: controller.selectedDate);
    if (quickMeal == null || !context.mounted) return;
    final l10n = AppLocalizations.of(context);
    try {
      await controller.saveMeal(quickMeal);
      if (context.mounted) _showSnack(context, l10n.quickMealLoggedSuccess(quickMeal.name, quickMeal.calories.toInt().toString()), bg: AppColors.protein);
    } catch (e) {
      if (context.mounted) _showSnack(context, l10n.quickMealLogError('$e'), bg: AppColors.primary);
    }
  }

  static void openWhatToEatSheet(BuildContext context, DashboardController controller) {
    showModalBottomSheet<void>(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (_) => WhatToEatSheet(date: controller.selectedDate),
    );
  }
}
