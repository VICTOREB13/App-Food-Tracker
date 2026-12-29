import 'dart:io';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/image_processing_service_interface.dart';
import 'package:food_tracker/core/services/media/image_processing_service.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/confirmation_dialog.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_detail_image_helper.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

Future<bool> confirmAndDeleteMeal(BuildContext context, Meal meal) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showVeConfirmationDialog(
    context,
    title: l10n.deleteMealConfirmTitle,
    message: l10n.deleteMealConfirmMessage,
    confirmLabel: l10n.delete,
    isDestructive: true,
  );
  if (confirmed != true) return false;
  try {
    final imageService = resolveService<IImageProcessingService>(() => ImageProcessingService.instance);
    for (final path in meal.allImagePaths) {
      await imageService.deleteMealImage(path);
    }
    await resolveService<FoodEntryController>(() => FoodEntryController.instance).deleteMeal(meal);
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.deleteMealError('$e')),
          backgroundColor: AppColors.primary,
        ),
      );
    }
    return false;
  }
}

Future<bool> saveMealEntry({
  required BuildContext context,
  required Meal? initialMeal,
  required String name,
  required String mealType,
  required DateTime date,
  required String? imagePath,
  List<String>? extraImagePaths,
  required double calories,
  required double protein,
  required double carbs,
  required double fat,
  double? fiber,
  double? sodium,
  double? sugar,
  required String? notes,
  required List<FoodItem> items,
  String? aiBreakdownJson,
}) async {
  final l10n = AppLocalizations.of(context);
  if (name.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.pleaseEnterDishName)),
    );
    return false;
  }

  final renameResult = await MealDetailImageHelper.renameIfMealTypeChanged(
    initialMeal: initialMeal,
    mealType: mealType,
    date: date,
    imagePath: imagePath,
    extraImagePaths: extraImagePaths ?? initialMeal?.extraImagePaths ?? const [],
  );

  try {
    final effectiveJson = aiBreakdownJson ?? initialMeal?.aiBreakdownJson;
    final baseMeal = (initialMeal ?? Meal(name: name, mealType: mealType, date: date)).copyWith(
      name: name,
      mealType: mealType,
      date: date,
      imagePath: renameResult.primaryPath,
      extraImagePaths: renameResult.extraPaths,
      calories: calories,
      protein: protein,
      carbs: carbs,
      fat: fat,
      fiber: fiber ?? 0.0,
      sodium: sodium ?? 0.0,
      sugar: sugar ?? 0.0,
      notes: notes,
      aiBreakdownJson: effectiveJson,
    );

    final updated = items.isNotEmpty
        ? baseMeal.recalculateFromItems(items)
        : baseMeal.copyWith(aiBreakdownJson: null);
    await resolveService<FoodEntryController>(() => FoodEntryController.instance).upsertMeal(updated);
    await MealDetailImageHelper.deleteReplacedImages(
      initialMeal: initialMeal,
      activePaths: updated.allImagePaths.toSet(),
      renamedPairs: renameResult.renamedPairs,
    );
    return true;
  } catch (e) {
    await MealDetailImageHelper.rollbackRenames(renameResult.renamedPairs);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.saveMealError('$e')),
          backgroundColor: AppColors.primary,
        ),
      );
    }
    return false;
  }
}

Future<MealAnalysisResult?> reanalyzeMealWithAi({
  required BuildContext context,
  required String? imagePath,
  List<String> extraImagePaths = const [],
  required String currentDishName,
  required String currentNotes,
  required List<FoodItem> currentItems,
  double? dishwareDiameterCm,
  double? dishDepthCm,
  String? dishShape,
  String? pantryContext,
  String? language,
  bool highDetail = false,
  IVisionModelProvider? visionServiceOverride,
  Future<Uint8List> Function(String path)? fileBytesReader,
}) async {
  if (imagePath == null) return null;
  final l10n = AppLocalizations.of(context);
  final effectiveLanguage = language ??
      resolveService<SettingsProfileController>(() => SettingsProfileController.instance).currentLocale?.languageCode ??
      Localizations.maybeLocaleOf(context)?.languageCode ??
      'es';
  final file = File(imagePath);
  if (!file.existsSync()) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.imageFileNotFoundError)),
      );
    }
    return null;
  }

  final storage = resolveService<SecureStorageService>(() => SecureStorageService.instance);
  final activeProvider = await storage.getAiInferenceProvider();
  final apiKey = await storage.getApiKeyForProvider(activeProvider);
  if (apiKey == null || apiKey.trim().isEmpty) {
    if (context.mounted) {
      final isEn = effectiveLanguage.toLowerCase().startsWith('en');
      final missingMsg = activeProvider == AiInferenceProvider.gemini
          ? l10n.configureGeminiKeyInProfile
          : (isEn
              ? 'Configure your ${activeProvider.displayName} API key in Settings.'
              : 'Configura tu API Key de ${activeProvider.displayName} en Ajustes.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(missingMsg), backgroundColor: AppColors.primary),
      );
    }
    return null;
  }

  try {
    final config = await AnalysisProviderHelper.resolve(storage: storage);
    final visionProvider = visionServiceOverride ??
        AnalysisProviderHelper.buildProvider(config: config);

    double? diameter = dishwareDiameterCm;
    double? depth = dishDepthCm;
    String? shape = dishShape;
    String? pantryCtx = pantryContext;
    try {
      final db = resolveService<DatabaseService>(() => DatabaseService.instance);
      if (diameter == null || depth == null || shape == null) {
        final defDish = await db.dishwareDao.getDefaultDishware();
        diameter ??= defDish?.diameterCm;
        depth ??= defDish?.depthCm;
        shape ??= defDish?.shape;
      }
      final pantryHint = '$currentDishName $currentNotes'.trim();
      pantryCtx ??= await db.getRelevantPantryPromptContext(
        contextHint: pantryHint.isEmpty ? null : pantryHint,
      );
    } catch (_) {}
    final effectivePantry = (pantryCtx != null && pantryCtx.trim().isNotEmpty) ? pantryCtx : null;

    final bytes = fileBytesReader != null ? await fileBytesReader(imagePath) : await file.readAsBytes();
    final extraBytes = await MealDetailImageHelper.readExtraFrames(
      extraImagePaths,
      fileBytesReader: fileBytesReader,
    );
    final itemsSummary = currentItems.isNotEmpty
        ? currentItems.map((e) => '${e.name}: ${e.estimatedGrams.toStringAsFixed(0)}g').join(', ')
        : 'sin ingredientes';

    final String? userContext = (currentDishName.isEmpty && currentItems.isEmpty)
        ? (currentNotes.isNotEmpty ? 'Notas/Indicaciones del comensal: "$currentNotes"' : null)
        : 'El comensal corrigió ingredientes del plato: '
            'Plato: "$currentDishName", Notas/Indicaciones: "$currentNotes", Ingredientes actuales: $itemsSummary. '
            'Desglosa CADA ingrediente de forma independiente con sus gramos y macronutrientes reales ajustados a las indicaciones del comensal. PROHIBIDO unificar todo en un solo ingrediente o usar 200g genéricos.';

    final analysis = extraBytes.isNotEmpty
        ? await visionProvider.analyzeVideoFramesMeal(
            frameBytesList: [bytes, ...extraBytes],
            userNotes: userContext,
            dishwareDiameterCm: diameter,
            dishDepthCm: depth,
            dishShape: shape,
            pantryContext: effectivePantry,
            skipDecisionGate: true,
            thinkingLevel: config.thinkingLevel,
            maxOutputTokens: config.maxOutputTokens,
            language: effectiveLanguage,
            highDetail: highDetail,
          )
        : await visionProvider.analyzeMealPhoto(
            rawImageBytes: bytes,
            userContext: userContext,
            dishwareDiameterCm: diameter,
            dishDepthCm: depth,
            dishShape: shape,
            pantryContext: effectivePantry,
            skipDecisionGate: true,
            thinkingLevel: config.thinkingLevel,
            maxOutputTokens: config.maxOutputTokens,
            language: effectiveLanguage,
            highDetail: highDetail,
          );

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.mealReanalyzedSuccess), backgroundColor: AppColors.success),
      );
    }
    return analysis;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.reanalyzeMealError('$e')), backgroundColor: AppColors.primary),
      );
    }
    return null;
  }
}
