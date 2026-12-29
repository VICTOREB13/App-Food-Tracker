import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

Future<bool?> showVeConfirmationDialog(
  BuildContext context, {
  required String title,
  required String message,
  String? confirmLabel,
  String? cancelLabel,
  bool isDestructive = false,
}) {
  final l10n = AppLocalizations.of(context);
  final effectiveConfirmLabel = confirmLabel ?? l10n.confirm;
  final effectiveCancelLabel = cancelLabel ?? l10n.cancel;

  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.surface(context),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        side: BorderSide(color: AppColors.border(context)),
      ),
      title: Text(
        title,
        style: AppTypography.display(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary(context),
        ),
      ),
      content: Text(
        message,
        style: AppTypography.body(
          fontSize: 14,
          color: AppColors.textSecondary(context),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text(
            effectiveCancelLabel,
            style: AppTypography.body(
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary(context),
            ),
          ),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: ElevatedButton.styleFrom(
            backgroundColor: isDestructive ? AppColors.primaryFill : AppColors.surfaceSubtle(context),
            foregroundColor: isDestructive ? Colors.white : AppColors.textPrimary(context),
            elevation: 0,
            minimumSize: const Size(0, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: isDestructive ? BorderSide.none : BorderSide(color: AppColors.border(context)),
            ),
          ),
          child: Text(
            effectiveConfirmLabel,
            style: AppTypography.body(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}
