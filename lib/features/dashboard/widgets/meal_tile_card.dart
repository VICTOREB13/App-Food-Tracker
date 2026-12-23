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
    final imagePath = meal.imagePath?.trim() ?? '';
    final hasImagePath = imagePath.isNotEmpty;
    final borderRadius = BorderRadius.circular(12);

    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: borderRadius),
      child: Material(
        color: AppColors.surface(context),
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: borderRadius,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              border: Border.all(color: AppColors.border(context)),
            ),
            child: ClipRRect(
              borderRadius: borderRadius,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 4,
                    child: ColoredBox(color: style.accent),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                    child: Row(
                      children: [
                        if (hasImagePath)
                          ClipRRect(
                            borderRadius: borderRadius,
                            child: Image.file(
                              File(imagePath),
                              width: 52,
                              height: 52,
                              cacheWidth: 156,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  _buildFallbackIcon(style),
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
                ],
              ),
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
