import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/meal_accent_palette.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/features/dashboard/widgets/meal_tile_card.dart';
import 'package:food_tracker/core/domain/meal.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

class MealSectionCard extends StatelessWidget {
  final String mealType;
  final List<Meal> meals;
  final ValueChanged<Meal> onMealTap;
  final VoidCallback onAddMeal;

  const MealSectionCard({
    super.key,
    required this.mealType,
    required this.meals,
    required this.onMealTap,
    required this.onAddMeal,
  });

  double get _totalCalories => meals.fold(0.0, (acc, m) => acc + m.calories);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final localizedMealType = mealType.toLocalizedMealType(context);
    final style = MealAccentPalette.forMealType(mealType);

    return VeCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(style.icon, size: 18, color: style.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  localizedMealType,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.display(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary(context),
                  ),
                ),
              ),
              if (meals.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  '${_totalCalories.toStringAsFixed(0)} kcal',
                  style: AppTypography.numeric(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary(context),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.add_circle_outline, size: 22),
                color: AppColors.textForAccent(context, AppColors.primary),
                onPressed: onAddMeal,
                tooltip: l10n.addToMealSection(localizedMealType),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              ),
            ],
          ),
          if (meals.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                l10n.noMealsForSection,
                style: AppTypography.body(
                  fontSize: 12,
                  color: AppColors.textMuted(context),
                ),
              ),
            )
          else ...[
            const SizedBox(height: 8),
            Column(
              children: [
                for (var i = 0; i < meals.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  MealTileCard(
                    meal: meals[i],
                    onTap: () => onMealTap(meals[i]),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
