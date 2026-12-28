import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// 1-tap chip suggesting the user's habitual portion weight without overwriting input.
class UsualPortionChip extends StatelessWidget {
  final double habitualGrams;
  final VoidCallback onApply;

  const UsualPortionChip({
    super.key,
    required this.habitualGrams,
    required this.onApply,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labelGrams = habitualGrams.round().toString();
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: ActionChip(
          key: const Key('usual_portion_chip'),
          visualDensity: VisualDensity.compact,
          avatar: const Icon(Icons.history_rounded, size: 14, color: AppColors.primary),
          label: Text(
            l10n.useUsualPortionChip(labelGrams),
            style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.primary),
          ),
          onPressed: onApply,
        ),
      ),
    );
  }
}
