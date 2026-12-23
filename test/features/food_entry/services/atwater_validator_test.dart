import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/services/atwater_validator.dart';

void main() {
  group('AtwaterValidator Unit Tests', () {
    test('boundary: skips tiny and zero-calorie items without NaN or div-by-zero', () {
      final zeroItem = FoodItem(name: 'Agua', calories: 0, protein: 0, carbs: 0, fat: 0);
      final zeroCheck = AtwaterValidator.validateItem(zeroItem);
      expect(zeroCheck.expectedCalories, equals(0.0));
      expect(zeroCheck.deltaCalories, equals(0.0));
      expect(zeroCheck.deltaRatio, equals(0.0));
      expect(zeroCheck.isFlagged, isFalse);

      final tinyItem = FoodItem(name: 'Limón', calories: 28, protein: 0, carbs: 1, fat: 0);
      final tinyCheck = AtwaterValidator.validateItem(tinyItem);
      expect(tinyCheck.isFlagged, isFalse);
    });

    test('boundary: handles zero expected calories with high reported calories safely', () {
      final alcoholLike = FoodItem(name: 'Destilado', calories: 120, protein: 0, carbs: 0, fat: 0);
      final check = AtwaterValidator.validateItem(alcoholLike);
      expect(check.expectedCalories, equals(0.0));
      expect(check.deltaCalories, equals(120.0));
      expect(check.deltaRatio, equals(1.0));
      expect(check.deltaRatio.isFinite, isTrue);
      expect(check.isFlagged, isTrue);
    });

    test('happy path: exact 4-4-9 match and fiber/rounding tolerance are not flagged', () {
      final exact = FoodItem(
        name: 'Pechuga de pollo',
        calories: 165, // 30*4 + 0*4 + 5*9 = 165
        protein: 30,
        carbs: 0,
        fat: 5,
      );
      final exactCheck = AtwaterValidator.validateItem(exact);
      expect(exactCheck.expectedCalories, equals(165.0));
      expect(exactCheck.deltaCalories, equals(0.0));
      expect(exactCheck.isFlagged, isFalse);

      // Expected = 40*4 = 160; reported = 185 (delta = 25, ratio = 0.156) -> NOT flagged
      final smallDelta = FoodItem(name: 'Arroz', calories: 185, protein: 0, carbs: 40, fat: 0);
      expect(AtwaterValidator.validateItem(smallDelta).isFlagged, isFalse);

      // Expected = 200; reported = 225 (delta = 25 exact, not > 25) -> NOT flagged
      final borderDelta = FoodItem(name: 'Avena', calories: 225, protein: 10, carbs: 40, fat: 0);
      expect(AtwaterValidator.validateItem(borderDelta).isFlagged, isFalse);

      // High-calorie meal with 18% variance (>25 kcal but <=20%) -> NOT flagged
      final highCalVariance = FoodItem(name: 'Plato grande', calories: 590, protein: 25, carbs: 50, fat: 22.22);
      expect(AtwaterValidator.validateItem(highCalVariance).isFlagged, isFalse);
    });

    test('invariants: flags over- and under-reported items and never mutates source FoodItem', () {
      final overReported = FoodItem(
        name: 'Salsa casera',
        calories: 250,
        protein: 2,
        carbs: 8,
        fat: 5, // expected = 8 + 32 + 45 = 85
      );
      final underReported = FoodItem(
        name: 'Nueces',
        calories: 80,
        protein: 5,
        carbs: 4,
        fat: 18, // expected = 20 + 16 + 162 = 198
      );
      final valid = FoodItem(
        name: 'Huevo',
        calories: 74,
        protein: 6,
        carbs: 1,
        fat: 5, // expected = 24 + 4 + 45 = 73
      );

      final items = [overReported, underReported, valid];
      final flagged = AtwaterValidator.validateItems(items);
      expect(flagged.length, equals(2));
      expect(flagged.map((e) => e.itemName), equals(['Salsa casera', 'Nueces']));

      final summary = AtwaterValidator.summarize(items);
      expect(summary.hasWarnings, isTrue);
      expect(summary.totalReported, equals(404.0));
      expect(summary.totalExpected, equals(356.0));
      expect(AtwaterValidator.hasWarnings([valid]), isFalse);
      expect(AtwaterValidator.totalReported(items), equals(404.0));
      expect(AtwaterValidator.totalExpected(items), equals(356.0));

      // Advisory only: original FoodItem remains untouched
      expect(overReported.calories, equals(250.0));
      expect(underReported.calories, equals(80.0));
    });

    test('supports custom tolerances and handles negative/NaN values safely', () {
      final item = FoodItem(name: 'Test', calories: 150, protein: 10, carbs: 10, fat: 5); // expected 125
      expect(AtwaterValidator.validateItem(item).isFlagged, isFalse);
      expect(
        AtwaterValidator.validateItem(item, maxDeltaRatio: 0.15, minDeltaCalories: 20).isFlagged,
        isTrue,
      );

      final nanItem = FoodItem(name: 'Corrupt', calories: double.nan, protein: -5, carbs: 0, fat: 0);
      final check = AtwaterValidator.validateItem(nanItem);
      expect(check.reportedCalories, equals(0.0));
      expect(check.expectedCalories, equals(0.0));
      expect(check.isFlagged, isFalse);
    });
  });
}
