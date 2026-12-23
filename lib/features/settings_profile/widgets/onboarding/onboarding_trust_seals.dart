import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Compact wrap row of local-first, BYOK, and privacy trust seals.
class OnboardingTrustSeals extends StatelessWidget {
  const OnboardingTrustSeals({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        _TrustSealChip(
          icon: Icons.offline_bolt_outlined,
          label: l10n.trustSealLocalTitle,
          accent: AppColors.success,
        ),
        _TrustSealChip(
          icon: Icons.key_outlined,
          label: l10n.trustSealByokTitle,
          accent: AppColors.aiAccent,
        ),
        _TrustSealChip(
          icon: Icons.lock_outline,
          label: l10n.trustSealPrivateTitle,
          accent: AppColors.fat,
        ),
      ],
    );
  }
}

class _TrustSealChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accent;

  const _TrustSealChip({
    required this.icon,
    required this.label,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final foreground = AppColors.textForAccent(context, accent);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: foreground),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
