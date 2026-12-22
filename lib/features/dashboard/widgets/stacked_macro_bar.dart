import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/models/macro_distribution.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

/// Proportional multi-segment horizontal bar showing caloric macro split.
class StackedMacroBar extends StatelessWidget {
  final MacroDistribution distribution;

  const StackedMacroBar({
    super.key,
    required this.distribution,
  });

  @override
  Widget build(BuildContext context) {
    final totalCal = distribution.totalCalories;
    final pCal = distribution.proteinCalories;
    final cCal = distribution.carbsCalories;
    final fCal = distribution.fatCalories;

    final pctP = totalCal > 0 ? (pCal / totalCal) * 100.0 : 0.0;
    final pctC = totalCal > 0 ? (cCal / totalCal) * 100.0 : 0.0;
    final pctF = totalCal > 0 ? (fCal / totalCal) * 100.0 : 0.0;

    final isEn = Localizations.localeOf(context).languageCode.startsWith('en');
    final fatLetter = isEn ? 'F' : 'G';

    final segments = _buildSegments(
      pCal: pCal,
      cCal: cCal,
      fCal: fCal,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 8,
            child: segments.isEmpty
                ? Container(color: AppColors.border(context))
                : Row(children: segments),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            _MacroPctPill(letter: 'P', pct: pctP, color: AppColors.protein),
            _MacroPctPill(letter: 'C', pct: pctC, color: AppColors.carbs),
            _MacroPctPill(letter: fatLetter, pct: pctF, color: AppColors.fat),
          ],
        ),
      ],
    );
  }

  List<Widget> _buildSegments({
    required double pCal,
    required double cCal,
    required double fCal,
  }) {
    final entries = <(double, Color)>[
      (pCal, AppColors.protein),
      (cCal, AppColors.carbs),
      (fCal, AppColors.fat),
    ];

    final widgets = <Widget>[];
    for (final (cal, color) in entries) {
      final flex = (cal * 100).round().clamp(0, 100000);
      if (flex == 0) continue;
      if (widgets.isNotEmpty) {
        widgets.add(const SizedBox(width: 2));
      }
      widgets.add(
        Expanded(
          flex: flex,
          child: Container(color: color),
        ),
      );
    }
    return widgets;
  }
}

class _MacroPctPill extends StatelessWidget {
  final String letter;
  final double pct;
  final Color color;

  const _MacroPctPill({
    required this.letter,
    required this.pct,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          '$letter ${pct.round()}%',
          style: AppTypography.numeric(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary(context),
          ),
        ),
      ],
    );
  }
}
