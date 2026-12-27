import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/models/macro_distribution.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'calories_hero_ring.dart';
import 'macro_bento_card.dart';
import 'stacked_macro_bar.dart';

class DailyCalorieSummaryCard extends StatelessWidget {
  final double currentCalories;
  final double currentProtein;
  final double currentCarbs;
  final double currentFat;
  final DailyGoals goals;

  const DailyCalorieSummaryCard({
    super.key,
    required this.currentCalories,
    required this.currentProtein,
    required this.currentCarbs,
    required this.currentFat,
    required this.goals,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final calorieProgress = goals.calories > 0
        ? (currentCalories / goals.calories).clamp(0.0, 1.0)
        : 0.0;
    final remaining = goals.calories - currentCalories;

    return VeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  l10n.dailySummary.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    color: AppColors.textSecondary(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${(calorieProgress * 100).toInt()}%',
                  style: AppTypography.numeric(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textForAccent(context, AppColors.primary),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              CaloriesHeroRing(
                current: currentCalories,
                goal: goals.calories,
                size: 88,
                strokeWidth: 8,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              currentCalories.toStringAsFixed(0),
                              style: AppTypography.numeric(
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary(context),
                                letterSpacing: -0.5,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '/ ${goals.calories.toStringAsFixed(0)} kcal',
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.numeric(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textSecondary(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      remaining >= 0
                          ? l10n.remainingCalories(remaining.toStringAsFixed(0))
                          : l10n.overCalories((-remaining).toStringAsFixed(0)),
                      style: AppTypography.body(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textForAccent(
                          context,
                          remaining >= 0 ? AppColors.protein : AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: calorieProgress,
                        minHeight: 6,
                        backgroundColor: AppColors.border(context),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          remaining >= 0 ? AppColors.primary : AppColors.primaryLight,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          StackedMacroBar(
            distribution: MacroDistribution(
              protein: currentProtein,
              carbs: currentCarbs,
              fat: currentFat,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: MacroBentoCard(
                  label: l10n.protein,
                  iconEmoji: '🍗',
                  current: currentProtein,
                  goal: goals.protein,
                  color: AppColors.protein,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MacroBentoCard(
                  label: l10n.carbs,
                  iconEmoji: '🌾',
                  current: currentCarbs,
                  goal: goals.carbs,
                  color: AppColors.carbs,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MacroBentoCard(
                  label: l10n.fat,
                  iconEmoji: '🥑',
                  current: currentFat,
                  goal: goals.fat,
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
