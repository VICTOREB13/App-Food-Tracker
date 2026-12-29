import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_floating_bottom_dock.dart';
import 'package:food_tracker/features/biometrics_weight/biometrics_weight.dart';
import 'package:food_tracker/features/pantry_inventory/pantry_inventory.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'dashboard.controller.dart';
import 'dashboard.view.dart';

/// Root 4-tab application shell hosting a lazy [IndexedStack] and floating dock.
class AppShellView extends StatefulWidget {
  final int initialIndex;
  final DashboardController? dashboardController;

  const AppShellView({
    super.key,
    this.initialIndex = 0,
    this.dashboardController,
  });

  @override
  State<AppShellView> createState() => _AppShellViewState();
}

class _AppShellViewState extends State<AppShellView> {
  static const int _tabCount = 4;
  late int _currentIndex;
  late final Set<int> _visitedTabs;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, _tabCount - 1);
    _visitedTabs = <int>{_currentIndex};
  }

  void _selectTab(int index) {
    final next = index.clamp(0, _tabCount - 1);
    if (next == _currentIndex && _visitedTabs.contains(next)) return;
    setState(() {
      _currentIndex = next;
      _visitedTabs.add(next);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isKeyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      backgroundColor: AppColors.background(context),
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          IndexedStack(
            index: _currentIndex,
            children: [
              _visitedTabs.contains(0)
                  ? DashboardView(
                      controller: widget.dashboardController,
                      embeddedInShell: true,
                      onNavigateToTab: _selectTab,
                    )
                  : const SizedBox.shrink(),
              _visitedTabs.contains(1)
                  ? const MetricsScreen(embeddedInShell: true)
                  : const SizedBox.shrink(),
              _visitedTabs.contains(2)
                  ? const PantryInventoryView(embeddedInShell: true)
                  : const SizedBox.shrink(),
              _visitedTabs.contains(3)
                  ? const SettingsProfileView(embeddedInShell: true)
                  : const SizedBox.shrink(),
            ],
          ),
          if (!isKeyboardOpen)
            Positioned(
              left: 16,
              right: 16,
              bottom: 0,
              child: VeFloatingBottomDock(
                currentIndex: _currentIndex,
                onSelectTab: _selectTab,
              ),
            ),
        ],
      ),
    );
  }
}
