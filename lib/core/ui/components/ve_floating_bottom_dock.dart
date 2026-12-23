import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Translucent 4-tab floating pill dock for primary shell navigation.
class VeFloatingBottomDock extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onSelectTab;

  static const double dockHeight = 60.0;
  static const double bottomMargin = 12.0;

  const VeFloatingBottomDock({
    super.key,
    required this.currentIndex,
    required this.onSelectTab,
  });

  /// Total bottom viewport space reserved by the floating dock and safe area.
  static double reservedBottomSpace(BuildContext context) =>
      dockHeight + bottomMargin + MediaQuery.paddingOf(context).bottom;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = AppColors.isDark(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final radius = BorderRadius.circular(AppColors.pillRadius);
    final items = <_DockItem>[
      _DockItem(0, Icons.today_outlined, Icons.today_rounded, l10n.today),
      _DockItem(1, Icons.insights_outlined, Icons.insights_rounded, l10n.metrics),
      _DockItem(2, Icons.kitchen_outlined, Icons.kitchen_rounded, l10n.navPantryTab),
      _DockItem(3, Icons.settings_outlined, Icons.settings_rounded, l10n.settings),
    ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: bottomMargin),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: isDark
                ? null
                : const [BoxShadow(color: Color(0x14000000), blurRadius: 20, offset: Offset(0, 6))],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                constraints: const BoxConstraints(minHeight: dockHeight),
                decoration: BoxDecoration(
                  color: AppColors.surface(context).withValues(alpha: isDark ? 0.88 : 0.92),
                  borderRadius: radius,
                  border: Border.all(color: AppColors.border(context), width: 1),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Row(
                      children: items
                          .map((item) => _DockTabButton(
                                item: item,
                                isSelected: currentIndex == item.index,
                                isDark: isDark,
                                disableAnimations: disableAnimations,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  onSelectTab(item.index);
                                },
                              ))
                          .toList(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockTabButton extends StatelessWidget {
  final _DockItem item;
  final bool isSelected;
  final bool isDark;
  final bool disableAnimations;
  final VoidCallback onTap;

  const _DockTabButton({
    required this.item,
    required this.isSelected,
    required this.isDark,
    required this.disableAnimations,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = isSelected
        ? AppColors.textForAccent(context, AppColors.primary)
        : AppColors.textSecondary(context);
    final pillColor = isSelected
        ? AppColors.primary.withValues(alpha: isDark ? 0.18 : 0.12)
        : Colors.transparent;

    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        label: item.label,
        excludeSemantics: true,
        child: InkWell(
          key: ValueKey('dock_tab_${item.index}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppColors.pillRadius - 6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: AnimatedContainer(
              duration: disableAnimations ? Duration.zero : const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              decoration: BoxDecoration(
                color: pillColor,
                borderRadius: BorderRadius.circular(AppColors.pillRadius - 6),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(isSelected ? item.activeIcon : item.icon, size: 20, color: fg),
                  const SizedBox(height: 2),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(
                          fontSize: 11,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: fg,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockItem {
  final int index;
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const _DockItem(this.index, this.icon, this.activeIcon, this.label);
}
