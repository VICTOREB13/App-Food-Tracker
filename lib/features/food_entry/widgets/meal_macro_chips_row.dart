import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

class MealMacroChipsRow extends StatelessWidget {
  final double calories;
  final double protein;
  final double carbs;
  final double fat;

  const MealMacroChipsRow({
    super.key,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: _buildTile(
            context,
            label: l10n.calories,
            value: calories.toStringAsFixed(0),
            unit: 'kcal',
            color: AppColors.calories,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildTile(
            context,
            label: l10n.protein,
            value: protein.toStringAsFixed(0),
            unit: 'g',
            color: AppColors.protein,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildTile(
            context,
            label: l10n.carbs,
            value: carbs.toStringAsFixed(0),
            unit: 'g',
            color: AppColors.carbs,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildTile(
            context,
            label: l10n.fat,
            value: fat.toStringAsFixed(0),
            unit: 'g',
            color: AppColors.fat,
          ),
        ),
      ],
    );
  }

  Widget _buildTile(
    BuildContext context, {
    required String label,
    required String value,
    required String unit,
    required Color color,
  }) {
    final isDark = AppColors.isDark(context);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.35 : 0.25),
        ),
      ),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: AppTypography.body(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTypography.display(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary(context),
            ),
          ),
          Text(
            unit,
            style: AppTypography.body(
              fontSize: 10,
              color: AppColors.textMuted(context),
            ),
          ),
        ],
      ),
    );
  }
}
