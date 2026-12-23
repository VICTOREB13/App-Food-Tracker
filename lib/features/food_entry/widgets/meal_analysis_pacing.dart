import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Helper to simulate smooth, realistic pacing during Gemini Vision analysis (up to 60-90s)
/// without premature jumps, keeping users visually engaged across distinct stages.
class MealAnalysisPacing {
  static const double initialProgress = 0.05;
  static const double maxPacingProgress = 0.95;

  static String getStageMessage(double progress, AppLocalizations l10n) {
    if (progress < 0.20) return l10n.analysisStageOptimizing;
    if (progress < 0.45) return l10n.analysisStageConnecting;
    if (progress < 0.70) return l10n.analysisStageVolumetric;
    if (progress < 0.85) return l10n.analysisStageDensities;
    if (progress < 1.0) return l10n.analysisStageMacros;
    return l10n.analysisStageComplete;
  }

  static double nextProgress(double currentProgress) {
    if (currentProgress < 0.20) return (currentProgress + 0.007).clamp(0.0, 0.20);
    if (currentProgress < 0.45) return (currentProgress + 0.0078).clamp(0.0, 0.45);
    if (currentProgress < 0.70) return (currentProgress + 0.0057).clamp(0.0, 0.70);
    if (currentProgress < 0.85) return (currentProgress + 0.0038).clamp(0.0, 0.85);
    if (currentProgress < maxPacingProgress) {
      return (currentProgress + 0.0025).clamp(0.0, maxPacingProgress);
    }
    return maxPacingProgress;
  }
}

/// Interactive banner displayed in AnalysisProgressBanner when DecisionGate detects
/// non-food or low quality, offering retake or analyze anyway actions.
class DecisionGateWarningBanner extends StatelessWidget {
  final bool isFood;
  final String imageQuality;
  final VoidCallback onRetakePhoto;
  final VoidCallback onAnalyzeAnyway;

  const DecisionGateWarningBanner({
    super.key,
    required this.isFood,
    required this.imageQuality,
    required this.onRetakePhoto,
    required this.onAnalyzeAnyway,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = AppColors.isDark(context);
    final warningColor = !isFood ? AppColors.caloriesFlame : AppColors.carbs;
    final warningText = AppColors.textForAccent(context, warningColor);
    final title = !isFood ? l10n.decisionNotFoodTitle : l10n.decisionLowQualityTitle;
    final subtitle = !isFood ? l10n.decisionNotFoodSubtitle : l10n.decisionLowQualitySubtitle;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: warningColor.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: warningColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 16, color: warningText),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.body(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: warningText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context)),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 6,
              children: [
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    foregroundColor: AppColors.textPrimary(context),
                  ),
                  onPressed: onRetakePhoto,
                  child: Text(
                    l10n.decisionRetakePhoto,
                    style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    elevation: 0,
                    backgroundColor: warningColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: onAnalyzeAnyway,
                  child: Text(
                    l10n.decisionAnalyzeAnyway,
                    style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Warning chip displayed when MealAnalysisResult has isPartial: true.
class MealAnalysisPartialWarningChip extends StatelessWidget {
  const MealAnalysisPartialWarningChip({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = AppColors.isDark(context);
    final warningText = AppColors.textForAccent(context, AppColors.caloriesFlame);

    return Tooltip(
      message: l10n.aiPartialTooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.caloriesFlame.withValues(alpha: isDark ? 0.16 : 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.caloriesFlame.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warning_amber_rounded, size: 12, color: warningText),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                l10n.aiPartialAnalysis,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: warningText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
