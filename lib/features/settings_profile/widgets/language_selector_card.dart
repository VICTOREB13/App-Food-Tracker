import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';

/// Bento card for dynamic runtime language selection (Español / English).
class LanguageSelectorCard extends StatelessWidget {
  final SettingsProfileController? controller;
  final bool embedded;

  const LanguageSelectorCard({super.key, this.controller, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    final ctrl = controller ??
        resolveService<SettingsProfileController>(() => SettingsProfileController.instance);

    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final currentCode = ctrl.currentLocale?.languageCode ??
            Localizations.localeOf(context).languageCode;
        final isSpanish = currentCode == 'es';

        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
              Row(
                children: [
                  const Icon(Icons.language_rounded, color: AppColors.primary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.languageSelectorTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                l10n.languageSelectorSubtitle,
                style: AppTypography.body(
                  fontSize: 12,
                  color: AppColors.textMuted(context),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _LanguageOptionChip(
                      label: l10n.spanish,
                      sublabel: 'ES',
                      isSelected: isSpanish,
                      onTap: () => ctrl.setLocale(const Locale('es')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _LanguageOptionChip(
                      label: l10n.english,
                      sublabel: 'EN',
                      isSelected: !isSpanish,
                      onTap: () => ctrl.setLocale(const Locale('en')),
                    ),
                  ),
                ],
              ),
            ],
          );
        return embedded ? Padding(padding: const EdgeInsets.all(16), child: content) : VeCard(child: content);
      },
    );
  }
}

class _LanguageOptionChip extends StatelessWidget {
  final String label;
  final String sublabel;
  final bool isSelected;
  final VoidCallback onTap;

  const _LanguageOptionChip({
    required this.label,
    required this.sublabel,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryFill : AppColors.surface(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.primaryFill : AppColors.border(context),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? Colors.white : AppColors.textPrimary(context),
                    ),
                  ),
                ),
                if (isSelected) ...[
                  const SizedBox(width: 4),
                  const Icon(Icons.check_circle_rounded, color: Colors.white, size: 16),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              sublabel,
              style: AppTypography.body(
                fontSize: 11,
                color: isSelected ? Colors.white.withValues(alpha: 0.8) : AppColors.textMuted(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
