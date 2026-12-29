import 'package:food_tracker/core/adapters/encrypted_storage_adapter.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/ports/secure_storage_port.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'biometrics_weight.controller.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/domain/meal.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_app_bar.dart';
import 'package:food_tracker/core/ui/components/ve_floating_bottom_dock.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/calorie_compliance_bento_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/clinical_export_dialog.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/macro_distribution_bento_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/quick_weight_entry_dialog.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/streak_compliance_bento_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/weight_history_bento_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/weight_trend_bento_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/weekly_digest_card.dart';

/// Dedicated screen with Bento Grid for historical analytics and progress tracking.
class MetricsScreen extends StatefulWidget {
  final bool embeddedInShell;
  const MetricsScreen({super.key, this.embeddedInShell = false});

  /// Returns the inclusive start date for a trailing [selectedDays] calendar window.
  /// Passing `<= 0` returns the historical sentinel start date (`2000-01-01`).
  static DateTime computeRangeStart(DateTime now, int selectedDays) {
    if (selectedDays <= 0) return DateTime(2000, 1, 1);
    final today = DateTime(now.year, now.month, now.day);
    return today.subtract(Duration(days: selectedDays - 1));
  }

  @override
  State<MetricsScreen> createState() => _MetricsScreenState();
}

class _MetricsScreenState extends State<MetricsScreen> {
  final BiometricsWeightController _mealController =
      resolveService<BiometricsWeightController>(() => BiometricsWeightController.instance);
  int _selectedDays = 30;
  List<Meal> _rangeMeals = [];
  DailyGoals _dailyGoals =
      resolveService<SettingsProfileController>(() => SettingsProfileController.instance).dailyGoals;

  static const List<int> _availableRanges = [7, 30, 90, 0];

  @override
  void initState() {
    super.initState();
    _mealController.addListener(_onControllerChange);
    _loadData();
  }

  @override
  void dispose() {
    _mealController.removeListener(_onControllerChange);
    super.dispose();
  }

  void _onControllerChange() {
    if (mounted) setState(() {});
  }

  Future<void> _loadData() async {
    try {
      await _mealController.loadWeightLogs(days: _selectedDays);
      final now = DateTime.now();
      final start = MetricsScreen.computeRangeStart(now, _selectedDays);
      DailyGoals goals =
          resolveService<SettingsProfileController>(() => SettingsProfileController.instance).dailyGoals;
      try {
        final storage = resolveService<ISecureStoragePort>(
          () => EncryptedStorageAdapter(
            service: resolveService<SecureStorageService>(
              () => SecureStorageService.instance,
            ),
          ),
        );
        goals = await storage.getDailyGoals();
      } catch (_) {}
      final db = resolveService<DatabaseService>(() => DatabaseService.instance);
      List<Meal> meals;
      try {
        final aggregates = await db.getDailyMacroAggregates(start, now);
        meals = aggregates
            .map(
              (agg) => Meal(
                id: 'agg_${agg.dateKey}',
                name: agg.dateKey,
                date: DateTime.tryParse(agg.dateKey) ?? now,
                calories: agg.calories,
                protein: agg.protein,
                carbs: agg.carbs,
                fat: agg.fat,
                fiber: agg.fiber,
                sodium: agg.sodium,
                sugar: agg.sugar,
              ),
            )
            .toList(growable: false);
      } on UnsupportedError {
        meals = _selectedDays == 0
            ? await db.getAllMeals()
            : await db.getMealsByRange(start, now);
      }
      if (mounted) {
        setState(() {
          _rangeMeals = meals;
          _dailyGoals = goals;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _rangeMeals = []);
      }
    }
  }

  Future<void> _onSelectRange(int days) async {
    if (_selectedDays == days) return;
    setState(() => _selectedDays = days);
    await _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final dockOffset = widget.embeddedInShell ? VeFloatingBottomDock.reservedBottomSpace(context) : 0.0;
    final primaryFg = AppColors.textForAccent(context, AppColors.primary);
    return Scaffold(
      appBar: VeAppBar(
        title: l10n.metricsAndProgress,
        subtitle: l10n.localFirstAnalytics,
        showVeBadge: false,
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TextButton.icon(
              key: const ValueKey('record_weight_action_button'),
              onPressed: () => showQuickWeightEntryDialog(
                context,
                initialWeight: _mealController.currentWeight,
              ),
              style: TextButton.styleFrom(
                backgroundColor: AppColors.primaryFill,
                foregroundColor: Colors.white,
                minimumSize: const Size(48, 40),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.monitor_weight_outlined, size: 16),
              label: Text(
                l10n.recordWeight,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.file_download_outlined, color: primaryFg),
            tooltip: l10n.exportClinicalReportTooltip,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () => showClinicalExportDialog(context),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        color: AppColors.primaryFill,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 14, 16, dockOffset + 24),
          children: [
            _buildRangeSelector(),
            const SizedBox(height: 14),
            WeightTrendBentoCard(logs: _mealController.weightLogs),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: CalorieComplianceBentoCard(
                    meals: _rangeMeals,
                    days: _selectedDays,
                    goals: _dailyGoals,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: StreakComplianceBentoCard(
                    meals: _rangeMeals,
                    days: _selectedDays,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            MacroDistributionBentoCard(meals: _rangeMeals, goals: _dailyGoals),
            const SizedBox(height: 14),
            WeeklyDigestCard(meals: _rangeMeals, goals: _dailyGoals),
            const SizedBox(height: 14),
            WeightHistoryBentoCard(logs: _mealController.weightLogs),
          ],
        ),
      ),
    );
  }

  Widget _buildRangeSelector() {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          Text(
            l10n.periodLabel,
            style: AppTypography.body(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(width: 12),
          for (final days in _availableRanges)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: ChoiceChip(
                label: Text(days == 0 ? l10n.allTimeHistorical : l10n.periodDays(days.toString())),
                selected: _selectedDays == days,
                onSelected: (_) => _onSelectRange(days),
                labelStyle: AppTypography.body(
                  fontSize: 12,
                  fontWeight: _selectedDays == days ? FontWeight.w700 : FontWeight.w500,
                  color: _selectedDays == days ? Colors.white : AppColors.textSecondary(context),
                ),
                selectedColor: AppColors.primaryFill,
                backgroundColor: AppColors.surface(context),
                side: BorderSide(
                  color: _selectedDays == days ? AppColors.primaryFill : AppColors.border(context),
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                showCheckmark: false,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
            ),
        ],
      ),
    );
  }
}

/// Canonical VSA alias for MetricsScreen
typedef MetricsView = MetricsScreen;
