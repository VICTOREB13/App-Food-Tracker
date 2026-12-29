import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/adapters/encrypted_storage_adapter.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/core/ports/database_port.dart';
import 'package:food_tracker/core/ports/secure_storage_port.dart';
import 'package:food_tracker/core/services/ai/gemini_model_service.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_model_service.dart';
import 'package:food_tracker/core/services/platform/home_widget_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/biometrics_weight/services/metabolic_calculator.dart';
import 'package:food_tracker/features/data_backup/services/backup_service.dart';
import 'ai_provider_settings.mixin.dart';
import 'settings_profile.model.dart';

/// State controller for Settings & User Profile managing multi-provider BYOK,
/// theme, locale, metabolic goals, and database maintenance via hexagonal ports.
class SettingsProfileController extends ChangeNotifier with AiProviderSettingsMixin {
  static SettingsProfileController instance = SettingsProfileController();

  final ISecureStoragePort _secureStorage;
  final IDatabasePort? _dbPort;
  final IUserProfileDao _userProfileDao;
  GeminiModelService _geminiModelService;
  final OpenAiCompatibleModelService _openAiModelService;
  final ThemeManager _themeManager;
  final HomeWidgetService? _homeWidgetOverride;
  final BackupService? _backupOverride;
  SettingsProfileState _state = SettingsProfileState.initial;
  int _requestSeq = 0;
  int _modelsRequestSeq = 0;

  SettingsProfileController({
    ISecureStoragePort? secureStoragePort,
    IDatabasePort? databasePort,
    IUserProfileDao? userProfileDao,
    GeminiModelService? geminiModelService,
    OpenAiCompatibleModelService? openAiModelService,
    ThemeManager? themeManager,
    HomeWidgetService? homeWidgetService,
    BackupService? backupService,
  })  : _secureStorage = secureStoragePort ?? resolveService<ISecureStoragePort>(() => EncryptedStorageAdapter(service: resolveService<SecureStorageService>(() => SecureStorageService.instance))),
        _dbPort = databasePort ?? (getIt.isRegistered<IDatabasePort>() ? getIt<IDatabasePort>() : null),
        _userProfileDao = userProfileDao ?? (databasePort?.userProfileDao ?? resolveService<IUserProfileDao>(() => resolveService<DatabaseService>(() => DatabaseService.instance).userProfileDao)),
        _geminiModelService = geminiModelService ?? resolveService<GeminiModelService>(() => GeminiModelService.instance),
        _openAiModelService = openAiModelService ?? resolveService<OpenAiCompatibleModelService>(() => OpenAiCompatibleModelService.instance),
        _themeManager = themeManager ?? resolveService<ThemeManager>(() => ThemeManager.instance),
        _homeWidgetOverride = homeWidgetService,
        _backupOverride = backupService;

  HomeWidgetService get _homeWidget => _homeWidgetOverride ?? resolveService<HomeWidgetService>(() => HomeWidgetService.instance);
  BackupService get _backup => _backupOverride ?? resolveService<BackupService>(() => BackupService.instance);
  Future<Map<String, dynamic>> _dbStats() => _dbPort?.getDatabaseStats() ?? resolveService<DatabaseService>(() => DatabaseService.instance).getDatabaseStats();

  @visibleForTesting static void setMockInstance(SettingsProfileController mock) => instance = mock;
  @visibleForTesting static void resetInstance() => instance = SettingsProfileController();
  @visibleForTesting void setGeminiModelServiceForTesting(GeminiModelService s) => _geminiModelService = s;

  @override SettingsProfileState get state => _state;
  @override ISecureStoragePort get secureStoragePort => _secureStorage;
  @override OpenAiCompatibleModelService get openAiModelService => _openAiModelService;
  @override void updateProviderState(SettingsProfileState next) { _state = next; notifyListeners(); }

  UserProfile? get profile => _state.profile;
  String? get geminiApiKey => _state.geminiApiKey;
  bool get hasApiKey => _state.hasApiKey;
  bool get hasUsdaApiKey => _state.hasUsdaApiKey;
  String? get selectedGeminiModel => _state.selectedGeminiModel;
  String? get usdaApiKey => _state.usdaApiKey;
  List<GeminiModelInfo> get availableGeminiModels => _state.availableGeminiModels;
  bool get isLoadingModels => _state.isLoadingModels;
  bool get isOnlineModels => _state.isOnlineModels;
  DailyGoals get dailyGoals => _state.dailyGoals;
  Map<String, dynamic> get dbStats => _state.dbStats;
  bool get isLoading => _state.isLoading;
  bool get isSaving => _state.isSaving;
  StorageMode get storageMode => _state.storageMode;
  Locale? get currentLocale => _state.locale;
  ThemeMode get themeMode => _state.themeMode;

  Future<void> init() async {
    final seq = ++_requestSeq;
    _state = _state.copyWith(isLoading: true);
    notifyListeners();
    try {
      await loadLocale();
      if (seq != _requestSeq) return;
      final mode = await _secureStorage.getStorageMode();
      final gemKey = await _secureStorage.getGeminiApiKey();
      final model = await _secureStorage.getSelectedGeminiModel();
      final usdaKey = await _secureStorage.getUsdaApiKey();
      final goals = await _secureStorage.getDailyGoals();
      UserProfile? userProf;
      try {
        userProf = await _userProfileDao.getUserProfile();
      } catch (e) {
        debugPrint('SettingsProfileController: failed to load profile in init: $e');
        userProf = null;
      }
      final stats = await _dbStats();
      if (seq != _requestSeq) return;
      _state = _state.copyWith(
        storageMode: mode, geminiApiKey: gemKey, selectedGeminiModel: model,
        usdaApiKey: usdaKey, dailyGoals: goals, profile: userProf,
        dbStats: stats, themeMode: _themeManager.themeMode,
      );
      if (gemKey != null && gemKey.trim().isNotEmpty) {
        await loadAvailableGeminiModels();
      } else {
        _state = _state.copyWith(
          availableGeminiModels: GeminiModelService.fallbackModels,
          isOnlineModels: false,
          selectedGeminiModel: model ?? GeminiModelService.fallbackModels.first.name,
        );
      }
      if (seq != _requestSeq) return;
      await initProviderSettings();
    } finally {
      if (seq == _requestSeq) {
        _state = _state.copyWith(isLoading: false);
        notifyListeners();
      }
    }
  }

  Future<void> loadProfile() async {
    final seq = ++_requestSeq;
    try {
      final userProf = await _userProfileDao.getUserProfile();
      if (seq != _requestSeq) return;
      _state = _state.copyWith(profile: userProf);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> saveProfile(UserProfile userProfile) async {
    final seq = ++_requestSeq;
    _state = _state.copyWith(isSaving: true);
    notifyListeners();
    try {
      await _userProfileDao.saveUserProfile(userProfile);
      if (seq == _requestSeq) _state = _state.copyWith(profile: userProfile);
    } finally {
      if (seq == _requestSeq) {
        _state = _state.copyWith(isSaving: false);
        notifyListeners();
      }
    }
  }

  Future<void> loadLocale() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString('app_locale_code');
      final loc = (code != null && code.isNotEmpty) ? Locale(code) : null;
      final changed = loc != _state.locale;
      _state = _state.copyWith(locale: loc);
      if (changed) notifyListeners();
      await _homeWidget.syncAllWidgetsWithLocale(loc ?? const Locale('es'));
    } catch (_) {}
  }

  Future<void> setLocale(Locale locale) async {
    _state = _state.copyWith(locale: locale);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('app_locale_code', locale.languageCode);
      await _homeWidget.syncAllWidgetsWithLocale(locale);
    } catch (_) {}
  }

  Future<void> saveStorageMode(StorageMode mode) async {
    _state = _state.copyWith(storageMode: mode);
    notifyListeners();
    await _secureStorage.setStorageMode(mode);
  }

  @override
  Future<void> saveApiKey(String key) async {
    final trimmed = key.trim();
    if (trimmed.isEmpty) {
      await _secureStorage.deleteGeminiApiKey();
      _state = _state.copyWith(geminiApiKey: null, availableGeminiModels: GeminiModelService.fallbackModels, isOnlineModels: false);
    } else {
      await _secureStorage.setGeminiApiKey(trimmed);
      _state = _state.copyWith(geminiApiKey: trimmed);
      await loadAvailableGeminiModels(forceRefresh: true);
    }
    notifyListeners();
  }

  @override
  Future<void> saveSelectedGeminiModel(String modelName) async {
    final trimmed = modelName.trim();
    if (trimmed.isEmpty) {
      await _secureStorage.deleteSelectedGeminiModel();
      _state = _state.copyWith(selectedGeminiModel: null);
    } else {
      await _secureStorage.setSelectedGeminiModel(trimmed);
      _state = _state.copyWith(selectedGeminiModel: trimmed);
    }
    notifyListeners();
  }

  Future<void> saveUsdaApiKey(String key) async {
    final trimmed = key.trim();
    if (trimmed.isEmpty) {
      await _secureStorage.deleteUsdaApiKey();
      _state = _state.copyWith(usdaApiKey: null);
    } else {
      await _secureStorage.setUsdaApiKey(trimmed);
      _state = _state.copyWith(usdaApiKey: trimmed);
    }
    notifyListeners();
  }

  Future<void> loadAvailableGeminiModels({bool forceRefresh = false}) async {
    final seq = ++_modelsRequestSeq;
    final key = _state.geminiApiKey?.trim();
    if (key == null || key.isEmpty) {
      _state = _state.copyWith(
        availableGeminiModels: GeminiModelService.fallbackModels, isOnlineModels: false,
        isLoadingModels: false, selectedGeminiModel: _state.selectedGeminiModel ?? GeminiModelService.fallbackModels.first.name,
      );
      notifyListeners();
      return;
    }
    _state = _state.copyWith(isLoadingModels: true);
    notifyListeners();
    try {
      final models = await _geminiModelService.fetchAvailableModels(key);
      if (seq != _modelsRequestSeq) return;
      _state = _state.copyWith(availableGeminiModels: models.isNotEmpty ? models : GeminiModelService.fallbackModels, isOnlineModels: models.isNotEmpty);
    } catch (_) {
      if (seq != _modelsRequestSeq) return;
      _state = _state.copyWith(availableGeminiModels: GeminiModelService.fallbackModels, isOnlineModels: false);
    } finally {
      if (seq == _modelsRequestSeq) {
        final eff = GeminiModelService.resolveEffectiveModel(availableModels: _state.availableGeminiModels, savedSelection: _state.selectedGeminiModel);
        final sel = (_state.selectedGeminiModel != null && _state.availableGeminiModels.any((m) => m.name == _state.selectedGeminiModel)) ? _state.selectedGeminiModel : eff;
        _state = _state.copyWith(isLoadingModels: false, selectedGeminiModel: sel);
        notifyListeners();
      }
    }
  }

  Future<void> refreshDailyGoals([DailyGoals? goals]) async {
    _state = _state.copyWith(dailyGoals: goals ?? await _secureStorage.getDailyGoals());
    notifyListeners();
  }

  Future<void> saveDailyGoals(DailyGoals goals) async {
    final seq = ++_requestSeq;
    await _secureStorage.setDailyGoals(goals);
    if (seq == _requestSeq) _state = _state.copyWith(dailyGoals: goals);
    try {
      final prof = (await _userProfileDao.getUserProfile()) ?? MetabolicCalculator.calculateProfile(
        age: 25, gender: 'male', height: 175, weight: 70, activityLevel: 'moderate', bodyGoal: 'maintenance',
      );
      final updated = prof.copyWith(targetCalories: goals.calories, targetProtein: goals.protein, targetCarbs: goals.carbs, targetFat: goals.fat, updatedAt: DateTime.now());
      final newPrompt = MetabolicCalculator.generateMasterPrompt(updated);
      final finalProfile = updated.copyWith(masterPrompt: newPrompt);
      await _userProfileDao.saveUserProfile(finalProfile);
      await _secureStorage.setMasterPrompt(newPrompt);
      if (seq == _requestSeq) _state = _state.copyWith(profile: finalProfile);
    } catch (_) {}
    if (seq == _requestSeq) notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async { _state = _state.copyWith(themeMode: mode); notifyListeners(); await _themeManager.setThemeMode(mode); }
  Future<void> toggleTheme() async { await _themeManager.toggleTheme(); _state = _state.copyWith(themeMode: _themeManager.themeMode); notifyListeners(); }

  Future<void> optimizeDatabase() => _runWithDbSync(() => _dbPort != null ? _dbPort.executeVacuum() : resolveService<DatabaseService>(() => DatabaseService.instance).executeVacuum());
  Future<String> exportBackup() async => _backup.exportToJsonString();
  Future<File> exportBackupToFile({String? customDirectoryPath}) => _backup.exportToJsonFile(customDirectoryPath: customDirectoryPath);
  Future<List<File>> listBackups({String? customDirectoryPath}) async => _backup.listAvailableBackups(customDirectoryPath: customDirectoryPath);
  Future<Map<String, int>> importBackup(String jsonContent) => _runWithDbSync(() => _backup.importFromJsonString(jsonContent));
  Future<Map<String, int>> importBackupFromFile(File file) => _runWithDbSync(() => _backup.importFromFile(file));

  Future<T> _runWithDbSync<T>(Future<T> Function() action) async {
    _state = _state.copyWith(isLoading: true);
    notifyListeners();
    try {
      final res = await action();
      _state = _state.copyWith(dbStats: await _dbStats());
      return res;
    } finally {
      _state = _state.copyWith(isLoading: false);
      notifyListeners();
    }
  }

  void notifyProfileUpdated() { loadProfile(); notifyListeners(); }
}
