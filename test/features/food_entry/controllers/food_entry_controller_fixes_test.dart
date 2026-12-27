import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/core/interfaces/image_processing_service_interface.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/ports/secure_storage_port.dart';
import 'package:food_tracker/features/food_entry/food_entry.controller.dart';
import 'package:food_tracker/features/food_entry/meal_controller.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';

class _RaceMealDao extends Fake implements IMealDao {
  final Map<String, Completer<List<Meal>>> pendingByDay = {};
  final List<String> deletedIds = [];

  String _key(DateTime d) => '${d.year}-${d.month}-${d.day}';

  @override
  Future<List<Meal>> getMealsForDay(DateTime day) {
    final completer = pendingByDay[_key(day)];
    if (completer != null) return completer.future;
    return Future.value(const []);
  }

  @override
  Future<int> deleteMeal(String id) async {
    deletedIds.add(id);
    return 1;
  }

  @override
  Future<List<String>> getDistinctMealDates() async => const [];
}

class _StubStoragePort extends Fake implements ISecureStoragePort {
  @override
  Future<DailyGoals> getDailyGoals() async => const DailyGoals(calories: 2500, protein: 180, carbs: 250, fat: 70);
}

class _NoopDb extends Fake implements IDatabaseService {
  @override
  Future<List<String>> getDistinctMealDates() async => const [];
}

class _NoopImageService extends Fake implements IImageProcessingService {
  @override
  Future<void> deleteMealImage(String? filePath) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FoodEntryController DST, race & cleanup fixes', () {
    test('steps across DST boundaries using calendar day arithmetic', () async {
      final dao = _RaceMealDao();
      final ctrl = FoodEntryController(mealDao: dao, secureStoragePort: _StubStoragePort());
      addTearDown(ctrl.dispose);

      await ctrl.setSelectedDate(DateTime(2026, 3, 8));
      await ctrl.goToNextDay();
      expect(ctrl.selectedDate, equals(DateTime(2026, 3, 9)));

      await ctrl.setSelectedDate(DateTime(2026, 11, 1));
      await ctrl.goToNextDay();
      expect(ctrl.selectedDate, equals(DateTime(2026, 11, 2)));
      await ctrl.goToPreviousDay();
      expect(ctrl.selectedDate, equals(DateTime(2026, 11, 1)));
    });

    test('drops stale out-of-order loadMeals completion on rapid date switch', () async {
      final dao = _RaceMealDao();
      final day1 = DateTime(2026, 12, 26);
      final day2 = DateTime(2026, 12, 27);
      final c1 = Completer<List<Meal>>();
      final c2 = Completer<List<Meal>>();
      dao.pendingByDay['2026-12-26'] = c1;
      dao.pendingByDay['2026-12-27'] = c2;

      final ctrl = FoodEntryController(mealDao: dao, secureStoragePort: _StubStoragePort());
      addTearDown(ctrl.dispose);

      final f1 = ctrl.setSelectedDate(day1);
      final f2 = ctrl.setSelectedDate(day2);

      c2.complete([Meal(id: 'm-day2', name: 'Dinner 2', date: day2, calories: 600)]);
      await f2;
      c1.complete([Meal(id: 'm-day1', name: 'Stale 1', date: day1, calories: 300)]);
      await f1;

      expect(ctrl.meals.map((m) => m.id), equals(['m-day2']));
      expect(ctrl.totalCalories, equals(600.0));
    });

    test('deleteMeal removes meal image files from disk best-effort', () async {
      final tempDir = await Directory.systemTemp.createTemp('fe_del_test_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final primary = File('${tempDir.path}/p.jpg')..writeAsBytesSync([1, 2]);
      final extra = File('${tempDir.path}/e.jpg')..writeAsBytesSync([3, 4]);
      final dao = _RaceMealDao();
      final ctrl = FoodEntryController(mealDao: dao, secureStoragePort: _StubStoragePort());
      addTearDown(ctrl.dispose);

      final meal = Meal(
        id: 'del-1',
        name: 'Tacos',
        date: DateTime(2026, 12, 27),
        imagePath: primary.path,
        extraImagePaths: [extra.path],
      );
      await ctrl.deleteMeal(meal);

      expect(dao.deletedIds, equals(['del-1']));
      expect(await primary.exists(), isFalse);
      expect(await extra.exists(), isFalse);
    });
  });

  group('MealController lifecycle fixes', () {
    test('dispose detaches listener from FoodEntryController', () async {
      final dao = _RaceMealDao();
      final foodEntry = FoodEntryController(mealDao: dao, secureStoragePort: _StubStoragePort());
      addTearDown(foodEntry.dispose);

      final mealCtrl = MealController(
        databaseService: _NoopDb(),
        imageProcessingService: _NoopImageService(),
        foodEntryController: foodEntry,
      );
      var notifications = 0;
      mealCtrl.addListener(() => notifications++);

      await foodEntry.setSelectedDate(DateTime(2026, 12, 25));
      expect(notifications, greaterThan(0));
      final beforeDispose = notifications;

      mealCtrl.dispose();
      await foodEntry.setSelectedDate(DateTime(2026, 12, 26));
      expect(notifications, equals(beforeDispose));
    });
  });
}
