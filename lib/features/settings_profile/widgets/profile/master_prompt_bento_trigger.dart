import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

/// Interactive, responsive trigger banner for viewing, configuring, and copying the Multimodal Master Prompt.
class MasterPromptBentoTrigger extends StatelessWidget {
  final VoidCallback onTap;
  final VoidCallback onCopy;

  const MasterPromptBentoTrigger({
    super.key,
    required this.onTap,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final accentFg = AppColors.textForAccent(context, AppColors.primary);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('master_prompt_bento_trigger'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.primaryLight.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.25)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isCompact = constraints.maxWidth < 340;

              final iconCircle = Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.psychology_rounded, size: 18, color: accentFg),
              );

              final textColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      l10n.multimodalMasterPrompt,
                      maxLines: 1,
                      style: AppTypography.body(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accentFg,
                      ),
                    ),
                  ),
                  Text(
                    l10n.viewEditPromptSubtitle,
                    style: AppTypography.body(
                      fontSize: 11,
                      color: AppColors.textSecondary(context),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              );

              final copyButton = IconButton(
                key: const Key('master_prompt_quick_copy_button'),
                icon: Icon(Icons.copy_rounded, size: 18, color: accentFg),
                tooltip: l10n.copyPromptAction,
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(),
                onPressed: onCopy,
              );

              final openButton = FilledButton.tonalIcon(
                key: const Key('master_prompt_open_sheet_button'),
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryLight.withValues(alpha: 0.20),
                  foregroundColor: accentFg,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.edit_note_rounded, size: 16),
                label: Text(
                  l10n.viewEditPromptAction,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              );

              if (isCompact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        iconCircle,
                        const SizedBox(width: 8),
                        Expanded(child: textColumn),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        copyButton,
                        const SizedBox(width: 6),
                        Flexible(child: openButton),
                      ],
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  iconCircle,
                  const SizedBox(width: 8),
                  Expanded(child: textColumn),
                  copyButton,
                  const SizedBox(width: 4),
                  openButton,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
