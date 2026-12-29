import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Action buttons rendered when a background meal analysis task fails.
class AnalysisBannerActions extends StatelessWidget {
  final VoidCallback onManualEdit;
  final VoidCallback onRetry;

  const AnalysisBannerActions({
    super.key,
    required this.onManualEdit,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 6,
          children: [
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textPrimary(context),
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              icon: const Icon(Icons.edit_note_rounded, size: 16),
              label: Text(
                l10n.editManually,
                style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              onPressed: onManualEdit,
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryFill,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                tapTargetSize: MaterialTapTargetSize.padded,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(
                l10n.retryAction,
                style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

/// Trailing open or dismiss button for a Dynamic Island analysis banner.
class AnalysisBannerRightAction extends StatelessWidget {
  final bool canOpenMeal;
  final VoidCallback onOpenMeal;
  final VoidCallback onDismiss;

  const AnalysisBannerRightAction({
    super.key,
    required this.canOpenMeal,
    required this.onOpenMeal,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (canOpenMeal) {
      return IconButton(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        tooltip: l10n.openDish,
        icon: Icon(Icons.arrow_forward_ios_rounded, size: 16, color: AppColors.textForAccent(context, AppColors.success)),
        onPressed: onOpenMeal,
      );
    }
    return IconButton(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      tooltip: l10n.closeAction,
      icon: const Icon(Icons.close_rounded, size: 16),
      onPressed: onDismiss,
    );
  }
}
