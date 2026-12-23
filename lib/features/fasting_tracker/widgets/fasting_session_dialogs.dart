import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import '../fasting_tracker.model.dart';

const List<FastingProtocol> _selectableProtocols = [
  FastingProtocol.circadian,
  FastingProtocol.fourteenTen,
  FastingProtocol.sixteenEight,
  FastingProtocol.eighteenSix,
  FastingProtocol.twentyFour,
];

Future<FastingProtocol?> showStartFastingDialog(
  BuildContext context, {
  required FastingProtocol initialProtocol,
}) {
  final l10n = AppLocalizations.of(context);
  return showDialog<FastingProtocol>(
    context: context,
    builder: (ctx) {
      FastingProtocol protocol = initialProtocol;
      return StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface(context),
          title: Text(
            l10n.startFastingTitle,
            style: AppTypography.display(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.selectFastingProtocol,
                style: AppTypography.body(fontSize: 13, color: AppColors.textSecondary(context)),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _selectableProtocols.map((p) {
                  final isSel = protocol == p;
                  return ChoiceChip(
                    label: Text(p.ratio),
                    selected: isSel,
                    selectedColor: AppColors.primary,
                    backgroundColor: AppColors.surface(context),
                    labelStyle: AppTypography.body(
                      fontSize: 12,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                      color: isSel ? Colors.white : AppColors.textPrimary(context),
                    ),
                    onSelected: (_) => setDialogState(() => protocol = p),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, protocol),
              child: Text(l10n.startAction),
            ),
          ],
        ),
      );
    },
  );
}

Future<bool?> showConfirmStopFastingDialog(
  BuildContext context, {
  required String formattedDuration,
}) {
  final l10n = AppLocalizations.of(context);
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surface(context),
      title: Text(
        l10n.endFastingDialogTitle,
        style: AppTypography.display(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      content: Text(
        l10n.endFastingDialogBody(formattedDuration),
        style: AppTypography.body(fontSize: 13),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(l10n.continueButton),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(l10n.endSessionAction),
        ),
      ],
    ),
  );
}
