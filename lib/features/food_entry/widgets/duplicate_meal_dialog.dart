import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_dialog_header.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/services/image_quality_analyzer.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// User choice when a perceptual `dHash` match is found in recent logged meals.
enum DuplicateMealChoice { reuse, reanalyze }

/// Non-blocking confirmation dialog offering 0-token reuse vs fresh AI analysis.
Future<DuplicateMealChoice?> showDuplicateMealDialog(
  BuildContext context, {
  required Meal match,
  required int distance,
}) {
  final l10n = AppLocalizations.of(context);
  return showDialog<DuplicateMealChoice>(
    context: context,
    builder: (ctx) => VeDialogSurface(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VeDialogHeader(
              title: l10n.duplicateMealDialogTitle,
              icon: Icons.compare_outlined,
              iconColor: AppColors.primary,
            ),
            const SizedBox(height: 12),
            Text(
              l10n.duplicateMealDialogBody(match.name, distance),
              style: AppTypography.body(fontSize: 13, color: AppColors.textPrimary(ctx)),
            ),
            const SizedBox(height: 6),
            Text(
              '${match.calories.round()} kcal • P: ${match.protein.round()}g • C: ${match.carbs.round()}g • ${l10n.macroFatShort}: ${match.fat.round()}g',
              style: AppTypography.numeric(fontSize: 12, color: AppColors.textSecondary(ctx)),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () => Navigator.of(ctx).pop(DuplicateMealChoice.reanalyze),
                  child: Text(l10n.duplicateMealReanalyzeAction),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryFill,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: () => Navigator.of(ctx).pop(DuplicateMealChoice.reuse),
                  child: Text(l10n.duplicateMealReuseAction),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Formats soft image-quality advisory codes into localized plain-language labels.
String formatImageQualityWarnings(AppLocalizations l10n, ImageQualityReport report) {
  final labels = <String>[
    if (report.isLowResolution) l10n.imageQualityLowRes,
    if (report.isBlurry) l10n.imageQualityBlurry,
    if (report.isOverexposed) l10n.imageQualityOverexposed,
    if (report.isDark) l10n.imageQualityDark,
  ];
  return l10n.imageQualitySoftWarning(labels.join(', '));
}

/// Clones a previously analyzed [Meal] onto [date] and [mealType] with 0 API tokens.
Meal cloneMealForReuse(
  Meal source, {
  required DateTime date,
  required String mealType,
  String? imageDhash,
}) =>
    Meal(
      name: source.name,
      mealType: mealType,
      date: date,
      imagePath: source.imagePath,
      imageDhash: imageDhash ?? source.imageDhash,
      calories: source.calories,
      protein: source.protein,
      carbs: source.carbs,
      fat: source.fat,
      fiber: source.fiber,
      sodium: source.sodium,
      sugar: source.sugar,
      notes: source.notes,
      aiBreakdownJson: source.aiBreakdownJson,
    );
