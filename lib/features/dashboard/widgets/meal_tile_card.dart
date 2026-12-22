import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/meal_accent_palette.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';

/// Compact meal list tile with a 4dp meal-type accent stripe and unified macros.
class MealTileCard extends StatelessWidget {
  final Meal meal;
  final VoidCallback onTap;

  const MealTileCard({
    super.key,
    required this.meal,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final style = MealAccentPalette.forMealType(meal.mealType);
    final isEnglish = Localizations.localeOf(context).languageCode.startsWith('en');
    final fatUnit = isEnglish ? 'F' : 'G';
    final macroSummary =
        '${meal.calories.toStringAsFixed(0)} kcal · '
        '${meal.protein.toStringAsFixed(0)}g P · '
        '${meal.carbs.toStringAsFixed(0)}g C · '
        '${meal.fat.toStringAsFixed(0)}g $fatUnit';
    final notes = meal.notes?.trim() ?? '';
    final hasImage = meal.imagePath != null &&
        meal.imagePath!.isNotEmpty &&
        File(meal.imagePath!).existsSync();

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border(context)),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: style.accent),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Row(
                      children: [
                        if (hasImage)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(
                              File(meal.imagePath!),
                              width: 52,
                              height: 52,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => _buildFallbackIcon(style),
                            ),
                          )
                        else
                          _buildFallbackIcon(style),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                meal.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.display(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary(context),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                macroSummary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.numeric(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary(context),
                                ),
                              ),
                              if (notes.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.notes_rounded,
                                      size: 12,
                                      color: AppColors.textMuted(context),
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        notes,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.body(
                                          fontSize: 11,
                                          fontStyle: FontStyle.italic,
                                          color: AppColors.textSecondary(context),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: AppColors.textMuted(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackIcon(MealAccentStyle style) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: style.tint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        style.icon,
        color: style.accent,
        size: 24,
      ),
    );
  }
}
