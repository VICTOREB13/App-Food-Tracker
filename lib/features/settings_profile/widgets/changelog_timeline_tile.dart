import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/models/github_release_model.dart';
import 'package:food_tracker/core/services/platform/changelog_parser.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'changelog_sections_view.dart';

/// Timeline row presenting a single GitHub Release with collapsible structured notes.
class ChangelogTimelineTile extends StatelessWidget {
  final GitHubReleaseModel release;
  final ParsedChangelog parsed;
  final bool isCurrentVersion;
  final bool isNewer;
  final bool isExpanded;
  final bool isFirst;
  final bool isLast;
  final VoidCallback onToggle;
  final VoidCallback? onInstall;
  final VoidCallback? onOpenGitHub;

  const ChangelogTimelineTile({
    super.key,
    required this.release,
    required this.parsed,
    required this.isCurrentVersion,
    required this.isNewer,
    required this.isExpanded,
    required this.isFirst,
    required this.isLast,
    required this.onToggle,
    this.onInstall,
    this.onOpenGitHub,
  });

  static String _formatDate(DateTime date, String localeName) {
    if (date.millisecondsSinceEpoch == 0) return '';
    try {
      return DateFormat.yMMMd(localeName).format(date);
    } catch (_) {
      return DateFormat('yyyy-MM-dd').format(date);
    }
  }

  static String _formatApkSize(int? bytes) =>
      (bytes == null || bytes <= 0) ? '' : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  Widget _badge(BuildContext context, String label, Color darkColor, Color lightColor) {
    final isDark = AppColors.isDark(context);
    final fg = isDark ? darkColor : lightColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha: isDark ? 0.38 : 0.28)),
      ),
      child: Text(label, style: AppTypography.body(fontSize: 10, fontWeight: FontWeight.w700, color: fg)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = AppColors.isDark(context);
    final dotColor = isCurrentVersion ? AppColors.success : (isNewer ? AppColors.primary : AppColors.border(context));
    final dateLabel = _formatDate(release.publishedAt, l10n.localeName);
    final sizeLabel = _formatApkSize(release.apkSizeBytes);
    final showTitle = release.title.trim().isNotEmpty && release.title.trim() != release.tagName.trim();
    final canInstall = isNewer && release.hasApk && onInstall != null;
    final canOpen = release.htmlUrl.isNotEmpty && onOpenGitHub != null;

    return Stack(
      children: [
        if (!(isFirst && isLast))
          Positioned(
            left: 11,
            top: isFirst ? 22 : 0,
            bottom: isLast ? null : 0,
            height: isLast ? 22 : null,
            child: Container(width: 2, color: AppColors.border(context)),
          ),
        Positioned(
          left: 4,
          top: 15,
          child: Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.background(context), width: 3),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 30, bottom: 14),
          child: VeCard(
            padding: const EdgeInsets.all(14),
            borderColor: isCurrentVersion
                ? AppColors.success.withValues(alpha: isDark ? 0.45 : 0.35)
                : (isNewer ? AppColors.primary.withValues(alpha: isDark ? 0.45 : 0.35) : null),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: Key('release_tile_toggle_${release.tagName}'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: onToggle,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppColors.surfaceSubtle(context),
                                        borderRadius: BorderRadius.circular(7),
                                        border: Border.all(color: AppColors.border(context)),
                                      ),
                                      child: Text(
                                        release.tagName,
                                        style: AppTypography.numeric(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary(context)),
                                      ),
                                    ),
                                    if (isCurrentVersion) _badge(context, l10n.changelogCurrentBadge, AppColors.success, const Color(0xFF047857)),
                                    if (isNewer) _badge(context, l10n.changelogNewBadge, AppColors.primary, const Color(0xFFB91C1C)),
                                    if (release.isPrerelease) _badge(context, l10n.changelogPrereleaseBadge, AppColors.carbs, const Color(0xFFB45309)),
                                    if (dateLabel.isNotEmpty) Text(dateLabel, style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context))),
                                    if (sizeLabel.isNotEmpty) Text(sizeLabel, style: AppTypography.numeric(fontSize: 11, color: AppColors.textMuted(context))),
                                  ],
                                ),
                                if (showTitle) ...[
                                  const SizedBox(height: 6),
                                  Text(release.title, style: AppTypography.display(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary(context))),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(isExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: AppColors.textSecondary(context), size: 20),
                        ],
                      ),
                    ),
                  ),
                ),
                if (isExpanded) ...[
                  Divider(height: 20, color: AppColors.border(context)),
                  if (parsed.hasContent || (parsed.binaryMeta?.hasAny ?? false))
                    ChangelogSectionsView(parsed: parsed)
                  else
                    Text(l10n.changelogNoNotes, style: AppTypography.body(fontSize: 12, color: AppColors.textSecondary(context))),
                  if (canInstall || canOpen) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (canInstall)
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            onPressed: onInstall,
                            icon: const Icon(Icons.download_rounded, size: 16),
                            label: Text(l10n.changelogInstallAction, style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                        if (canOpen)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textSecondary(context),
                              side: BorderSide(color: AppColors.border(context)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            onPressed: onOpenGitHub,
                            icon: const Icon(Icons.open_in_new_rounded, size: 15),
                            label: Text(l10n.changelogOpenGitHubAction, style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600)),
                          ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
