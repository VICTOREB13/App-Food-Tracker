import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/adapters/encrypted_storage_adapter.dart';
import 'package:food_tracker/core/adapters/home_widget_sync_adapter.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/core/interfaces/image_processing_service_interface.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/ports/app_widget_sync_port.dart';
import 'package:food_tracker/core/ports/database_port.dart';
import 'package:food_tracker/core/ports/secure_storage_port.dart';
import 'package:food_tracker/core/services/platform/home_widget_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/core/utils/streak_calculator.dart';
import 'package:food_tracker/features/biometrics_weight/biometrics_weight.dart';
import 'package:food_tracker/features/fasting_tracker/fasting_tracker.dart';
import 'package:food_tracker/core/domain/meal.dart';
import 'package:food_tracker/core/services/media/image_processing_service.dart';
import 'dashboard.model.dart';

/// State management controller for the primary Dashboard view.
/// Coordinates meal timeline, caloric balance, macronutrient targets,
/// and integrations across biometrics and fasting slices.
class DashboardController extends ChangeNotifier {
  static DashboardController instance = DashboardController();

  @visibleForTesting
  static void setMockInstance(DashboardController mock) => instance = mock;

  @visibleForTesting
  static void resetInstance() => instance = DashboardController();

  final IDatabaseService _db;
  final IDatabasePort? _dbPort;
  final ISecureStoragePort _secureStorage;
  final IAppWidgetSyncPort _widgetSync;
  final IImageProcessingService? _imageServiceOverride;
  final BiometricsWeightController _biometrics;
  final FastingTrackerController _fasting;

  DashboardState _state;
  int _mealsRequestId = 0;
  String? _errorMessage;

  DashboardController({
    IDatabaseService? databaseService,
    IDatabasePort? databasePort,
    ISecureStoragePort? secureStoragePort,
    IAppWidgetSyncPort? appWidgetSyncPort,
    IImageProcessingService? imageProcessingService,
    BiometricsWeightController? biometricsController,
    FastingTrackerController? fastingController,
    DateTime? initialDate,
  })  : _db = databaseService ?? resolveService<IDatabaseService>(() => DatabaseService.instance),
        _dbPort = databasePort ?? (getIt.isRegistered<IDatabasePort>() ? getIt<IDatabasePort>() : null),
        _secureStorage = secureStoragePort ??
            resolveService<ISecureStoragePort>(
              () => EncryptedStorageAdapter(service: resolveService<SecureStorageService>(() => SecureStorageService.instance)),
            ),
        _widgetSync = appWidgetSyncPort ??
            resolveService<IAppWidgetSyncPort>(
              () => HomeWidgetSyncAdapter(service: resolveService<HomeWidgetService>(() => HomeWidgetService.instance)),
            ),
        _imageServiceOverride = imageProcessingService,
        _biometrics = biometricsController ?? resolveService<BiometricsWeightController>(() => BiometricsWeightController.instance),
        _fasting = fastingController ?? resolveService<FastingTrackerController>(() => FastingTrackerController.instance),
        _state = initialDate != null
            ? DashboardState(selectedDate: initialDate)
            : DashboardState.initial;

  DashboardState get state => _state;
  DateTime get selectedDate => _state.selectedDate;
  DailyCaloricBudget get budget => _state.budget;
  MacroBreakdown get macros => _state.macros;
  List<Meal> get meals => _state.meals;
  int get streakDays => _state.streakDays;
  int get currentStreak => _state.streakDays;
  double? get currentWeight => _state.currentWeight;
  bool get isLoading => _state.isLoading;
  String? get errorMessage => _errorMessage;
  bool get hasError => _errorMessage != null;
  DailyGoals get dailyGoals => _state.goals;
  double get totalCalories => _state.budget.consumedCalories;
  IDatabasePort? get dbPort => _dbPort;
  double get totalProtein => _state.macros.protein;
  double get totalCarbs => _state.macros.carbs;
  double get totalFat => _state.macros.fat;
  double get calorieProgress => _state.budget.progressRatio;
  double get proteinProgress => _state.macros.proteinProgress;
  double get carbsProgress => _state.macros.carbsProgress;
  double get fatProgress => _state.macros.fatProgress;
  Map<String, List<Meal>> get mealsByType => _state.mealsByType;
  FastingTrackerController get fastingController => _fasting;
  BiometricsWeightController get biometricsController => _biometrics;

  Future<void> init() => _loadAll();

  Future<void> loadDashboardData() => _loadAll();

  Future<void> _loadAll() async {
    await refreshGoals(syncWidgets: false, notify: false);
    await Future.wait([
      loadMeals(refreshStreakAfter: false, syncWidgets: false, notify: false),
      refreshStreak(notify: false),
      refreshWeight(notify: false),
    ]);
    notifyListeners();
    await _syncNativeWidgets();
  }

  Future<void> refreshGoals({bool syncWidgets = true, bool notify = true}) async {
    try {
      final goals = await _secureStorage.getDailyGoals();
      _state = _state.copyWith(goals: goals);
      _recalculateNutrition();
    } catch (_) {
      _state = _state.copyWith(goals: const DailyGoals());
      _recalculateNutrition();
    }
    if (notify) notifyListeners();
    if (syncWidgets) await _syncNativeWidgets();
  }

  Future<void> setSelectedDate(DateTime date) async {
    final normalized = DateTime(date.year, date.month, date.day);
    if (_state.selectedDate == normalized) return;
    _state = _state.copyWith(selectedDate: normalized);
    notifyListeners();
    await loadMeals();
  }

  Future<void> goToPreviousDay() => setSelectedDate(
        DateTime(_state.selectedDate.year, _state.selectedDate.month, _state.selectedDate.day - 1),
      );

  Future<void> goToNextDay() => setSelectedDate(
        DateTime(_state.selectedDate.year, _state.selectedDate.month, _state.selectedDate.day + 1),
      );

  Future<void> goToToday() => setSelectedDate(DateTime.now());

  Future<void> loadMeals({
    bool refreshStreakAfter = true,
    bool syncWidgets = true,
    bool notify = true,
  }) async {
    final requestId = ++_mealsRequestId;
    _state = _state.copyWith(isLoading: true);
    if (notify) notifyListeners();
    try {
      final fetchedMeals = await _db.getMealsForDay(_state.selectedDate);
      if (requestId != _mealsRequestId) return;
      _errorMessage = null;
      _state = _state.copyWith(meals: fetchedMeals);
      _recalculateNutrition();
      if (refreshStreakAfter) await refreshStreak(notify: notify);
    } catch (e) {
      if (requestId != _mealsRequestId) return;
      _errorMessage = e.toString();
      debugPrint('DashboardController: error loading meals ($e)');
    } finally {
      if (requestId == _mealsRequestId) {
        _state = _state.copyWith(isLoading: false);
        if (notify) notifyListeners();
        if (syncWidgets) await _syncNativeWidgets();
      }
    }
  }

  void _recalculateNutrition() {
    double cal = 0.0, p = 0.0, c = 0.0, f = 0.0;
    for (final m in _state.meals) {
      cal += m.calories;
      p += m.protein;
      c += m.carbs;
      f += m.fat;
    }
    final budget = DailyCaloricBudget(
      consumedCalories: cal,
      targetCalories: _state.goals.calories,
    );
    final macros = MacroBreakdown(
      protein: p,
      carbs: c,
      fat: f,
      proteinTarget: _state.goals.protein,
      carbsTarget: _state.goals.carbs,
      fatTarget: _state.goals.fat,
    );
    _state = _state.copyWith(budget: budget, macros: macros);
  }

  Future<void> refreshStreak({bool notify = true}) async {
    try {
      final dates = await _db.getDistinctMealDates();
      final streak = StreakCalculator.calculateStreakFromDates(dates);
      _state = _state.copyWith(streakDays: streak);
    } catch (_) {
      _state = _state.copyWith(streakDays: 0);
    }
    if (notify) notifyListeners();
  }

  Future<void> refreshWeight({bool notify = true}) async {
    try {
      final weight = _biometrics.latestWeightLog?.weight ?? _biometrics.currentWeight;
      _state = _state.copyWith(currentWeight: weight);
    } catch (_) {
      _state = _state.copyWith(currentWeight: null);
    }
    if (notify) notifyListeners();
  }

  Future<void> saveMeal(Meal meal) async {
    await _db.upsertMeal(meal);
    await loadMeals();
  }

  Future<void> addMeal(Meal meal) => saveMeal(meal);

  Future<void> deleteMeal(Meal meal) async {
    await _db.deleteMeal(meal.id);
    final imageService = _imageServiceOverride ??
        resolveService<IImageProcessingService>(() => ImageProcessingService.instance);
    for (final path in meal.allImagePaths) {
      await imageService.deleteMealImage(path);
    }
    await loadMeals();
  }

  Future<void> logWater({
    required String mealName,
    required String notes,
  }) async {
    final waterMeal = Meal(
      name: mealName,
      mealType: 'Snack',
      date: _state.selectedDate,
      calories: 0,
      protein: 0,
      carbs: 0,
      fat: 0,
      notes: notes,
    );
    await saveMeal(waterMeal);
  }

  Future<void> _syncNativeWidgets() async {
    try {
      final now = DateTime.now();
      final isToday = _state.isToday;
      final todayMeals = isToday ? _state.meals : await _db.getMealsForDay(now);
      double cal = 0, p = 0, c = 0, f = 0;
      for (final m in todayMeals) {
        cal += m.calories;
        p += m.protein;
        c += m.carbs;
        f += m.fat;
      }
      try {
        await _widgetSync.saveLocaleStrings();
      } catch (_) {}
      await _widgetSync.saveSummaryData(
        caloriesConsumed: cal.round(),
        caloriesTarget: _state.goals.calories.round(),
        caloriesLeft: math.max(0, (_state.goals.calories - cal).round()),
        proteinConsumed: p.round(),
        proteinLeft: math.max(0, (_state.goals.protein - p).round()),
        carbsConsumed: c.round(),
        carbsLeft: math.max(0, (_state.goals.carbs - c).round()),
        fatConsumed: f.round(),
        fatLeft: math.max(0, (_state.goals.fat - f).round()),
        streakCount: _state.streakDays,
      );
      await _widgetSync.updateWidgets();
    } catch (_) {}
  }
}
