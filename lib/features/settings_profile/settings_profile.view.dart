import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_app_bar.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/core/ui/components/ve_logo.dart';
import 'package:food_tracker/features/settings_profile/widgets/ai_provider_selector_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/api_key_input_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/app_update_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/backup_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/daily_goals_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/database_maintenance_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/gemini_model_selector_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/language_selector_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/photo_pruning_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/settings_navigation_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/storage_mode_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/usda_api_key_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'settings_profile.controller.dart';
export 'user_profile.view.dart';

/// Primary settings view in the Settings & Profile vertical slice.
class SettingsProfileView extends StatefulWidget {
  final SettingsProfileController? controller;

  const SettingsProfileView({super.key, this.controller});

  @override
  State<SettingsProfileView> createState() => _SettingsProfileViewState();
}

class _SettingsProfileViewState extends State<SettingsProfileView> {
  late final SettingsProfileController _controller;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? SettingsProfileController.instance;
    _controller.addListener(_onControllerChange);
    _controller.init();
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChange);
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

  void _showThemeSelector() {
    final manager = ThemeManager.instance;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        final l10n = AppLocalizations.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.visualThemeHeader,
                  style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: AppColors.textSecondary(context)),
                ),
                const SizedBox(height: 12),
                ListTile(
                  title: Text(l10n.themeDarkLabel),
                  leading: const Icon(Icons.dark_mode_outlined),
                  trailing: manager.themeMode == ThemeMode.dark ? const Icon(Icons.check, color: AppColors.primary) : null,
                  onTap: () { manager.setThemeMode(ThemeMode.dark); Navigator.of(sheetContext).pop(); },
                ),
                ListTile(
                  title: Text(l10n.themeLightLabel),
                  leading: const Icon(Icons.light_mode_outlined),
                  trailing: manager.themeMode == ThemeMode.light ? const Icon(Icons.check, color: AppColors.primary) : null,
                  onTap: () { manager.setThemeMode(ThemeMode.light); Navigator.of(sheetContext).pop(); },
                ),
                ListTile(
                  title: Text(l10n.themeSystemLabel),
                  leading: const Icon(Icons.brightness_auto_outlined),
                  trailing: manager.themeMode == ThemeMode.system ? const Icon(Icons.check, color: AppColors.primary) : null,
                  onTap: () { manager.setThemeMode(ThemeMode.system); Navigator.of(sheetContext).pop(); },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeManager = ThemeManager.instance;
    final l10n = AppLocalizations.of(context);
    final activeProvider = _controller.activeProvider;

    return Scaffold(
      appBar: VeAppBar(
        title: l10n.settings,
        subtitle: l10n.settingsSubtitle,
        actions: [
          IconButton(
            icon: Icon(themeManager.isDarkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 20),
            tooltip: l10n.changeThemeTooltip,
            onPressed: () => themeManager.toggleTheme(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          AiProviderSelectorCard(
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
          const SizedBox(height: 16),
          if (activeProvider == AiInferenceProvider.gemini) ...[
            ApiKeyInputCard(
              currentApiKey: _controller.geminiApiKey,
              onSaveApiKey: (key) async {
                await _controller.saveApiKey(key);
                _showSnack(key.isEmpty ? l10n.apiKeyRemoved : l10n.apiKeySavedSecurely);
              },
            ),
            const SizedBox(height: 16),
            GeminiModelSelectorCard(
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
            const SizedBox(height: 16),
          ],
          UsdaApiKeyCard(
            currentApiKey: _controller.usdaApiKey,
            onSaveApiKey: (key) async {
              await _controller.saveUsdaApiKey(key);
              _showSnack(key.isEmpty ? l10n.usdaApiKeyRemoved : l10n.usdaApiKeySavedSecurely);
            },
          ),
          const SizedBox(height: 16),
          const SettingsNavigationCard(),
          const SizedBox(height: 16),
          DailyGoalsCard(
            initialGoals: _controller.dailyGoals,
            onSaveGoals: (goals) async {
              await _controller.saveDailyGoals(goals);
              _showSnack(l10n.nutritionalGoalsUpdatedSuccess);
            },
          ),
          const SizedBox(height: 16),
          DatabaseMaintenanceCard(
            stats: _controller.dbStats,
            isLoading: _controller.isLoading,
            onOptimize: () async {
              await _controller.optimizeDatabase();
              _showSnack(l10n.sqliteDatabaseVacuumSuccess);
            },
          ),
          const SizedBox(height: 16),
          const PhotoPruningCard(),
          const SizedBox(height: 16),
          const AppUpdateCard(),
          const SizedBox(height: 16),
          BackupCard(
            onExport: () => _controller.exportBackup(),
            onImport: (json) => _controller.importBackup(json),
          ),
          const SizedBox(height: 16),
          const LanguageSelectorCard(),
          const SizedBox(height: 16),
          const StorageModeCard(),
          const SizedBox(height: 16),
          VeCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.palette_outlined, color: AppColors.primary),
              title: Text(l10n.appearanceAndDesignSystem, style: AppTypography.display(fontWeight: FontWeight.w600)),
              subtitle: Text(
                themeManager.isDarkMode ? l10n.themeDarkLabel : l10n.themeLightLabel,
                style: AppTypography.body(fontSize: 12, color: AppColors.textSecondary(context)),
              ),
              trailing: const Icon(Icons.chevron_right, size: 20),
              onTap: _showThemeSelector,
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Column(
              children: [
                const VeLogo(size: 36, borderRadius: 10),
                const SizedBox(height: 10),
                Text(
                  l10n.appFooterNotice,
                  textAlign: TextAlign.center,
                  style: AppTypography.body(fontSize: 11, color: AppColors.textMuted(context)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
