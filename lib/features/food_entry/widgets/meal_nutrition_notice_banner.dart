import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Soft amber notice shown when a meal has high caloric density or fat content.
class MealNutritionNoticeBanner extends StatelessWidget {
  final double calories;
  final double fat;

  static const Color _accent = Color(0xFFD97706);
  static const Color _tint = Color(0x1AD97706);
  static const Color _border = Color(0x40D97706);

  const MealNutritionNoticeBanner({
    super.key,
    required this.calories,
    required this.fat,
  });

  String _message(AppLocalizations l10n) {
    final highCalories = calories >= 900;
    final highFat = fat >= 45;
    if (highCalories && highFat) {
      return l10n.mealNoticeHighCaloriesAndFat;
    }
    if (highCalories) {
      return l10n.mealNoticeHighCalories(calories.toStringAsFixed(0));
    }
    return l10n.mealNoticeHighFat(fat.toStringAsFixed(0));
  }

  @override
  Widget build(BuildContext context) {
    if (calories < 900 && fat < 45) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context);
    final textColor = AppColors.isDark(context)
        ? const Color(0xFFFCD34D)
        : const Color(0xFF92400E);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _tint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: _accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _message(l10n),
              style: AppTypography.body(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: textColor,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
