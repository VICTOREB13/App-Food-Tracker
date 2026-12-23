import 'package:flutter/foundation.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';

/// Immutable advisory result comparing reported calories against Atwater 4-4-9 macros.
@immutable
class AtwaterCheckResult {
  final String itemName;
  final double reportedCalories;
  final double expectedCalories;
  final double deltaCalories;
  final double deltaRatio;
  final bool isFlagged;

  const AtwaterCheckResult({
    required this.itemName,
    required this.reportedCalories,
    required this.expectedCalories,
    required this.deltaCalories,
    required this.deltaRatio,
    required this.isFlagged,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AtwaterCheckResult &&
          runtimeType == other.runtimeType &&
          itemName == other.itemName &&
          reportedCalories == other.reportedCalories &&
          expectedCalories == other.expectedCalories &&
          deltaCalories == other.deltaCalories &&
          deltaRatio == other.deltaRatio &&
          isFlagged == other.isFlagged;

  @override
  int get hashCode => Object.hash(
        itemName,
        reportedCalories,
        expectedCalories,
        deltaCalories,
        deltaRatio,
        isFlagged,
      );

  @override
  String toString() =>
      'AtwaterCheckResult($itemName: reported=${reportedCalories.toStringAsFixed(1)}, '
      'expected=${expectedCalories.toStringAsFixed(1)}, '
      'delta=${deltaCalories.toStringAsFixed(1)}, '
      'ratio=${deltaRatio.toStringAsFixed(2)}, flagged=$isFlagged)';
}

/// Aggregate advisory summary across a list of [FoodItem] entries.
@immutable
class AtwaterSummary {
  final List<AtwaterCheckResult> flaggedItems;
  final double totalReported;
  final double totalExpected;

  const AtwaterSummary({
    required this.flaggedItems,
    required this.totalReported,
    required this.totalExpected,
  });

  bool get hasWarnings => flaggedItems.isNotEmpty;
}

/// Pure, advisory-only Atwater 4-4-9 calorie consistency validator.
///
/// Accounts for fiber (~2 kcal/g), sugar alcohols, alcohol, and label rounding
/// via conservative default tolerances. Never mutates or rejects saved meals.
class AtwaterValidator {
  AtwaterValidator._();

  static const double proteinKcalPerGram = 4.0;
  static const double carbsKcalPerGram = 4.0;
  static const double fatKcalPerGram = 9.0;

  /// Items where both reported and expected calories fall below this value are skipped.
  static const double defaultMinCaloriesThreshold = 30.0;

  /// Relative divergence threshold (20%) allowing fiber/alcohol/rounding variance.
  static const double defaultMaxDeltaRatio = 0.20;

  /// Minimum absolute calorie gap required before flagging an item.
  static const double defaultMinDeltaCalories = 25.0;

  static double _sanitize(double value) =>
      (value.isFinite && value > 0.0) ? value : 0.0;

  /// Computes expected kilocalories from macros using Atwater factors (4-4-9).
  static double expectedCaloriesFor(FoodItem item) {
    final protein = _sanitize(item.protein);
    final carbs = _sanitize(item.carbs);
    final fat = _sanitize(item.fat);
    return (protein * proteinKcalPerGram) +
        (carbs * carbsKcalPerGram) +
        (fat * fatKcalPerGram);
  }

  /// Evaluates a single [FoodItem] without mutating it.
  static AtwaterCheckResult validateItem(
    FoodItem item, {
    double minCaloriesThreshold = defaultMinCaloriesThreshold,
    double maxDeltaRatio = defaultMaxDeltaRatio,
    double minDeltaCalories = defaultMinDeltaCalories,
  }) {
    final reported = _sanitize(item.calories);
    final expected = expectedCaloriesFor(item);
    final delta = reported - expected;
    final absDelta = delta.abs();

    final ratio = expected > 0.0
        ? absDelta / expected
        : (reported > 0.0 ? 1.0 : 0.0);

    final isTiny = reported < minCaloriesThreshold &&
        expected < minCaloriesThreshold;
    final isFlagged =
        !isTiny && ratio > maxDeltaRatio && absDelta > minDeltaCalories;

    return AtwaterCheckResult(
      itemName: item.name,
      reportedCalories: reported,
      expectedCalories: expected,
      deltaCalories: delta,
      deltaRatio: ratio,
      isFlagged: isFlagged,
    );
  }

  /// Returns only flagged items from [items].
  static List<AtwaterCheckResult> validateItems(
    List<FoodItem> items, {
    double minCaloriesThreshold = defaultMinCaloriesThreshold,
    double maxDeltaRatio = defaultMaxDeltaRatio,
    double minDeltaCalories = defaultMinDeltaCalories,
  }) {
    return items
        .map((item) => validateItem(
              item,
              minCaloriesThreshold: minCaloriesThreshold,
              maxDeltaRatio: maxDeltaRatio,
              minDeltaCalories: minDeltaCalories,
            ))
        .where((result) => result.isFlagged)
        .toList(growable: false);
  }

  /// Returns a complete advisory summary including totals and flagged entries.
  static AtwaterSummary summarize(
    List<FoodItem> items, {
    double minCaloriesThreshold = defaultMinCaloriesThreshold,
    double maxDeltaRatio = defaultMaxDeltaRatio,
    double minDeltaCalories = defaultMinDeltaCalories,
  }) {
    final flagged = <AtwaterCheckResult>[];
    var totalReported = 0.0;
    var totalExpected = 0.0;

    for (final item in items) {
      final result = validateItem(
        item,
        minCaloriesThreshold: minCaloriesThreshold,
        maxDeltaRatio: maxDeltaRatio,
        minDeltaCalories: minDeltaCalories,
      );
      totalReported += result.reportedCalories;
      totalExpected += result.expectedCalories;
      if (result.isFlagged) flagged.add(result);
    }

    return AtwaterSummary(
      flaggedItems: List.unmodifiable(flagged),
      totalReported: totalReported,
      totalExpected: totalExpected,
    );
  }

  static bool hasWarnings(
    List<FoodItem> items, {
    double minCaloriesThreshold = defaultMinCaloriesThreshold,
    double maxDeltaRatio = defaultMaxDeltaRatio,
    double minDeltaCalories = defaultMinDeltaCalories,
  }) =>
      validateItems(
        items,
        minCaloriesThreshold: minCaloriesThreshold,
        maxDeltaRatio: maxDeltaRatio,
        minDeltaCalories: minDeltaCalories,
      ).isNotEmpty;

  static double totalReported(List<FoodItem> items) =>
      items.fold(0.0, (sum, item) => sum + _sanitize(item.calories));

  static double totalExpected(List<FoodItem> items) =>
      items.fold(0.0, (sum, item) => sum + expectedCaloriesFor(item));
}
