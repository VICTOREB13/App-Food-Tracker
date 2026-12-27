import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/features/biometrics_weight/services/metabolic_calculator.dart';
import 'package:food_tracker/features/settings_profile/models/user_profile.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';

/// Fourth step in the onboarding flow: Body Goal & Live Metabolic Summary.
class OnboardingGoalStep extends StatelessWidget {
  final String bodyGoal;
  final ValueChanged<String> onGoalChanged;
  final UserProfile profile;

  const OnboardingGoalStep({super.key, required this.bodyGoal, required this.onGoalChanged, required this.profile});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final primaryText = AppColors.textForAccent(context, AppColors.primary);
    final goalOptions = [
      {'id': 'fat_loss', 'title': l10n.fatLossGoal, 'delta': '-500 kcal', 'desc': l10n.goalFatLossDesc, 'icon': Icons.local_fire_department_rounded, 'color': AppColors.calories},
      {'id': 'maintenance', 'title': l10n.goalMaintenanceTitle, 'delta': l10n.normocaloric, 'desc': l10n.goalMaintenanceDesc, 'icon': Icons.balance_rounded, 'color': AppColors.carbs},
      {'id': 'muscle_gain', 'title': l10n.goalMuscleGainTitle, 'delta': '+300 kcal', 'desc': l10n.goalMuscleGainDesc, 'icon': Icons.fitness_center_rounded, 'color': AppColors.protein},
    ];
    final heightDisplay = (profile.height % 1 == 0) ? profile.height.toInt().toString() : profile.height.toString();
    final weightDisplay = (profile.weight % 1 == 0) ? profile.weight.toInt().toString() : profile.weight.toString();
    final genderStr = MetabolicCalculator.normalizeGender(profile.gender) == 'female'
        ? l10n.genderFemale
        : l10n.genderMale;
    final biometricsPill = l10n.profileBioSummary(profile.age.toString(), heightDisplay, weightDisplay, genderStr);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 10),
          Text(l10n.goalStepTitle, textAlign: TextAlign.center, style: AppTypography.display(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.textPrimary(context), letterSpacing: -0.5)),
          const SizedBox(height: 8),
          Text(l10n.goalStepSubtitle, textAlign: TextAlign.center, style: AppTypography.body(fontSize: 13, color: AppColors.textSecondary(context))),
          const SizedBox(height: 20),
          ...goalOptions.map((opt) {
            final isSelected = bodyGoal == opt['id'];
            final optColor = opt['color'] as Color;
            final optText = AppColors.textForAccent(context, optColor);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: () => onGoalChanged(opt['id'] as String),
                borderRadius: BorderRadius.circular(10),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isSelected ? optColor.withValues(alpha: 0.12) : AppColors.surfaceSubtle(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: isSelected ? optColor : AppColors.border(context), width: isSelected ? 1.5 : 1.0),
                  ),
                  child: Row(
                    children: [
                      Container(width: 36, height: 36, decoration: BoxDecoration(color: optColor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)), child: Icon(opt['icon'] as IconData, size: 20, color: optText)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(opt['title'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.display(fontSize: 14, fontWeight: FontWeight.w700, color: isSelected ? optText : AppColors.textPrimary(context))),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(color: optColor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
                                  child: Text(opt['delta'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.numeric(fontSize: 11, fontWeight: FontWeight.w700, color: optText)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(opt['desc'] as String, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context))),
                          ],
                        ),
                      ),
                      if (isSelected) ...[const SizedBox(width: 6), Icon(Icons.check_circle_rounded, size: 20, color: optText)],
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 14),
          VeCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.bolt_rounded, size: 18, color: primaryText),
                    const SizedBox(width: 6),
                    Expanded(child: Text(l10n.liveMetabolicSummary, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: AppColors.textSecondary(context)))),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: AppColors.surfaceSubtle(context), borderRadius: BorderRadius.circular(6), border: Border.all(color: AppColors.border(context))),
                  child: Text(biometricsPill, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.numeric(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.textSecondary(context))),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                  decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.primary.withValues(alpha: 0.3))),
                  child: Column(
                    children: [
                      Text(l10n.dailyCalorieGoalHeader, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: primaryText)),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(profile.targetCalories.toStringAsFixed(0), style: AppTypography.numeric(fontSize: 32, fontWeight: FontWeight.w900, color: AppColors.textPrimary(context), letterSpacing: -1.0)),
                            const SizedBox(width: 4),
                            Text(l10n.kcalPerDaySpacing, style: AppTypography.body(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary(context))),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('BMR: ${profile.bmr.toStringAsFixed(0)} kcal • TDEE: ${profile.tdee.toStringAsFixed(0)} kcal', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.numeric(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.textMuted(context))),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: _buildMacroItem(context, label: l10n.protein, grams: profile.targetProtein, color: AppColors.protein)),
                    Container(width: 1, height: 44, color: AppColors.border(context)),
                    Expanded(child: _buildMacroItem(context, label: l10n.carbs, grams: profile.targetCarbs, color: AppColors.carbs)),
                    Container(width: 1, height: 44, color: AppColors.border(context)),
                    Expanded(child: _buildMacroItem(context, label: l10n.fat, grams: profile.targetFat, color: AppColors.fat)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMacroItem(BuildContext context, {required String label, required double grams, required Color color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 4),
              Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary(context)))),
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(grams.toStringAsFixed(0), style: AppTypography.numeric(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary(context))),
                const SizedBox(width: 2),
                Text('g', style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
