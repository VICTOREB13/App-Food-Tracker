import 'dart:typed_data';
import 'package:food_tracker/core/interfaces/decision_gate_service_interface.dart';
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

  static AppLocalizations currentL10n() =>
      l10nFor(SettingsProfileController.instance.currentLocale?.languageCode);

  /// Appends persisted portion correction references when available without throwing.
  static Future<String?> appendCorrectionContext(
    String? userContext, {
    required String language,
  }) async {
    try {
      final corrCtx = await CorrectionMemoryService.instance.buildPromptContext(
        language: language,
      );
      if (corrCtx.isEmpty) return userContext;
      if (userContext != null && userContext.trim().isNotEmpty) {
        return '$userContext\n\n$corrCtx';
      }
      return corrCtx;
    } catch (_) {
      return userContext;
    }
  }

  /// Re-compresses the original primary frame at 1024px when Decision Gate flags high complexity.
  static Future<Uint8List> maybeUpgradePrimaryToHighDetail({
    required Uint8List currentBytes,
    required Uint8List? originalRawBytes,
    required DecisionGateResult? decision,
  }) async {
    if (originalRawBytes == null) return currentBytes;
    final complexity = decision?.dishComplexity.toLowerCase().trim();
    if (complexity != 'complex' && complexity != 'extreme') {
      return currentBytes;
    }
    try {
      return await ImageProcessingService.instance.compressAndResizeAsync(
        originalRawBytes,
        targetMaxDimension: ImageProcessingService.highDetailDimension,
      );
    } catch (_) {
      return currentBytes;
    }
  }
}
