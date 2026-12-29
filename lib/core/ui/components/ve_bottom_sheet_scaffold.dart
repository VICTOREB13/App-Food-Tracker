import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Unified bottom sheet chrome with 22dp top radius, 1px border, drag handle,
/// optional header, safe area, and automatic keyboard inset clearance.
class VeBottomSheetScaffold extends StatelessWidget {
  final Widget child;
  final String? title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onClose;
  final bool showCloseButton;
  final bool showDragHandle;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final BoxConstraints? constraints;

  const VeBottomSheetScaffold({
    super.key,
    required this.child,
    this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onClose,
    this.showCloseButton = false,
    this.showDragHandle = true,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 20),
    this.backgroundColor,
    this.constraints,
  });

  bool get _hasHeader =>
      title != null || subtitle != null || leading != null || trailing != null || showCloseButton || onClose != null;

  @override
  Widget build(BuildContext context) {
    final borderSide = BorderSide(color: AppColors.border(context), width: 1);
    final topRadius = const BorderRadius.vertical(top: Radius.circular(AppColors.cardRadius));
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final l10n = AppLocalizations.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: constraints,
        decoration: BoxDecoration(
          color: backgroundColor ?? AppColors.surface(context),
          borderRadius: topRadius,
          border: Border(top: borderSide, left: borderSide, right: borderSide),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showDragHandle)
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 8),
                    child: Center(
                      child: Container(
                        key: const ValueKey('ve_sheet_drag_handle'),
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(color: AppColors.border(context), borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                  ),
                if (_hasHeader)
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, showDragHandle ? 4 : 16, (showCloseButton || onClose != null) ? 8 : 20, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (leading != null) ...[leading!, const SizedBox(width: 12)],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (title != null)
                                Text(
                                  title!,
                                  style: AppTypography.display(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary(context)),
                                ),
                              if (subtitle != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  subtitle!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.body(fontSize: 12, color: AppColors.textSecondary(context)),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (trailing != null) trailing!,
                        if (showCloseButton || onClose != null)
                          IconButton(
                            key: const ValueKey('ve_sheet_close_button'),
                            onPressed: onClose ?? () => Navigator.of(context).maybePop(),
                            tooltip: l10n.closeAction,
                            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                            icon: Icon(Icons.close_rounded, size: 20, color: AppColors.textSecondary(context)),
                          ),
                      ],
                    ),
                  ),
                Flexible(child: Padding(padding: padding, child: child)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
