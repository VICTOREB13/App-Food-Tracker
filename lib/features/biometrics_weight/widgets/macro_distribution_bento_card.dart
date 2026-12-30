import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/domain/meal.dart';
import 'package:food_tracker/core/models/macro_distribution.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

class MacroDistributionBentoCard extends StatelessWidget {
  final List<Meal> meals;
  final DailyGoals? goals;

  const MacroDistributionBentoCard({
    super.key,
    required this.meals,
    this.goals,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveGoals = goals ??
        resolveService<SettingsProfileController>(() => SettingsProfileController.instance).dailyGoals;

    final daysSet = <String>{};
    for (final meal in meals) {
      daysSet.add('${meal.date.year}-${meal.date.month}-${meal.date.day}');
    }

    final activeDays = math.max(1, daysSet.length);
    final l10n = AppLocalizations.of(context);
    final hasData = meals.isNotEmpty;

    final totalProtein = meals.fold<double>(0.0, (acc, m) => acc + m.protein);
    final totalCarbs = meals.fold<double>(0.0, (acc, m) => acc + m.carbs);
    final totalFat = meals.fold<double>(0.0, (acc, m) => acc + m.fat);

    final avgProtein = hasData ? (totalProtein / activeDays) : 0.0;
    final avgCarbs = hasData ? (totalCarbs / activeDays) : 0.0;
    final avgFat = hasData ? (totalFat / activeDays) : 0.0;

    final distribution = MacroDistribution(
      protein: avgProtein,
      carbs: avgCarbs,
      fat: avgFat,
    );
    final totalCalories = distribution.totalCalories;

    final pctProtein = totalCalories > 0 ? (distribution.proteinCalories / totalCalories) * 100.0 : 0.0;
    final pctCarbs = totalCalories > 0 ? (distribution.carbsCalories / totalCalories) * 100.0 : 0.0;
    final pctFat = totalCalories > 0 ? (distribution.fatCalories / totalCalories) * 100.0 : 0.0;

    final segments = _buildBarSegments(
      proteinCal: distribution.proteinCalories,
      carbsCal: distribution.carbsCalories,
      fatCal: distribution.fatCalories,
    );

    return VeCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.protein.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.pie_chart_outline,
                  color: AppColors.protein,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.macroDistributionHeader,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.dailyAverage,
                      style: AppTypography.body(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textMuted(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Proportional Multi-Segment Bar (4/4/9 kcal split)
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 12,
              child: segments.isEmpty
                  ? Container(color: AppColors.border(context))
                  : Row(children: segments),
            ),
          ),
          const SizedBox(height: 16),

          // 3 Columns Breakdown
          Row(
            children: [
              Expanded(
                child: _buildMacroItem(
                  context,
                  label: l10n.protein,
                  grams: avgProtein,
                  distributionPct: pctProtein,
                  targetGrams: effectiveGoals.protein,
                  color: AppColors.protein,
                ),
              ),
              Container(width: 1, height: 56, color: AppColors.border(context)),
              Expanded(
                child: _buildMacroItem(
                  context,
                  label: l10n.carbs,
                  grams: avgCarbs,
                  distributionPct: pctCarbs,
                  targetGrams: effectiveGoals.carbs,
                  color: AppColors.carbs,
                ),
              ),
              Container(width: 1, height: 56, color: AppColors.border(context)),
              Expanded(
                child: _buildMacroItem(
                  context,
                  label: l10n.fat,
                  grams: avgFat,
                  distributionPct: pctFat,
                  targetGrams: effectiveGoals.fat,
                  color: AppColors.fat,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildBarSegments({required double proteinCal, required double carbsCal, required double fatCal}) {
    final entries = <(double, Color)>[(proteinCal, AppColors.protein), (carbsCal, AppColors.carbs), (fatCal, AppColors.fat)];
    final widgets = <Widget>[];
    for (final (cal, color) in entries) {
      final flex = (cal * 100).round().clamp(0, 100000);
      if (flex == 0) continue;
      if (widgets.isNotEmpty) widgets.add(const SizedBox(width: 2));
      widgets.add(Expanded(flex: flex, child: Container(color: color)));
    }
    return widgets;
  }

  Widget _buildMacroItem(
    BuildContext context, {
    required String label,
    required double grams,
    required double distributionPct,
    required double targetGrams,
    required Color color,
  }) {
    final goalPercent = targetGrams > 0 ? (grams / targetGrams * 100) : 0.0;
    final accentText = AppColors.textForAccent(context, color);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: AppTypography.body(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  grams.toStringAsFixed(0),
                  style: AppTypography.numeric(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary(context),
                  ),
                ),
                const SizedBox(width: 2),
                Text(
                  'g',
                  style: AppTypography.body(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${distributionPct.round()}% kcal',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.numeric(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: accentText,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            AppLocalizations.of(context).macroGoalTarget(
              goalPercent.toStringAsFixed(0),
              targetGrams.toStringAsFixed(0),
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.numeric(
              fontSize: 11,
              color: AppColors.textMuted(context),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
