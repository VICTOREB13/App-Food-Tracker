import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_loading_ring.dart';

class MealAiReanalyzeButton extends StatelessWidget {
  final bool isReanalyzing;
  final VoidCallback onPressed;
  final VoidCallback? onHighDetailPressed;

  const MealAiReanalyzeButton({
    super.key,
    required this.isReanalyzing,
    required this.onPressed,
    this.onHighDetailPressed,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasHighDetail = onHighDetailPressed != null;

    final primaryButton = OutlinedButton.icon(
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
        foregroundColor: AppColors.textForAccent(context, AppColors.primary),
        side: const BorderSide(color: AppColors.primary),
        minimumSize: hasHighDetail ? const Size(0, 48) : const Size.fromHeight(44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );

    if (!hasHighDetail) return primaryButton;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        primaryButton,
        OutlinedButton.icon(
          key: const Key('reanalyze_high_detail_button'),
          onPressed: isReanalyzing ? null : onHighDetailPressed,
          icon: const Icon(Icons.hd_outlined, size: 18),
          label: Text(
            l10n.reanalyzeHighDetailAction,
            style: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.textSecondary(context),
            side: BorderSide(color: AppColors.border(context)),
            minimumSize: const Size(0, 48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }
}
