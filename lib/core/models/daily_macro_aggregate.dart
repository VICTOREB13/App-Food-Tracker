/// Immutable daily nutritional aggregate computed directly in SQLite.
class DailyMacroAggregate {
  final String dateKey;
  final int mealCount;
  final double calories;
  final double protein;
  final double carbs;
  final double fat;
  final double fiber;
  final double sodium;
  final double sugar;

  const DailyMacroAggregate({
    required this.dateKey,
    required this.mealCount,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    this.fiber = 0.0,
    this.sodium = 0.0,
    this.sugar = 0.0,
  });

  static double _toDouble(dynamic value) {
    if (value is num) {
      final result = value.toDouble();
      return result.isFinite ? result : 0.0;
    }
    final parsed = double.tryParse(value?.toString() ?? '');
    return (parsed != null && parsed.isFinite) ? parsed : 0.0;
  }

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  factory DailyMacroAggregate.fromSqliteMap(Map<String, dynamic> map) {
    return DailyMacroAggregate(
      dateKey: map['date_key']?.toString() ?? '',
      mealCount: _toInt(map['meal_count']),
      calories: _toDouble(map['calories']),
      protein: _toDouble(map['protein']),
      carbs: _toDouble(map['carbs']),
      fat: _toDouble(map['fat']),
      fiber: _toDouble(map['fiber']),
      sodium: _toDouble(map['sodium']),
      sugar: _toDouble(map['sugar']),
    );
  }

  Map<String, dynamic> toMap() => {
        'date_key': dateKey,
        'meal_count': mealCount,
        'calories': calories,
        'protein': protein,
        'carbs': carbs,
        'fat': fat,
        'fiber': fiber,
        'sodium': sodium,
        'sugar': sugar,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyMacroAggregate &&
          runtimeType == other.runtimeType &&
          dateKey == other.dateKey &&
          mealCount == other.mealCount &&
          calories == other.calories &&
          protein == other.protein &&
          carbs == other.carbs &&
          fat == other.fat &&
          fiber == other.fiber &&
          sodium == other.sodium &&
          sugar == other.sugar;

  @override
  int get hashCode => Object.hash(
        dateKey,
        mealCount,
        calories,
        protein,
        carbs,
        fat,
        fiber,
        sodium,
        sugar,
      );

  @override
  String toString() =>
      'DailyMacroAggregate(dateKey: $dateKey, meals: $mealCount, kcal: $calories, '
      'P: $protein, C: $carbs, F: $fat)';
}
