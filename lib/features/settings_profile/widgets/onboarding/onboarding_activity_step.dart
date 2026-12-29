import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';

/// Third step in the onboarding flow: Activity Level & Estimated Daily Steps.
class OnboardingActivityStep extends StatelessWidget {
  final String activityLevel;
  final int estimatedSteps;
  final void Function({String? activityLevel, int? estimatedSteps}) onChanged;

  const OnboardingActivityStep({
    super.key,
    required this.activityLevel,
    required this.estimatedSteps,
    required this.onChanged,
  });

  static const List<int> _stepOptions = [6000, 8000, 10000, 12000, 15000];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final numberFormat = NumberFormat.decimalPattern(l10n.localeName);
    final primaryText = AppColors.textForAccent(context, AppColors.primary);

    final activityOptions = [
      {
        'id': 'sedentary',
        'title': l10n.activitySedentary,
        'subtitle': l10n.activitySedentaryDesc,
        'factor': '1.20x',
        'icon': Icons.weekend_outlined,
      },
      {
        'id': 'light',
        'title': l10n.activityLight,
        'subtitle': l10n.activityLightDesc,
        'factor': '1.375x',
        'icon': Icons.directions_walk_rounded,
      },
      {
        'id': 'moderate',
        'title': l10n.activityModerate,
        'subtitle': l10n.activityModerateDesc,
        'factor': '1.55x',
        'icon': Icons.fitness_center_rounded,
      },
      {
        'id': 'very_active',
        'title': l10n.activityVeryActive,
        'subtitle': l10n.activityVeryActiveDesc,
        'factor': '1.725x',
        'icon': Icons.sports_gymnastics_rounded,
      },
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 10),
          Text(
            l10n.activityStepTitle,
            textAlign: TextAlign.center,
            style: AppTypography.display(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary(context),
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.activityStepSubtitle,
            textAlign: TextAlign.center,
            style: AppTypography.body(fontSize: 13, color: AppColors.textSecondary(context)),
          ),
          const SizedBox(height: 24),
          VeCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.activityLevelHeader,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    color: AppColors.textSecondary(context),
                  ),
                ),
                const SizedBox(height: 12),
                ...activityOptions.map((opt) {
                  final isSelected = activityLevel == opt['id'];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      onTap: () => onChanged(activityLevel: opt['id'] as String),
                      borderRadius: BorderRadius.circular(10),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.primary.withValues(alpha: 0.12)
                              : AppColors.surfaceSubtle(context),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isSelected ? AppColors.primary : AppColors.border(context),
                            width: isSelected ? 1.5 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppColors.primary.withValues(alpha: 0.2)
                                    : AppColors.surface(context),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                opt['icon'] as IconData,
                                size: 20,
                                color: isSelected ? primaryText : AppColors.textSecondary(context),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        opt['title'] as String,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.display(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: isSelected ? primaryText : AppColors.textPrimary(context),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppColors.surface(context),
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: AppColors.border(context)),
                                        ),
                                        child: Text(
                                          opt['factor'] as String,
                                          style: AppTypography.numeric(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textSecondary(context),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    opt['subtitle'] as String,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context)),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected) ...[
                              const SizedBox(width: 6),
                              Icon(Icons.check_circle_rounded, size: 20, color: primaryText),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 16),
          VeCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.estimatedDailySteps,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: AppColors.textSecondary(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        l10n.formattedSteps(numberFormat.format(estimatedSteps)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.numeric(fontSize: 13, fontWeight: FontWeight.w700, color: primaryText),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _stepOptions.map((steps) {
                    final isSelected = estimatedSteps == steps;
                    return ChoiceChip(
                      label: Text(
                        l10n.formattedSteps(numberFormat.format(steps)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      selected: isSelected,
                      onSelected: (_) => onChanged(estimatedSteps: steps),
                      selectedColor: AppColors.primaryFill,
                      backgroundColor: AppColors.surfaceSubtle(context),
                      side: BorderSide(color: isSelected ? AppColors.primaryFill : AppColors.border(context)),
                      labelStyle: AppTypography.numeric(
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? Colors.white : AppColors.textSecondary(context),
                      ),
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      showCheckmark: false,
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
