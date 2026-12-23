import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

class VeCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderRadius;
  final bool enableShadow;

  const VeCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.backgroundColor,
    this.borderColor,
    this.borderRadius = AppColors.cardRadius,
    this.enableShadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final showShadow = enableShadow && !AppColors.isDark(context);
    final radius = BorderRadius.circular(borderRadius);
    final surface = backgroundColor ?? AppColors.surface(context);
    final border = Border.all(
      color: borderColor ?? AppColors.border(context),
      width: 1,
    );
    final shadow = showShadow
        ? const [
            BoxShadow(
              color: Color(0x06000000),
              blurRadius: 18,
              offset: Offset(0, 4),
            ),
          ]
        : null;

    if (onTap == null) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: surface,
          borderRadius: radius,
          border: border,
          boxShadow: shadow,
        ),
        child: child,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: shadow,
      ),
      child: Material(
        color: surface,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          splashColor: AppColors.primary.withValues(alpha: 0.12),
          highlightColor: AppColors.primary.withValues(alpha: 0.05),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: border,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
