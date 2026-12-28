import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/food_entry/models/meal_template.dart';
import 'package:food_tracker/features/food_entry/services/quick_log_suggestions_service.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Compact horizontal chip strip displaying saved meal templates and frequent meals.
class QuickLogChipsStrip extends StatelessWidget {
  final QuickLogSuggestions suggestions;
  final ValueChanged<MealTemplate> onSelectTemplate;
  final ValueChanged<FrequentMealSummary> onSelectFrequent;

  const QuickLogChipsStrip({
    super.key,
    required this.suggestions,
    required this.onSelectTemplate,
    required this.onSelectFrequent,
  });

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (suggestions.templates.isNotEmpty) ...[
          Text(
            l10n.quickLogTemplatesLabel,
            style: AppTypography.body(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: suggestions.templates.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (ctx, i) {
                final t = suggestions.templates[i];
                return ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.bookmark_rounded, size: 14, color: AppColors.primary),
                  label: Text(
                    '${t.name} · ${t.calories.toInt()}',
                    style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                  onPressed: () => onSelectTemplate(t),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (suggestions.frequentMeals.isNotEmpty) ...[
          Text(
            l10n.quickLogFrequentLabel,
            style: AppTypography.body(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: suggestions.frequentMeals.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (ctx, i) {
                final f = suggestions.frequentMeals[i];
                return ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.history_rounded, size: 14, color: AppColors.carbsAmber),
                  label: Text(
                    '${f.name} · ${f.calories.toInt()}',
                    style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                  onPressed: () => onSelectFrequent(f),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
