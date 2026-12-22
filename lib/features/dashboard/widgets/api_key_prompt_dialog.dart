import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

void showApiKeyPromptDialog(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surface(context),
      title: Text(l10n.apiKeyPromptDialogTitle, style: AppTypography.display(fontWeight: FontWeight.w700)),
      content: Text(
        l10n.apiKeyPromptDialogBody,
        style: AppTypography.body(fontSize: 13, color: AppColors.textSecondary(context)),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l10n.cancel)),
        ElevatedButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsProfileView()));
          },
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
          child: Text(l10n.goToSettings),
        ),
      ],
    ),
  );
}
