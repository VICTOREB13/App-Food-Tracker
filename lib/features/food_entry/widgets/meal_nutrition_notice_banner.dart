import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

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

  String _message(bool isEnglish) {
    final highCalories = calories >= 900;
    final highFat = fat >= 45;
    if (highCalories && highFat) {
      return isEnglish
          ? 'High caloric density and fat content in this meal.'
          : 'Alta densidad calórica y contenido graso en esta comida.';
    }
    if (highCalories) {
      return isEnglish
          ? 'High caloric density in this meal (${calories.toStringAsFixed(0)} kcal).'
          : 'Alta densidad calórica en esta comida (${calories.toStringAsFixed(0)} kcal).';
    }
    return isEnglish
        ? 'High fat content in this meal (${fat.toStringAsFixed(0)} g).'
        : 'Alto contenido graso en esta comida (${fat.toStringAsFixed(0)} g).';
  }

  @override
  Widget build(BuildContext context) {
    if (calories < 900 && fat < 45) {
      return const SizedBox.shrink();
    }

    final isEnglish = Localizations.localeOf(context).languageCode.startsWith('en');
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
              _message(isEnglish),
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
