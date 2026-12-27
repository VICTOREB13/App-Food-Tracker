import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

/// Reusable stat tile for BMR/TDEE and macro badge in metabolic summary cards.
class MetabolicStatTile extends StatelessWidget {
  final String label;
  final String value;

  const MetabolicStatTile({
    super.key,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary(context))),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: AppTypography.display(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary(context)))),
        ],
      ),
    );
  }
}

class MetabolicMacroBadge extends StatelessWidget {
  final String label;
  final double grams;
  final double calories;
  final Color color;

  const MetabolicMacroBadge({
    super.key,
    required this.label,
    required this.grams,
    required this.calories,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final fgColor = AppColors.textForAccent(context, color);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 10, fontWeight: FontWeight.w600, color: fgColor)),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('${grams.toStringAsFixed(0)}g', style: AppTypography.display(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary(context)))),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('${calories.toStringAsFixed(0)} kcal', style: AppTypography.body(fontSize: 9.5, color: AppColors.textMuted(context)))),
        ],
      ),
    );
  }
}
