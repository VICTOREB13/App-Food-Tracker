import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_loading_ring.dart';

class MealAiReanalyzeButton extends StatelessWidget {
  final bool isReanalyzing;
  final VoidCallback onPressed;

  const MealAiReanalyzeButton({
    super.key,
    required this.isReanalyzing,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return OutlinedButton.icon(
      onPressed: isReanalyzing ? null : onPressed,
      icon: isReanalyzing
          ? const VeLoadingRing(
              size: 16,
              strokeWidth: 2,
              color: AppColors.primary,
            )
          : const Icon(Icons.auto_awesome, size: 18),
      label: Text(
        isReanalyzing ? l10n.reanalyzingAi : l10n.reanalyzeWithAi,
        style: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        side: const BorderSide(color: AppColors.primary),
        minimumSize: const Size.fromHeight(44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}
