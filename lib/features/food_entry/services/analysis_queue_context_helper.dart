import 'dart:io';
import 'dart:typed_data';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/decision_gate_service_interface.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/services/correction_memory_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.controller.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Helpers for queue localization, correction-memory prompt enrichment, and adaptive resizing.
class AnalysisQueueContextHelper {
  AnalysisQueueContextHelper._();

  static AppLocalizations l10nFor(String? language) =>
      (language ?? '').toLowerCase().startsWith('en')
          ? AppLocalizationsEn()
          : AppLocalizationsEs();

  static AppLocalizations currentL10n({SettingsProfileController? settingsController}) {
    final settings = settingsController ??
        resolveService<SettingsProfileController>(() => SettingsProfileController.instance);
    return l10nFor(settings.currentLocale?.languageCode);
  }

  /// Returns whether a Decision Gate outcome warrants 1024 px high-detail analysis.
  static bool isHighDetailDecision(DecisionGateResult? decision) {
    final complexity = decision?.dishComplexity.toLowerCase().trim();
    return complexity == 'complex' || complexity == 'extreme';
  }

  /// Formats a localized summary line of analyzed ingredients for `Meal.notes`.
  static String? formatIngredientsSummary(List<FoodItem> items, AppLocalizations l10n) =>
      items.isEmpty
          ? null
          : '${l10n.queueIngredientsPrefix}: ${items.map((e) => '${e.name} (${e.estimatedGrams.toStringAsFixed(0)}g)').join(', ')}';

  /// Loads persisted extra multi-angle frames from disk, falling back to in-memory bytes when empty.
  static Future<({List<Uint8List> bytes, List<String> paths})> loadExtraFrames({
    required List<String> extraImagePaths,
    required List<Uint8List>? inMemoryExtras,
  }) async {
    final extraBytes = <Uint8List>[];
    final loadedPaths = <String>[];
    for (final p in extraImagePaths) {
      final ef = File(p);
      if (await ef.exists()) {
        extraBytes.add(await ef.readAsBytes());
        loadedPaths.add(p);
      }
    }
    if (extraBytes.isEmpty && inMemoryExtras != null && inMemoryExtras.isNotEmpty) {
      extraBytes.addAll(inMemoryExtras);
    }
    return (bytes: extraBytes, paths: loadedPaths);
  }

  /// Appends persisted portion correction references and optional height-only
  /// anatomical scale cues (never caloric/macro goals) without throwing.
  static Future<String?> appendCorrectionContext(
    String? userContext, {
    required String language,
    DatabaseService? databaseService,
    CorrectionMemoryService? correctionMemoryService,
  }) async {
    final parts = <String>[];
    if (userContext != null && userContext.trim().isNotEmpty) {
      parts.add(userContext.trim());
    }
    final db = databaseService ?? resolveService<DatabaseService>(() => DatabaseService.instance);
    final memory = correctionMemoryService ??
        resolveService<CorrectionMemoryService>(() => CorrectionMemoryService.instance);
    try {
      final profile = await db.getUserProfile();
      if (profile != null && profile.height >= 120 && profile.height <= 230) {
        final h = profile.height.toStringAsFixed(0);
        final palm = (profile.height * 0.047).toStringAsFixed(1);
        final fist = (profile.height * 0.045).toStringAsFixed(1);
        final isEn = language.toLowerCase().startsWith('en');
        parts.add(isEn
            ? 'Optional physical scale reference (no caloric goals): diner height $h cm (palm width ~$palm cm, fist ~$fist cm). Use only if a hand appears holding or next to the food.'
            : 'Referencia física opcional de escala (sin metas calóricas): estatura $h cm (palma ~$palm cm, puño ~$fist cm). Úsala solo si aparece una mano sosteniendo o junto al plato.');
      }
    } catch (_) {}
    try {
      final corrCtx = await memory.buildPromptContext(
        language: language,
      );
      if (corrCtx.isNotEmpty) parts.add(corrCtx);
    } catch (_) {}
    return parts.isEmpty ? userContext : parts.join('\n\n');
  }

  /// Loads default dishware geometry and relevance-ranked pantry context safely.
  static Future<({double? diameter, double? depth, String? shape, String? pantry})>
      loadPlateAndPantryContext({
    required double? dishwareDiameterCm,
    required double? dishDepthCm,
    required String? dishShape,
    required String? userContext,
    DatabaseService? databaseService,
  }) async {
    final db = databaseService ?? resolveService<DatabaseService>(() => DatabaseService.instance);
    double? diameter = dishwareDiameterCm, depth = dishDepthCm;
    String? shape = dishShape, pantryCtx;
    try {
      if (diameter == null || depth == null || shape == null) {
        final defDish = await db.dishwareDao.getDefaultDishware();
        diameter ??= defDish?.diameterCm;
        depth ??= defDish?.depthCm;
        shape ??= defDish?.shape;
      }
      pantryCtx = await db.getRelevantPantryPromptContext(
        contextHint: userContext,
      );
    } catch (_) {}
    final effectivePantry = (pantryCtx != null && pantryCtx.isNotEmpty) ? pantryCtx : null;
    return (diameter: diameter, depth: depth, shape: shape, pantry: effectivePantry);
  }

  /// Re-compresses the original primary frame at 1024px when Decision Gate flags high complexity.
  static Future<Uint8List> maybeUpgradePrimaryToHighDetail({
    required Uint8List currentBytes,
    required Uint8List? originalRawBytes,
    required DecisionGateResult? decision,
    ImageProcessingService? imageService,
  }) async {
    if (originalRawBytes == null || !isHighDetailDecision(decision)) return currentBytes;
    final images = imageService ??
        resolveService<ImageProcessingService>(() => ImageProcessingService.instance);
    try {
      return await images.compressAndResizeAsync(
        originalRawBytes,
        targetMaxDimension: ImageProcessingService.highDetailDimension,
      );
    } catch (_) {
      return currentBytes;
    }
  }
}
