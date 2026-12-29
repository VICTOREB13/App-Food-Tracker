import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/domain/meal.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';

class CalorieComplianceBentoCard extends StatelessWidget {
  final List<Meal> meals;
  final int days;
  final DailyGoals? goals;

  const CalorieComplianceBentoCard({
    super.key,
    required this.meals,
    this.days = 30,
    this.goals,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveGoals = goals ??
        resolveService<SettingsProfileController>(() => SettingsProfileController.instance).dailyGoals;
    final targetCalories = effectiveGoals.calories;

    // Group meals by day to calculate true daily average
    final dailyTotals = <String, double>{};
    for (final meal in meals) {
      final key = '${meal.date.year}-${meal.date.month}-${meal.date.day}';
      dailyTotals[key] = (dailyTotals[key] ?? 0.0) + meal.calories;
    }

    final totalCalories = meals.fold<double>(0.0, (acc, m) => acc + m.calories);
    final activeDays = dailyTotals.length;
    final avgCalories = activeDays > 0 ? (totalCalories / activeDays) : 0.0;

    final double progressFraction = targetCalories > 0
        ? (avgCalories / targetCalories).clamp(0.0, 1.5)
        : 0.0;
    final int compliancePercent = targetCalories > 0
        ? ((avgCalories / targetCalories) * 100).toInt()
        : 0;

    final l10n = AppLocalizations.of(context);

    final String statusText;
    final Color statusColor;
    if (targetCalories <= 0) {
      statusText = l10n.noTarget;
      statusColor = AppColors.textSecondary(context);
    } else if (avgCalories == 0) {
      statusText = l10n.noLogs;
      statusColor = AppColors.textSecondary(context);
    } else if (avgCalories < targetCalories - 200) {
      statusText = l10n.healthyDeficit;
      statusColor = AppColors.protein;
    } else if ((avgCalories - targetCalories).abs() <= 200) {
      statusText = l10n.maintenanceBalance;
      statusColor = AppColors.carbs;
    } else {
      statusText = l10n.surplus;
      statusColor = AppColors.primaryLight;
    }

    return VeCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.calories.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Icon(
                  Icons.local_fire_department_outlined,
                  color: AppColors.calories,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.calories.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: AppColors.textSecondary(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              statusText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.textForAccent(context, statusColor),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Big value & target
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  avgCalories.toStringAsFixed(0),
                  style: AppTypography.numeric(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary(context),
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  l10n.kcalPerDay,
                  style: AppTypography.body(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            l10n.targetCaloriesCompliance(targetCalories.toStringAsFixed(0), compliancePercent.toString()),
            style: AppTypography.numeric(
              fontSize: 11,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 10),

          // Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progressFraction.clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: AppColors.border(context),
              valueColor: AlwaysStoppedAnimation<Color>(
                progressFraction > 1.0 ? AppColors.primaryLight : AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 8),

          // Days registered footer
          Text(
            l10n.daysWithIntake(activeDays.toString(), days.toString()),
            style: AppTypography.numeric(
              fontSize: 11,
              color: AppColors.textMuted(context),
            ),
          ),
        ],
      ),
    );
  }
}
