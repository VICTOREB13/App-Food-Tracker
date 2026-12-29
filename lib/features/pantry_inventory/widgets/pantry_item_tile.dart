import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import '../pantry_inventory.model.dart';

/// Displays a single pantry item with wrapping status/brand badges, accessible
/// macro details, and meal-log/delete action buttons.
class PantryItemTile extends StatelessWidget {
  final PantryItem item;
  final VoidCallback onTap;
  final VoidCallback onConsume;
  final VoidCallback onDelete;

  const PantryItemTile({
    super.key,
    required this.item,
    required this.onTap,
    required this.onConsume,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final macroSummary = l10n.pantryMacroSummary(
      item.calories.toInt().toString(),
      item.protein.toStringAsFixed(1),
      item.carbs.toStringAsFixed(1),
      item.fat.toStringAsFixed(1),
    );
    final portionSummary =
        '${l10n.servingPortion(item.servingSize.toInt().toString())}'
        '${item.packageWeight != null ? ' • ${l10n.packageWeightPortion(item.packageWeight!.toInt().toString())}' : ''}';
    final hasBadges = item.isExpired ||
        item.isExpiringSoon ||
        item.hasLowStock ||
        (item.brand != null && item.brand!.isNotEmpty);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: VeCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.display(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary(context),
                    ),
                  ),
                  if (hasBadges) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (item.isExpired)
                          _buildBadge(context, l10n.pantryExpired, AppColors.primary)
                        else if (item.isExpiringSoon)
                          _buildBadge(
                            context,
                            l10n.pantryExpiringSoon,
                            AppColors.caloriesFlame,
                          ),
                        if (item.hasLowStock)
                          _buildBadge(context, l10n.pantryLowStock, AppColors.carbs),
                        if (item.brand != null && item.brand!.isNotEmpty)
                          _buildBadge(context, item.brand!, AppColors.primary),
                      ],
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    macroSummary,
                    style: AppTypography.numeric(
                      fontSize: 11,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    portionSummary,
                    style: AppTypography.body(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textForAccent(context, AppColors.primary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: Key('consume_pantry_${item.id}'),
                  icon: Icon(
                    Icons.restaurant_outlined,
                    size: 20,
                    color: AppColors.textForAccent(context, AppColors.protein),
                  ),
                  tooltip: l10n.logToMealTooltip,
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: onConsume,
                ),
                IconButton(
                  key: Key('delete_pantry_${item.id}'),
                  icon: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: AppColors.textSecondary(context),
                  ),
                  tooltip: l10n.delete,
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(BuildContext context, String text, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.body(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.textForAccent(context, accent),
        ),
      ),
    );
  }
}
