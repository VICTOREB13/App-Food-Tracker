import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/models/nutritional_recommendation.dart';
import 'package:food_tracker/core/models/usda_food_item.dart';
import 'package:food_tracker/features/food_entry/models/food_search_suggestion.dart';
import 'package:food_tracker/features/food_entry/models/meal_template.dart';
import 'package:food_tracker/features/food_entry/services/food_search_coordinator.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';

void main() {
  group('FoodSearchCoordinator Parallel Local-First Tests', () {
    test('returns local pantry, template, embedded catalog, and recommendation dishes first', () async {
      final coordinator = FoodSearchCoordinator.custom(
        pantryLoader: (q) async => [
          PantryItem(name: 'Avena Proteica', servingSize: 50, calories: 200, protein: 12, carbs: 28, fat: 3),
        ],
        templateLoader: () async => [
          MealTemplate(name: 'Bowl de Avena', mealType: 'Desayuno', calories: 350, protein: 18, carbs: 45, fat: 8, items: const []),
        ],
        dishCatalogLoader: () => const [
          RecommendedDish(
            id: 'd1', name: 'Avena Nocturna', mealType: 'Desayuno', calories: 320, protein: 20, carbs: 40, fat: 7,
            description: 'Desc', ingredients: ['avena'], whyRecommended: 'Fit',
          ),
        ],
        embeddedCatalogLoader: (_) => const [
          FoodSearchSuggestion(name: 'Avena cocida', caloriesPer100g: 71, proteinPer100g: 2.5, carbsPer100g: 12, fatPer100g: 1.5, source: FoodSourceBadge.local),
        ],
        offLoader: (_) async => const [],
        usdaLoader: (_) async => const [],
        isOnline: () async => true,
      );

      final results = await coordinator.search('avena');
      final names = results.map((e) => e.name).toList();
      expect(names, containsAll(['Avena Proteica', 'Bowl de Avena', 'Avena cocida', 'Avena Nocturna']));
      // Pantry servingSize 50g -> normalized to per-100g (400 kcal)
      expect(results.first.caloriesPer100g, equals(400.0));
    });

    test('runs remote sources in parallel and caches repeated queries', () async {
      var offCalls = 0;
      var usdaCalls = 0;
      final offStarted = Completer<void>();
      final usdaStarted = Completer<void>();

      final coordinator = FoodSearchCoordinator.custom(
        pantryLoader: (_) async => const [],
        templateLoader: () async => const [],
        dishCatalogLoader: () => const [],
        embeddedCatalogLoader: (_) => const [],
        offLoader: (_) async {
          offCalls++;
          offStarted.complete();
          await usdaStarted.future;
          return [PantryItem(name: 'Salmón OFF', calories: 208, protein: 20, carbs: 0, fat: 13)];
        },
        usdaLoader: (_) async {
          usdaCalls++;
          usdaStarted.complete();
          await offStarted.future;
          return const [UsdaFoodItem(fdcId: 1, description: 'Salmon USDA', calories: 206, protein: 22, carbs: 0, fat: 12)];
        },
        isOnline: () async => true,
      );

      final first = await coordinator.search('salmon');
      expect(first.length, equals(2));
      expect(offCalls, equals(1));
      expect(usdaCalls, equals(1));

      final second = await coordinator.search('SALMON');
      expect(second.length, equals(2));
      expect(offCalls, equals(1));
      expect(usdaCalls, equals(1));
    });

    test('short-circuits remote calls when offline', () async {
      var remoteCalled = false;
      final coordinator = FoodSearchCoordinator.custom(
        pantryLoader: (_) async => [PantryItem(name: 'Pollo', calories: 165)],
        templateLoader: () async => const [],
        dishCatalogLoader: () => const [],
        embeddedCatalogLoader: (_) => const [],
        offLoader: (_) async {
          remoteCalled = true;
          return const [];
        },
        usdaLoader: (_) async {
          remoteCalled = true;
          return const [];
        },
        isOnline: () async => false,
      );

      final results = await coordinator.search('pollo');
      expect(results.single.name, equals('Pollo'));
      expect(remoteCalled, isFalse);
    });

    test('discards stale responses when a newer query supersedes an older request', () async {
      final slowOld = Completer<List<PantryItem>>();
      final coordinator = FoodSearchCoordinator.custom(
        pantryLoader: (_) async => const [],
        templateLoader: () async => const [],
        dishCatalogLoader: () => const [],
        embeddedCatalogLoader: (_) => const [],
        offLoader: (q) => q == 'arroz' ? slowOld.future : Future.value([PantryItem(name: 'Quinoa Fast', calories: 120)]),
        usdaLoader: (_) async => const [],
        isOnline: () async => true,
      );

      final oldFuture = coordinator.search('arroz');
      final newFuture = coordinator.search('quinoa');

      final newResult = await newFuture;
      slowOld.complete([PantryItem(name: 'Arroz Stale', calories: 130)]);
      final oldResult = await oldFuture;

      expect(newResult.single.name, equals('Quinoa Fast'));
      expect(oldResult, isEmpty);
    });
  });
}
