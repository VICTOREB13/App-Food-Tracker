import 'package:food_tracker/core/di/service_registry.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/constants/app_constants.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_app_bar.dart';
import 'package:food_tracker/core/ui/components/ve_floating_bottom_dock.dart';
import 'package:food_tracker/core/ui/components/ve_logo.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/features/settings_profile/widgets/ai_provider_selector_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/api_key_input_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/app_update_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/backup_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/daily_goals_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/database_maintenance_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/diagnostics_telemetry_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/gemini_model_selector_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/language_selector_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/photo_pruning_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/settings_group_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/settings_navigation_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/settings_row_tile.dart';
import 'package:food_tracker/features/settings_profile/widgets/storage_mode_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/usda_api_key_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'settings_profile.controller.dart';
export 'user_profile.view.dart';

/// Primary settings view organized into 3 iOS-style grouped containers.
class SettingsProfileView extends StatefulWidget {
  final SettingsProfileController? controller;
  final bool embeddedInShell;

  const SettingsProfileView({
    super.key,
    this.controller,
    this.embeddedInShell = false,
  });

  @override
  State<SettingsProfileView> createState() => _SettingsProfileViewState();
}

class _SettingsProfileViewState extends State<SettingsProfileView> {
  late final SettingsProfileController _controller;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ??
        resolveService<SettingsProfileController>(() => SettingsProfileController.instance);
    _controller.addListener(_onControllerChange);
    resolveService<ThemeManager>(() => ThemeManager.instance).addListener(_onControllerChange);
    _controller.init();
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChange);
    resolveService<ThemeManager>(() => ThemeManager.instance).removeListener(_onControllerChange);
    super.dispose();
  }

  void _onControllerChange() {
    if (mounted) setState(() {});
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.protein),
    );
  }

  String _resolveThemeLabel(ThemeMode mode, bool isEffectiveDark, AppLocalizations l10n) {
    switch (mode) {
      case ThemeMode.dark:
        return l10n.themeDarkLabel;
      case ThemeMode.light:
        return l10n.themeLightLabel;
      case ThemeMode.system:
        return isEffectiveDark ? l10n.themeSystemDarkSuffix : l10n.themeSystemLightSuffix;
    }
  }

  void _showThemeSelector() {
    final manager = resolveService<ThemeManager>(() => ThemeManager.instance);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final l10n = AppLocalizations.of(sheetContext);
        final checkColor = AppColors.textForAccent(sheetContext, AppColors.primary);
        final options = <(ThemeMode, String, IconData)>[
          (ThemeMode.dark, l10n.themeDarkLabel, Icons.dark_mode_outlined),
          (ThemeMode.light, l10n.themeLightLabel, Icons.light_mode_outlined),
          (ThemeMode.system, l10n.themeSystemLabel, Icons.brightness_auto_outlined),
        ];
        return Material(
          color: AppColors.surface(sheetContext),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.visualThemeHeader,
                    style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: AppColors.textSecondary(sheetContext)),
                  ),
                  const SizedBox(height: 12),
                  for (final opt in options)
                    ListTile(
                      title: Text(opt.$2),
                      leading: Icon(opt.$3),
                      trailing: manager.themeMode == opt.$1 ? Icon(Icons.check, color: checkColor) : null,
                      onTap: () {
                        manager.setThemeMode(opt.$1);
                        Navigator.of(sheetContext).pop();
                      },
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeManager = resolveService<ThemeManager>(() => ThemeManager.instance);
    final isEffectiveDark = themeManager.isEffectiveDark(context);
    final l10n = AppLocalizations.of(context);
    final activeProvider = _controller.activeProvider;
    final themeLabel = _resolveThemeLabel(themeManager.themeMode, isEffectiveDark, l10n);

    return Scaffold(
      appBar: VeAppBar(
        title: l10n.settings,
        subtitle: l10n.settingsSubtitle,
        actions: [
          IconButton(
            icon: Icon(isEffectiveDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 20),
            tooltip: l10n.changeThemeTooltip,
            onPressed: () => themeManager.toggleTheme(),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          (widget.embeddedInShell ? VeFloatingBottomDock.reservedBottomSpace(context) : 0.0) + 16,
        ),
        children: [
          SettingsGroupCard(
            title: l10n.settingsGroupProfileGoals,
            children: [
              const SettingsNavigationCard(embedded: true),
              DailyGoalsCard(
                embedded: true,
                initialGoals: _controller.dailyGoals,
                onSaveGoals: (goals) async {
                  await _controller.saveDailyGoals(goals);
                  _showSnack(l10n.nutritionalGoalsUpdatedSuccess);
                },
              ),
            ],
          ),
          const SizedBox(height: 20),
          SettingsGroupCard(
            title: l10n.settingsGroupAiProviders,
            children: [
              AiProviderSelectorCard(
                embedded: true,
                activeProvider: activeProvider,
                apiKey: _controller.apiKeyForProvider(activeProvider),
                selectedModel: _controller.selectedModelForProvider(activeProvider),
                models: _controller.modelsForProvider(activeProvider),
                isLoadingModels: _controller.isLoadingProviderModels,
                isOnlineModels: _controller.isOnlineProviderModels,
                onSelectProvider: (provider) => _controller.selectAiProvider(provider),
                onSaveApiKey: (key) async {
                  await _controller.saveProviderApiKey(activeProvider, key);
                  _showSnack(key.isEmpty ? l10n.providerApiKeyRemoved : l10n.providerApiKeySaved);
                },
                onSelectModel: (model) async {
                  await _controller.saveProviderModel(activeProvider, model);
                  _showSnack(l10n.modelSelectedForVision(model));
                },
                onRefreshModels: () => _controller.loadProviderModels(activeProvider, forceRefresh: true),
              ),
              if (activeProvider == AiInferenceProvider.gemini) ...[
                ApiKeyInputCard(
                  embedded: true,
                  currentApiKey: _controller.geminiApiKey,
                  onSaveApiKey: (key) async {
                    await _controller.saveApiKey(key);
                    _showSnack(key.isEmpty ? l10n.apiKeyRemoved : l10n.apiKeySavedSecurely);
                  },
                ),
                GeminiModelSelectorCard(
                  embedded: true,
                  apiKey: _controller.geminiApiKey,
                  selectedModel: _controller.selectedGeminiModel,
                  models: _controller.availableGeminiModels,
                  isLoading: _controller.isLoadingModels,
                  isOnline: _controller.isOnlineModels,
                  onSelectModel: (model) async {
                    await _controller.saveSelectedGeminiModel(model);
                    _showSnack(l10n.modelSelectedForVision(model));
                  },
                  onRefresh: () => _controller.loadAvailableGeminiModels(forceRefresh: true),
                ),
              ],
              UsdaApiKeyCard(
                embedded: true,
                currentApiKey: _controller.usdaApiKey,
                onSaveApiKey: (key) async {
                  await _controller.saveUsdaApiKey(key);
                  _showSnack(key.isEmpty ? l10n.usdaApiKeyRemoved : l10n.usdaApiKeySavedSecurely);
                },
              ),
            ],
          ),
          const SizedBox(height: 20),
          SettingsGroupCard(
            title: l10n.settingsGroupAppData,
            children: [
              SettingsRowTile(
                icon: isEffectiveDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                iconColor: AppColors.primary,
                title: l10n.appearanceAndDesignSystem,
                subtitle: themeLabel,
                onTap: _showThemeSelector,
              ),
              const LanguageSelectorCard(embedded: true),
              const StorageModeCard(embedded: true),
              BackupCard(
                embedded: true,
                onExport: () => _controller.exportBackup(),
                onImport: (json) => _controller.importBackup(json),
              ),
              const PhotoPruningCard(embedded: true),
              DatabaseMaintenanceCard(
                embedded: true,
                stats: _controller.dbStats,
                isLoading: _controller.isLoading,
                onOptimize: () async {
                  await _controller.optimizeDatabase();
                  _showSnack(l10n.sqliteDatabaseVacuumSuccess);
                },
                onClearPortionMemory: () async {
                  await resolveService<CorrectionMemoryService>(() => CorrectionMemoryService.instance).clear();
                  _showSnack(l10n.portionMemoryClearedMessage);
                },
              ),
              const DiagnosticsTelemetryCard(embedded: true),
              const AppUpdateCard(embedded: true),
            ],
          ),
          const SizedBox(height: 24),
          Center(
            child: Column(
              children: [
                const VeLogo(size: 36, borderRadius: 10),
                const SizedBox(height: 10),
                Text(l10n.appFooterNotice, textAlign: TextAlign.center, style: AppTypography.body(fontSize: 11, color: AppColors.textMuted(context))),
                const SizedBox(height: 4),
                Text('v${AppConstants.appVersion}', textAlign: TextAlign.center, style: AppTypography.mono(fontSize: 11, color: AppColors.textMuted(context))),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
