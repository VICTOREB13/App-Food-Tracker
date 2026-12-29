import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_dialog_header.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

void showApiKeyPromptDialog(
  BuildContext context, {
  VoidCallback? onOpenSettings,
}) {
  final l10n = AppLocalizations.of(context);
  showDialog(
    context: context,
    builder: (ctx) => VeDialogSurface(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VeDialogHeader(
              title: l10n.apiKeyPromptDialogTitle,
              icon: Icons.key_outlined,
              iconColor: AppColors.aiAccent,
            ),
            const SizedBox(height: 12),
            Text(
              l10n.apiKeyPromptDialogBody,
              style: AppTypography.body(fontSize: 13, color: AppColors.textSecondary(ctx)),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(l10n.cancel),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    if (onOpenSettings != null) {
                      onOpenSettings();
                    } else {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const SettingsProfileView()),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryFill,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 48),
                  ),
                  child: Text(l10n.goToSettings),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
