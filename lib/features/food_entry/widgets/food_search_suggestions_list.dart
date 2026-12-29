import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/features/food_entry/models/food_search_suggestion.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

/// Suggestion list popup for food items matched from Local catalog or Online APIs.
class FoodSearchSuggestionsList extends StatelessWidget {
  final List<FoodSearchSuggestion> suggestions;
  final ValueChanged<FoodSearchSuggestion> onSelect;

  const FoodSearchSuggestionsList({
    super.key,
    required this.suggestions,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 6),
      constraints: const BoxConstraints(maxHeight: 125),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: suggestions.length,
        separatorBuilder: (_, __) => Divider(height: 1, color: AppColors.border(context)),
        itemBuilder: (ctx, i) {
          final s = suggestions[i];
          return ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
            title: Text(
              s.brand != null && s.brand!.isNotEmpty ? '${s.name} (${s.brand})' : s.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${s.caloriesPer100g.toInt()} kcal (100g base)',
              style: AppTypography.body(fontSize: 11, color: AppColors.textMuted(context)),
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                s.sourceBadgeLabel,
                style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textForAccent(context, AppColors.primary)),
              ),
            ),
            onTap: () => onSelect(s),
          );
        },
      ),
    );
  }
}
