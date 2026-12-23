import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'weekly_digest_tiles.dart';

/// Bento card presenting weekly nutritional averages, net calorie balance, and macro consistency.
class WeeklyDigestCard extends StatelessWidget {
  final List<Meal> meals;
  final DailyGoals goals;

  const WeeklyDigestCard({
    super.key,
    required this.meals,
    required this.goals,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = today.subtract(const Duration(days: 6));

    final recentMeals = meals.where((m) {
      final mDate = DateTime(m.date.year, m.date.month, m.date.day);
      return !mDate.isBefore(weekStart) && !mDate.isAfter(today);
    }).toList();

    final daysMap = <String, double>{};
    double totalProtein = 0.0;
    double totalCarbs = 0.0;
    double totalFat = 0.0;
    double totalCalories = 0.0;

    for (final m in recentMeals) {
      final key = '${m.date.year}-${m.date.month}-${m.date.day}';
      daysMap[key] = (daysMap[key] ?? 0.0) + m.calories;
      totalCalories += m.calories;
      totalProtein += m.protein;
      totalCarbs += m.carbs;
      totalFat += m.fat;
    }

    final activeDays = daysMap.length;
    final avgCalories = activeDays > 0 ? totalCalories / activeDays : 0.0;
    final avgProtein = activeDays > 0 ? totalProtein / activeDays : 0.0;
    final avgCarbs = activeDays > 0 ? totalCarbs / activeDays : 0.0;
    final avgFat = activeDays > 0 ? totalFat / activeDays : 0.0;

    final weeklyTarget = goals.calories * 7.0;
    final cumulativeBalance = totalCalories - weeklyTarget;
    final isSurplus = cumulativeBalance > 50.0;
    final isDeficit = cumulativeBalance < -50.0;

    final calAdherence = goals.calories > 0
        ? ((avgCalories / goals.calories) * 100).clamp(0, 200).toInt()
        : 0;

    final primaryText = AppColors.textForAccent(context, AppColors.primary);
    final balanceColor = isSurplus
        ? primaryText
        : (isDeficit
            ? AppColors.textForAccent(context, AppColors.success)
            : AppColors.textPrimary(context));

    return VeCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.auto_graph_rounded, color: AppColors.primary, size: 18),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      l10n.weeklyDigestHeader,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  l10n.daysLoggedWeekly(activeDays.toString()),
                  style: AppTypography.numeric(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: primaryText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: WeeklyDigestMetricTile(
                  title: l10n.dailyAverage,
                  value: '${avgCalories.toInt()} kcal',
                  subtitle: l10n.targetCaloriesCompliance(
                    goals.calories.toInt().toString(),
                    calAdherence.toString(),
                  ),
                  color: AppColors.textForAccent(context, AppColors.calories),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: WeeklyDigestMetricTile(
                  title: l10n.weeklyNetBalance,
                  value: '${cumulativeBalance >= 0 ? '+' : ''}${cumulativeBalance.toInt()} kcal',
                  subtitle: isSurplus
                      ? l10n.caloricSurplus
                      : (isDeficit ? l10n.caloricDeficit : l10n.maintenanceBalance),
                  color: balanceColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            l10n.macroConsistencyLabel,
            style: AppTypography.body(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: WeeklyDigestMacroTile(
                  name: l10n.protein,
                  avg: avgProtein,
                  target: goals.protein,
                  color: AppColors.protein,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: WeeklyDigestMacroTile(
                  name: l10n.carbs,
                  avg: avgCarbs,
                  target: goals.carbs,
                  color: AppColors.carbs,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: WeeklyDigestMacroTile(
                  name: l10n.fat,
                  avg: avgFat,
                  target: goals.fat,
                  color: AppColors.fat,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
