import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/services/platform/home_widget_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_floating_bottom_dock.dart';
import 'package:food_tracker/features/biometrics_weight/biometrics_weight.dart';
import 'package:food_tracker/features/dashboard/widgets/dashboard_fab_menu.dart';
import 'package:food_tracker/features/dashboard/widgets/voice_meal_recording_dialog.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'dashboard.controller.dart';
import 'dashboard_actions.helper.dart';
import 'dashboard_bento_grid.view.dart';
import 'dashboard_header.view.dart';

/// Primary dashboard view orchestrating Bento Grid modules, actions, and deep links.
class DashboardView extends StatefulWidget {
  final DashboardController? controller;
  final bool embeddedInShell;
  final ValueChanged<int>? onNavigateToTab;

  const DashboardView({
    super.key,
    this.controller,
    this.embeddedInShell = false,
    this.onNavigateToTab,
  });

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  late final DashboardController _controller;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? resolveService<DashboardController>(() => DashboardController.instance);
    _controller.addListener(_onControllerChange);
    _controller.init();
    resolveService<HomeWidgetService>(() => HomeWidgetService.instance).init(
      onDeepLink: (uri) {
        if (!mounted) return;
        DashboardActionsHelper.handleWidgetDeepLink(
          context,
          _controller,
          uri,
          onNavigateToTab: widget.onNavigateToTab,
        );
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) DashboardActionsHelper.checkUpdateSilently(context);
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChange);
    super.dispose();
  }

  void _onControllerChange() {
    if (mounted) setState(() {});
  }

  void _openMealDetail(Meal meal) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => MealDetailView(initialMeal: meal)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fabBottomOffset = widget.embeddedInShell
        ? VeFloatingBottomDock.dockHeight + VeFloatingBottomDock.bottomMargin
        : 0.0;
    final listBottomPadding = widget.embeddedInShell
        ? 112.0 + MediaQuery.paddingOf(context).bottom
        : 84.0;

    return Scaffold(
      appBar: DashboardHeaderView(
        streakDays: _controller.streakDays,
        onMetricsTap: widget.embeddedInShell
            ? null
            : () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const MetricsScreen()),
                ),
        onSettingsTap: widget.embeddedInShell
            ? null
            : () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SettingsProfileView()),
                ),
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: fabBottomOffset),
        child: DashboardFabMenu(
          onAiPhotoScan: () => DashboardActionsHelper.handleAiPhotoScan(
            context,
            _controller,
            ImageSource.camera,
          ),
          onGalleryScan: () => DashboardActionsHelper.handleAiPhotoScan(
            context,
            _controller,
            ImageSource.gallery,
          ),
          onBarcodeScan: () => DashboardActionsHelper.handleBarcodeScan(context, _controller),
          onManualEntry: () => DashboardActionsHelper.openManualEntry(context, _controller),
          onQuickWater: () => DashboardActionsHelper.handleQuickWater(context, _controller),
          onQuickMeal: () => DashboardActionsHelper.handleQuickMeal(context, _controller),
          onVoiceDictation: () => showVoiceMealRecordingDialog(context),
          onVideoScan: () => DashboardActionsHelper.handleMultiAngleScan(context, _controller),
          onWhatToEat: () => DashboardActionsHelper.openWhatToEatSheet(context, _controller),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => _controller.loadMeals(),
        color: AppColors.primary,
        child: ListView(
          padding: EdgeInsets.only(left: 16, right: 16, top: 12, bottom: listBottomPadding),
          children: [
            DashboardBentoGridView(
              state: _controller.state,
              onDateSelected: _controller.setSelectedDate,
              onPreviousDay: _controller.goToPreviousDay,
              onNextDay: _controller.goToNextDay,
              onToday: _controller.goToToday,
              onMealTap: _openMealDetail,
              onAddMeal: (type) => DashboardActionsHelper.openManualEntry(
                context,
                _controller,
                defaultType: type,
              ),
              onOpenMeal: _openMealDetail,
            ),
          ],
        ),
      ),
    );
  }
}
