import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Sticky bottom action bar for saving, updating, canceling, or deleting a meal.
class MealStickyActionDock extends StatelessWidget {
  final bool isSaving;
  final bool isEditing;
  final VoidCallback onSave;
  final VoidCallback? onDelete;
  final VoidCallback? onCancel;

  const MealStickyActionDock({
    super.key,
    required this.isSaving,
    required this.isEditing,
    required this.onSave,
    this.onDelete,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final showDelete = isEditing && onDelete != null;
    final showSecondary = showDelete || onCancel != null;
    final primaryLabel = isSaving ? l10n.saving : (isEditing ? l10n.updateMeal : l10n.registerMeal);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        border: Border(top: BorderSide(color: AppColors.border(context))),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              if (showSecondary) ...[
                _buildSecondaryButton(context, l10n, showDelete: showDelete),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: isSaving ? null : onSave,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryFill,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: AppColors.primaryFill.withValues(alpha: 0.55),
                    disabledForegroundColor: Colors.white.withValues(alpha: 0.9),
                    minimumSize: const Size.fromHeight(48),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppColors.pillRadius)),
                  ),
                  icon: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined, size: 18),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      primaryLabel,
                      maxLines: 1,
                      style: AppTypography.display(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSecondaryButton(BuildContext context, AppLocalizations l10n, {required bool showDelete}) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppColors.pillRadius));
    final labelStyle = AppTypography.display(fontWeight: FontWeight.w600, fontSize: 14);
    const minSize = Size(0, 48);
    const padding = EdgeInsets.symmetric(horizontal: 14);

    if (showDelete) {
      final destructiveColor = AppColors.textForAccent(context, AppColors.primary);
      return OutlinedButton.icon(
        onPressed: isSaving ? null : onDelete,
        style: OutlinedButton.styleFrom(
          foregroundColor: destructiveColor,
          side: BorderSide(color: destructiveColor.withValues(alpha: 0.45)),
          minimumSize: minSize,
          padding: padding,
          shape: shape,
        ),
        icon: const Icon(Icons.delete_outline, size: 18),
        label: Text(l10n.delete, maxLines: 1, overflow: TextOverflow.ellipsis, style: labelStyle),
      );
    }

    return OutlinedButton(
      onPressed: isSaving ? null : onCancel,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.textSecondary(context),
        side: BorderSide(color: AppColors.border(context)),
        minimumSize: minSize,
        padding: padding,
        shape: shape,
      ),
      child: Text(l10n.cancel, maxLines: 1, overflow: TextOverflow.ellipsis, style: labelStyle),
    );
  }
}
