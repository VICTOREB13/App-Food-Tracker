import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

/// Reusable lavender-tinted surface card reserved for AI insights and actions.
class VeAiInsightCard extends StatelessWidget {
  final String? title;
  final IconData? leadingIcon;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Widget? child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  const VeAiInsightCard({
    super.key,
    this.title,
    this.leadingIcon,
    this.trailing,
    this.onTap,
    this.child,
    this.padding = const EdgeInsets.all(14),
    this.borderRadius = AppColors.cardRadius,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final surface = AppColors.aiSurface(context);
    final border = Border.all(color: AppColors.aiBorder(context), width: 1);
    final accentText = AppColors.aiText(context);
    final hasHeader = title != null || leadingIcon != null || trailing != null;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasHeader)
          Row(
            children: [
              if (leadingIcon != null) ...[
                Icon(leadingIcon, size: 16, color: accentText),
                const SizedBox(width: 8),
              ],
              if (title != null)
                Expanded(
                  child: Text(
                    title!,
                    style: AppTypography.body(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: accentText,
                      letterSpacing: 0.3,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                )
              else
                const Spacer(),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ],
            ],
          ),
        if (hasHeader && child != null) const SizedBox(height: 8),
        if (child != null) child!,
      ],
    );

    if (onTap == null) {
      return Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: surface,
          borderRadius: radius,
          border: border,
        ),
        child: content,
      );
    }

    return Material(
      color: surface,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        splashColor: AppColors.aiAccent.withValues(alpha: 0.14),
        highlightColor: AppColors.aiAccent.withValues(alpha: 0.06),
        child: Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: border,
          ),
          child: content,
        ),
      ),
    );
  }
}
