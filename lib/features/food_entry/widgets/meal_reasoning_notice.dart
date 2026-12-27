import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/food_entry/services/atwater_validator.dart';

/// Notice banner for skipped Decision Gate pre-checks.
class MealReasoningGateNotice extends StatelessWidget {
  final String notice;
  final String trimmedReason;

  const MealReasoningGateNotice({
    super.key,
    required this.notice,
    required this.trimmedReason,
  });

  @override
  Widget build(BuildContext context) {
    final textSecondary = AppColors.textSecondary(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Icons.info_outline_rounded, size: 15, color: textSecondary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  notice,
                  style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600, color: textSecondary),
                ),
                if (trimmedReason.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(trimmedReason, style: AppTypography.body(fontSize: 11, color: textSecondary)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Notice banner explaining why a fallback inference model was used.
class MealReasoningFallbackNotice extends StatelessWidget {
  final String reason;
  final bool isEn;

  const MealReasoningFallbackNotice({
    super.key,
    required this.reason,
    required this.isEn,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    const accent = AppColors.caloriesFlame;
    final textSecondary = AppColors.textSecondary(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: isDark ? 0.35 : 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.alt_route_rounded, size: 15, color: accent),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEn ? 'Fallback model used' : 'Se usó un modelo de reserva',
                  style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600, color: accent),
                ),
                const SizedBox(height: 2),
                Text(reason, style: AppTypography.body(fontSize: 11, color: textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Advisory Atwater calorie consistency warning section.
class MealReasoningAtwaterNotice extends StatelessWidget {
  final bool isEn;
  final Color warnColor;
  final List<AtwaterCheckResult> atwaterWarnings;
  final String? titleOverride;

  const MealReasoningAtwaterNotice({
    super.key,
    required this.isEn,
    required this.warnColor,
    required this.atwaterWarnings,
    this.titleOverride,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final textPrimary = AppColors.textPrimary(context);
    final textSecondary = AppColors.textSecondary(context);
    final header = titleOverride ??
        (isEn ? 'Check calories (Atwater)' : 'Revisar calorías (Atwater)');
    final footnote = isEn
        ? 'Advisory only. Your meal is saved unchanged.'
        : 'Aviso informativo. La comida se guarda sin cambios.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.carbs.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.carbs.withValues(alpha: isDark ? 0.35 : 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 15, color: warnColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  header,
                  style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w700, color: warnColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final w in atwaterWarnings)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                isEn
                    ? '${w.itemName}: ${w.reportedCalories.round()} kcal vs ${w.expectedCalories.round()} kcal expected'
                    : '${w.itemName}: ${w.reportedCalories.round()} kcal vs ${w.expectedCalories.round()} kcal estimadas',
                style: AppTypography.body(fontSize: 12, color: textPrimary),
              ),
            ),
          const SizedBox(height: 2),
          Text(footnote, style: AppTypography.body(fontSize: 11, color: textSecondary)),
        ],
      ),
    );
  }
}
