import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_dialog_header.dart';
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
        builder: (_, setDialogState) => VeDialogSurface(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                VeDialogHeader(
                  title: l10n.startFastingTitle,
                  icon: Icons.timer_outlined,
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.selectFastingProtocol,
                  style: AppTypography.body(fontSize: 13, color: AppColors.textSecondary(ctx)),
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
                      selectedColor: AppColors.primaryFill,
                      backgroundColor: AppColors.surface(ctx),
                      labelStyle: AppTypography.numeric(
                        fontSize: 12,
                        fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                        color: isSel ? Colors.white : AppColors.textPrimary(ctx),
                      ),
                      onSelected: (_) => setDialogState(() => protocol = p),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(l10n.cancel),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryFill,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: () => Navigator.pop(ctx, protocol),
                      child: Text(l10n.startAction),
                    ),
                  ],
                ),
              ],
            ),
          ),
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
    builder: (ctx) => VeDialogSurface(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VeDialogHeader(
              title: l10n.endFastingDialogTitle,
              icon: Icons.timer_off_outlined,
            ),
            const SizedBox(height: 12),
            Text(
              l10n.endFastingDialogBody(formattedDuration),
              style: AppTypography.body(fontSize: 13),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(l10n.continueButton),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryFill,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(l10n.endSessionAction),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
