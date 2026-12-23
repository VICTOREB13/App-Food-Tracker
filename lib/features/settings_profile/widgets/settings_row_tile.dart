import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

/// Accessible row tile for iOS-style grouped settings containers.
class SettingsRowTile extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final String? trailingValue;
  final Widget? trailingBadge;
  final bool showChevron;
  final VoidCallback? onTap;

  const SettingsRowTile({
    super.key,
    required this.icon,
    this.iconColor,
    required this.title,
    this.subtitle,
    this.trailingValue,
    this.trailingBadge,
    this.showChevron = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = iconColor ?? AppColors.primary;
    final hasSubtitle = subtitle != null && subtitle!.isNotEmpty;
    final hasValue = trailingValue != null && trailingValue!.isNotEmpty;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: AppColors.textForAccent(context, accent), size: 20),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary(context)),
                      ),
                      if (hasSubtitle) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.body(fontSize: 12, color: AppColors.textSecondary(context)),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailingBadge != null) ...[const SizedBox(width: 8), trailingBadge!],
                if (hasValue) ...[
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 110),
                    child: Text(
                      trailingValue!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textSecondary(context)),
                    ),
                  ),
                ],
                if (showChevron) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textMuted(context)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
