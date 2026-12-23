import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Segmented Stories-style progress indicator for the onboarding wizard.
class OnboardingStoriesBar extends StatelessWidget {
  final int currentStep;
  final int totalSteps;
  final String? semanticsLabel;
  final double width;
  final double height;
  final double gap;

  const OnboardingStoriesBar({
    super.key,
    required this.currentStep,
    this.totalSteps = 4,
    this.semanticsLabel,
    this.width = 140,
    this.height = 4,
    this.gap = 4,
  });

  @override
  Widget build(BuildContext context) {
    final safeTotal = totalSteps < 1 ? 1 : totalSteps;
    final safeStep = currentStep.clamp(0, safeTotal - 1);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : const Duration(milliseconds: 220);
    final label = semanticsLabel ??
        AppLocalizations.of(context).onboardingStoriesSemantics(
          '${safeStep + 1}',
          '$safeTotal',
        );
    final trackColor = AppColors.border(context);
    final radius = BorderRadius.circular(height);

    return Semantics(
      label: label,
      container: true,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: height,
        child: Row(
          children: [
            for (var index = 0; index < safeTotal; index++) ...[
              Expanded(
                child: ClipRRect(
                  borderRadius: radius,
                  child: ColoredBox(
                    color: trackColor,
                    child: AnimatedFractionallySizedBox(
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.centerLeft,
                      widthFactor: index <= safeStep ? 1.0 : 0.0,
                      child: const SizedBox.expand(
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: AppColors.primary),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (index < safeTotal - 1) SizedBox(width: gap),
            ],
          ],
        ),
      ),
    );
  }
}
