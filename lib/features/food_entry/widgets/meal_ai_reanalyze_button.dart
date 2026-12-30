import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_loading_ring.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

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

    final primaryButton = SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: isReanalyzing ? null : onPressed,
        icon: isReanalyzing
            ? const VeLoadingRing(size: 16, strokeWidth: 2, color: AppColors.primary)
            : const Icon(Icons.auto_awesome, size: 18),
        label: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            isReanalyzing ? l10n.reanalyzingAi : l10n.reanalyzeWithAi,
            maxLines: 1,
            style: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textForAccent(context, AppColors.primary),
          side: const BorderSide(color: AppColors.primary),
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );

    if (!hasHighDetail) return primaryButton;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        primaryButton,
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            key: const Key('reanalyze_high_detail_button'),
            onPressed: isReanalyzing ? null : onHighDetailPressed,
            icon: const Icon(Icons.hd_outlined, size: 18),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                l10n.reanalyzeHighDetailAction,
                maxLines: 1,
                style: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textSecondary(context),
              side: BorderSide(color: AppColors.border(context)),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ],
    );
  }
}
