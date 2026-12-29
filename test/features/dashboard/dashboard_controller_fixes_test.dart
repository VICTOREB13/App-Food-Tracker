import 'dart:async';
import 'dart:io';
import 'dart:ui' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/ports/app_widget_sync_port.dart';
import 'package:food_tracker/core/ports/secure_storage_port.dart';
import 'package:food_tracker/features/dashboard/dashboard.controller.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';

class _StubDashboardDb extends Fake implements IDatabaseService {
  final Map<String, Completer<List<Meal>>> pendingByDay = {};
  List<Meal> defaultMeals = [];
  bool throwOnGetMeals = false;
  final List<String> deletedIds = [];

  String _key(DateTime d) => '${d.year}-${d.month}-${d.day}';

  @override
  Future<List<Meal>> getMealsForDay(DateTime day) {
    if (throwOnGetMeals) return Future.error(StateError('db down'));
    final pending = pendingByDay[_key(day)];
    if (pending != null) return pending.future;
    return Future.value(defaultMeals);
  }

  @override
  Future<List<String>> getDistinctMealDates() async => const [];

  @override
  Future<int> deleteMeal(String id) async {
    deletedIds.add(id);
    return 1;
  }
}

class _StubGoalsStorage extends Fake implements ISecureStoragePort {
  DailyGoals goals = const DailyGoals(calories: 1000, protein: 80, carbs: 100, fat: 30);
  bool shouldThrow = false;

  @override
  Future<DailyGoals> getDailyGoals() async {
    if (shouldThrow) throw StateError('keystore unavailable');
    return goals;
  }
}

class _SpyWidgetSync extends Fake implements IAppWidgetSyncPort {
  bool localeSaved = false;
  int? lastCaloriesLeft, lastProteinLeft, lastCarbsLeft, lastFatLeft;
  bool widgetsUpdated = false;

  @override
  Future<void> saveLocaleStrings([Locale? locale]) async => localeSaved = true;

  @override
  Future<void> saveSummaryData({
    required int caloriesConsumed, required int caloriesTarget, required int caloriesLeft,
    required int proteinConsumed, required int proteinLeft,
    required int carbsConsumed, required int carbsLeft,
    required int fatConsumed, required int fatLeft,
    int streakCount = 0,
  }) async {
    lastCaloriesLeft = caloriesLeft;
    lastProteinLeft = proteinLeft;
    lastCarbsLeft = carbsLeft;
    lastFatLeft = fatLeft;
  }

  @override
  Future<void> updateWidgets() async => widgetsUpdated = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DashboardController hardening fixes', () {
    test('steps across DST dates with calendar arithmetic', () async {
      final db = _StubDashboardDb();
      final ctrl = DashboardController(
        databaseService: db,
        secureStoragePort: _StubGoalsStorage(),
        appWidgetSyncPort: _SpyWidgetSync(),
        initialDate: DateTime(2026, 3, 8),
      );
      addTearDown(ctrl.dispose);

      await ctrl.goToNextDay();
      expect(ctrl.selectedDate, equals(DateTime(2026, 3, 9)));
      await ctrl.goToPreviousDay();
      expect(ctrl.selectedDate, equals(DateTime(2026, 3, 8)));
    });

    test('drops stale out-of-order loadMeals completion and preserves meals on error', () async {
      final db = _StubDashboardDb();
      final day1 = DateTime(2026, 12, 26);
      final day2 = DateTime(2026, 12, 27);
      final c1 = Completer<List<Meal>>();
      final c2 = Completer<List<Meal>>();
      db.pendingByDay['2026-12-26'] = c1;
      db.pendingByDay['2026-12-27'] = c2;

      final ctrl = DashboardController(
        databaseService: db,
        secureStoragePort: _StubGoalsStorage(),
        appWidgetSyncPort: _SpyWidgetSync(),
        initialDate: DateTime(2026, 12, 25),
      );
      addTearDown(ctrl.dispose);

      final f1 = ctrl.setSelectedDate(day1);
      final f2 = ctrl.setSelectedDate(day2);
      c2.complete([Meal(id: 'fresh', name: 'Fresh', date: day2, calories: 700)]);
      await f2;
      c1.complete([Meal(id: 'stale', name: 'Stale', date: day1, calories: 100)]);
      await f1;

      expect(ctrl.meals.map((m) => m.id), equals(['fresh']));
      expect(ctrl.hasError, isFalse);

      db.throwOnGetMeals = true;
      await ctrl.loadMeals();
      expect(ctrl.meals.map((m) => m.id), equals(['fresh']));
      expect(ctrl.hasError, isTrue);
      expect(ctrl.errorMessage, contains('db down'));
    });

    test('refreshGoals catch recalculates nutrition and widgets clamp negative remaining to zero', () async {
      final today = DateTime.now();
      final db = _StubDashboardDb()
        ..defaultMeals = [
          Meal(id: 'big', name: 'Banquete', date: today, calories: 2500, protein: 200, carbs: 300, fat: 90),
        ];
      final storage = _StubGoalsStorage();
      final widgetSync = _SpyWidgetSync();
      final ctrl = DashboardController(
        databaseService: db,
        secureStoragePort: storage,
        appWidgetSyncPort: widgetSync,
        initialDate: DateTime(today.year, today.month, today.day),
      );
      addTearDown(ctrl.dispose);

      await ctrl.init();
      expect(ctrl.budget.targetCalories, equals(1000.0));
      expect(widgetSync.localeSaved, isTrue);
      expect(widgetSync.lastCaloriesLeft, equals(0));
      expect(widgetSync.lastProteinLeft, equals(0));
      expect(widgetSync.lastCarbsLeft, equals(0));
      expect(widgetSync.lastFatLeft, equals(0));
      expect(widgetSync.widgetsUpdated, isTrue);

      storage.shouldThrow = true;
      await ctrl.refreshGoals();
      expect(ctrl.dailyGoals.calories, equals(const DailyGoals().calories));
      expect(ctrl.budget.targetCalories, equals(const DailyGoals().calories));
    });

    test('deleteMeal removes attached image files best-effort', () async {
      final tempDir = await Directory.systemTemp.createTemp('dash_del_test_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final primary = File('${tempDir.path}/m.jpg')..writeAsBytesSync([9, 8]);
      final db = _StubDashboardDb();
      final ctrl = DashboardController(
        databaseService: db,
        secureStoragePort: _StubGoalsStorage(),
        appWidgetSyncPort: _SpyWidgetSync(),
      );
      addTearDown(ctrl.dispose);

      await ctrl.deleteMeal(
        Meal(id: 'm1', name: 'Soup', date: DateTime(2026, 12, 27), imagePath: primary.path),
      );
      expect(db.deletedIds, equals(['m1']));
      expect(await primary.exists(), isFalse);
    });

    test('loadDashboardData batches updates into a single notifyListeners call', () async {
      final today = DateTime.now();
      final db = _StubDashboardDb()
        ..defaultMeals = [
          Meal(id: 'm1', name: 'Avena', date: today, calories: 350, protein: 12, carbs: 60, fat: 7),
        ];
      final ctrl = DashboardController(
        databaseService: db,
        secureStoragePort: _StubGoalsStorage(),
        appWidgetSyncPort: _SpyWidgetSync(),
        initialDate: DateTime(today.year, today.month, today.day),
      );
      addTearDown(ctrl.dispose);

      var notifications = 0;
      ctrl.addListener(() => notifications++);

      await ctrl.loadDashboardData();
      expect(notifications, equals(1));
      expect(ctrl.meals, hasLength(1));
      expect(ctrl.budget.consumedCalories, equals(350.0));
      expect(ctrl.isLoading, isFalse);
    });

    test('boundary validation and invariant: empty day yields zeroed consumed budget', () async {
      final db = _StubDashboardDb()..defaultMeals = const [];
      final ctrl = DashboardController(
        databaseService: db,
        secureStoragePort: _StubGoalsStorage(),
        appWidgetSyncPort: _SpyWidgetSync(),
        initialDate: DateTime(2026, 12, 27),
      );
      addTearDown(ctrl.dispose);

      await ctrl.loadDashboardData();
      final boundary = ctrl.meals;
      final invariant = ctrl.budget.consumedCalories;
      expect(boundary, isEmpty);
      expect(invariant, equals(0.0));
      expect(ctrl.budget.remainingCalories, equals(1000.0));
    });
  });
}
