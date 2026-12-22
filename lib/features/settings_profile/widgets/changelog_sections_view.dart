import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/platform/changelog_parser.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Structured renderer for a [ParsedChangelog] with accessible light/dark contrast.
class ChangelogSectionsView extends StatelessWidget {
  final ParsedChangelog parsed;
  final bool compact;

  const ChangelogSectionsView({super.key, required this.parsed, this.compact = false});

  static Color _accent(BuildContext context, ChangelogSectionKind kind) {
    final d = AppColors.isDark(context);
    return switch (kind) {
      ChangelogSectionKind.added => d ? AppColors.success : const Color(0xFF047857),
      ChangelogSectionKind.changed => d ? AppColors.fat : const Color(0xFF0369A1),
      ChangelogSectionKind.fixed => d ? AppColors.carbs : const Color(0xFFB45309),
      ChangelogSectionKind.removed => d ? AppColors.primary : const Color(0xFFB91C1C),
      ChangelogSectionKind.security => d ? AppColors.portion : const Color(0xFF6D28D9),
      ChangelogSectionKind.other => AppColors.textSecondary(context),
    };
  }

  static IconData _icon(ChangelogSectionKind kind) => switch (kind) {
        ChangelogSectionKind.added => Icons.add_circle_outline_rounded,
        ChangelogSectionKind.changed => Icons.tune_rounded,
        ChangelogSectionKind.fixed => Icons.build_circle_outlined,
        ChangelogSectionKind.removed => Icons.remove_circle_outline_rounded,
        ChangelogSectionKind.security => Icons.verified_user_outlined,
        ChangelogSectionKind.other => Icons.notes_rounded,
      };

  static String _label(AppLocalizations l10n, ChangelogSection section) => switch (section.kind) {
        ChangelogSectionKind.added => l10n.changelogSectionAdded,
        ChangelogSectionKind.changed => l10n.changelogSectionChanged,
        ChangelogSectionKind.fixed => l10n.changelogSectionFixed,
        ChangelogSectionKind.removed => l10n.changelogSectionRemoved,
        ChangelogSectionKind.security => l10n.changelogSectionSecurity,
        ChangelogSectionKind.other => section.title.isNotEmpty ? section.title : l10n.changelogSectionOther,
      };

  Widget _buildText(BuildContext context, String text, TextStyle baseStyle) {
    // Preserve plain Text for unformatted bullets so widget text matchers stay exact.
    if (!ChangelogParser.hasInlineMarkup(text)) return Text(text, style: baseStyle);
    final spans = ChangelogParser.parseInlineTokens(text).map((token) {
      if (token.code) {
        return TextSpan(
          text: ' ${token.text} ',
          style: AppTypography.mono(
            fontSize: (baseStyle.fontSize ?? 12) - 0.5,
            fontWeight: token.bold ? FontWeight.w700 : FontWeight.w500,
            color: AppColors.textPrimary(context),
          ).copyWith(backgroundColor: AppColors.surfaceSubtle(context)),
        );
      }
      return TextSpan(text: token.text, style: token.bold ? baseStyle.copyWith(fontWeight: FontWeight.w700) : baseStyle);
    }).toList(growable: false);
    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = AppColors.isDark(context);
    final baseStyle = AppTypography.body(fontSize: compact ? 12 : 13, color: AppColors.textPrimary(context), height: 1.4);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final line in parsed.introLines) ...[
          _buildText(context, line, baseStyle),
          SizedBox(height: compact ? 6 : 8),
        ],
        for (var i = 0; i < parsed.sections.length; i++) ...[
          if (i > 0) SizedBox(height: compact ? 10 : 12),
          _buildSection(context, l10n, isDark, parsed.sections[i], baseStyle),
        ],
        if (parsed.binaryMeta != null && parsed.binaryMeta!.hasAny) ...[
          SizedBox(height: compact ? 10 : 12),
          _TechnicalMetaSection(meta: parsed.binaryMeta!, compact: compact),
        ],
      ],
    );
  }

  Widget _buildSection(BuildContext context, AppLocalizations l10n, bool isDark, ChangelogSection section, TextStyle baseStyle) {
    final accent = _accent(context, section.kind);
    final showHeader = section.kind != ChangelogSectionKind.other || section.title.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showHeader) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: accent.withValues(alpha: isDark ? 0.16 : 0.10), borderRadius: BorderRadius.circular(8), border: Border.all(color: accent.withValues(alpha: isDark ? 0.35 : 0.25))),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_icon(section.kind), size: 13, color: accent),
                const SizedBox(width: 4),
                Flexible(child: Text(_label(l10n, section), style: AppTypography.body(fontSize: compact ? 10.5 : 11, fontWeight: FontWeight.w700, color: accent), overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
          SizedBox(height: compact ? 5 : 6),
        ],
        for (final item in section.items)
          Padding(
            padding: EdgeInsets.only(left: item.indentLevel * 12.0, bottom: compact ? 4 : 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 7, right: 8),
                  child: Container(width: item.indentLevel > 0 ? 4 : 5, height: item.indentLevel > 0 ? 4 : 5, decoration: BoxDecoration(color: accent.withValues(alpha: 0.85), shape: BoxShape.circle)),
                ),
                Expanded(child: _buildText(context, item.text, baseStyle)),
              ],
            ),
          ),
      ],
    );
  }
}

class _TechnicalMetaSection extends StatefulWidget {
  final ReleaseBinaryMeta meta;
  final bool compact;
  const _TechnicalMetaSection({required this.meta, required this.compact});

  @override
  State<_TechnicalMetaSection> createState() => _TechnicalMetaSectionState();
}

class _TechnicalMetaSectionState extends State<_TechnicalMetaSection> {
  bool _expanded = false;

  Future<void> _copyChecksum(BuildContext context, String value) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(l10n.changelogCopiedChecksum), duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final meta = widget.meta;
    final secondary = AppColors.textSecondary(context);

    return Container(
      decoration: BoxDecoration(color: AppColors.surfaceSubtle(context), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.border(context))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: const Key('changelog_technical_details_toggle'),
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    Icon(Icons.shield_outlined, size: 15, color: secondary),
                    const SizedBox(width: 6),
                    Expanded(child: Text(l10n.changelogTechnicalDetails, style: AppTypography.body(fontSize: widget.compact ? 11 : 12, fontWeight: FontWeight.w600, color: secondary))),
                    Icon(_expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 18, color: secondary),
                  ],
                ),
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (meta.fileName != null || meta.apkSizeLabel != null)
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (meta.fileName != null) Text(meta.fileName!, style: AppTypography.mono(fontSize: 10.5, color: AppColors.textPrimary(context))),
                        if (meta.apkSizeLabel != null) Text(meta.apkSizeLabel!, style: AppTypography.numeric(fontSize: 11, fontWeight: FontWeight.w600, color: secondary)),
                      ],
                    ),
                  if (meta.sha256 != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l10n.changelogSha256Label, style: AppTypography.body(fontSize: 10, fontWeight: FontWeight.w700, color: secondary)),
                              const SizedBox(height: 2),
                              Text(meta.sha256!, style: AppTypography.mono(fontSize: 10.5, color: AppColors.textPrimary(context)), maxLines: 3, softWrap: true),
                            ],
                          ),
                        ),
                        IconButton(key: const Key('copy_sha256_button'), tooltip: l10n.changelogCopyChecksumTooltip, iconSize: 16, visualDensity: VisualDensity.compact, onPressed: () => _copyChecksum(context, meta.sha256!), icon: Icon(Icons.copy_rounded, color: secondary)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
