import 'package:food_tracker/core/models/models.dart';

/// Aggregated dish statistics for deterministic diet analysis and prompt building.
class DishAggregate {
  final String name;
  final int count;
  final double totalCalories, totalProtein, totalFat, totalSodium, totalSugar;
  const DishAggregate({
    required this.name, required this.count, required this.totalCalories,
    required this.totalProtein, required this.totalFat, required this.totalSodium, required this.totalSugar,
  });
  double get avgCalories => count > 0 ? totalCalories / count : 0.0;
  double get avgProtein => count > 0 ? totalProtein / count : 0.0;
  double get avgFat => count > 0 ? totalFat / count : 0.0;
  double get avgSodium => count > 0 ? totalSodium / count : 0.0;
  double get avgSugar => count > 0 ? totalSugar / count : 0.0;
}

/// Single-pass longitudinal nutrition metrics computed locally in `<10 ms / 0 tokens`.
class DietAdvisorMetrics {
  final int daysWindow, loggedDays, mealCount;
  final double avgCalories, avgProtein, avgCarbs, avgFat, avgFiber, avgSodium, avgSugar;
  final double? weekdayAvgCal, weekdayAvgFat, weekdayAvgProtein, weekendAvgCal, weekendAvgFat, weekendAvgProtein;
  final Map<String, ({int count, double cal, double prot, double fat})> byType;
  final Map<String, List<DishAggregate>> frequentByType;
  final List<DishAggregate> topFrequentDishes, topFatDishes, topSodiumDishes;
  const DietAdvisorMetrics({
    required this.daysWindow, required this.loggedDays, required this.mealCount,
    required this.avgCalories, required this.avgProtein, required this.avgCarbs, required this.avgFat,
    required this.avgFiber, required this.avgSodium, required this.avgSugar,
    required this.weekdayAvgCal, required this.weekdayAvgFat, required this.weekdayAvgProtein,
    required this.weekendAvgCal, required this.weekendAvgFat, required this.weekendAvgProtein,
    required this.byType, required this.frequentByType,
    required this.topFrequentDishes, required this.topFatDishes, required this.topSodiumDishes,
  });
  bool get hasWeekdayAndWeekend => weekdayAvgCal != null && weekendAvgCal != null;
  double get fiberDeficitGrams => avgFiber < 25.0 ? 25.0 - avgFiber : 0.0;
}

/// Deterministic-first longitudinal diet analyzer (`<10 ms`, `0` API tokens).
class DietAdvisorDeterministicBuilder {
  DietAdvisorDeterministicBuilder._();

  static const double targetDailyFiber = 25.0;
  static const double maxDailySodiumMg = 2300.0;
  static const double maxDailySugarG = 36.0;

  static bool _isEn(String lang) => lang.toLowerCase().startsWith('en');

  static String _normalizeType(String raw, bool isEn) {
    final lower = raw.trim().toLowerCase();
    if (lower == 'desayuno' || lower == 'breakfast') return 'Desayuno';
    if (lower == 'almuerzo' || lower == 'lunch') return 'Almuerzo';
    if (lower == 'cena' || lower == 'dinner') return 'Cena';
    if (lower == 'snack' || lower == 'merienda') return 'Snack';
    return raw.trim().isEmpty ? (isEn ? 'Other' : 'Otro') : raw.trim();
  }

  /// Computes structured nutrition metrics from [meals] in a single pass.
  static DietAdvisorMetrics analyzeMeals(
    List<Meal> meals,
    int days, {
    String language = 'es',
  }) {
    final isEn = _isEn(language);
    double tCal = 0, tProt = 0, tCarbs = 0, tFat = 0;
    double tFiber = 0, tSodium = 0, tSugar = 0;
    final loggedDates = <String>{};
    final wkDates = <String>{}, weDates = <String>{};
    double wkCal = 0, wkFat = 0, wkProt = 0;
    double weCal = 0, weFat = 0, weProt = 0;

    final byType = <String, ({int count, double cal, double prot, double fat})>{};
    final dishes = <String, DishAggregate>{};
    final dishesByType = <String, Map<String, DishAggregate>>{};

    for (final m in meals) {
      final dayKey = '${m.date.year.toString().padLeft(4, '0')}-'
          '${m.date.month.toString().padLeft(2, '0')}-'
          '${m.date.day.toString().padLeft(2, '0')}';
      loggedDates.add(dayKey);
      tCal += m.calories;
      tProt += m.protein;
      tCarbs += m.carbs;
      tFat += m.fat;
      tFiber += m.fiber;
      tSodium += m.sodium;
      tSugar += m.sugar;

      final type = m.mealType.trim().isEmpty ? (isEn ? 'Other' : 'Otro') : m.mealType.trim();
      final normType = _normalizeType(m.mealType, isEn);
      final pt = byType[type] ?? (count: 0, cal: 0.0, prot: 0.0, fat: 0.0);
      byType[type] = (
        count: pt.count + 1,
        cal: pt.cal + m.calories,
        prot: pt.prot + m.protein,
        fat: pt.fat + m.fat,
      );

      final name = m.name.trim().isEmpty ? (isEn ? 'Unnamed meal' : 'Comida sin nombre') : m.name.trim();
      DishAggregate addTo(DishAggregate? prev) => DishAggregate(
            name: name,
            count: (prev?.count ?? 0) + 1,
            totalCalories: (prev?.totalCalories ?? 0.0) + m.calories,
            totalProtein: (prev?.totalProtein ?? 0.0) + m.protein,
            totalFat: (prev?.totalFat ?? 0.0) + m.fat,
            totalSodium: (prev?.totalSodium ?? 0.0) + m.sodium,
            totalSugar: (prev?.totalSugar ?? 0.0) + m.sugar,
          );
      dishes[name] = addTo(dishes[name]);
      final slotMap = dishesByType.putIfAbsent(normType, () => {});
      slotMap[name] = addTo(slotMap[name]);

      if (m.date.weekday >= DateTime.saturday) {
        weDates.add(dayKey);
        weCal += m.calories; weFat += m.fat; weProt += m.protein;
      } else {
        wkDates.add(dayKey);
        wkCal += m.calories; wkFat += m.fat; wkProt += m.protein;
      }
    }

    final div = loggedDates.isNotEmpty ? loggedDates.length : (days > 0 ? days : 1);
    final topFreq = dishes.values.toList()..sort((a, b) => b.count.compareTo(a.count));
    final topFat = dishes.values.where((d) => d.totalFat > 0).toList()
      ..sort((a, b) => b.avgFat.compareTo(a.avgFat));
    final topSodium = dishes.values.where((d) => d.totalSodium > 0).toList()
      ..sort((a, b) => b.avgSodium.compareTo(a.avgSodium));

    final freqByType = <String, List<DishAggregate>>{
      for (final entry in dishesByType.entries)
        entry.key: (entry.value.values.toList()
          ..sort((a, b) => b.count.compareTo(a.count))),
    };

    return DietAdvisorMetrics(
      daysWindow: days,
      loggedDays: loggedDates.length,
      mealCount: meals.length,
      avgCalories: tCal / div,
      avgProtein: tProt / div,
      avgCarbs: tCarbs / div,
      avgFat: tFat / div,
      avgFiber: tFiber / div,
      avgSodium: tSodium / div,
      avgSugar: tSugar / div,
      weekdayAvgCal: wkDates.isNotEmpty ? wkCal / wkDates.length : null,
      weekdayAvgFat: wkDates.isNotEmpty ? wkFat / wkDates.length : null,
      weekdayAvgProtein: wkDates.isNotEmpty ? wkProt / wkDates.length : null,
      weekendAvgCal: weDates.isNotEmpty ? weCal / weDates.length : null,
      weekendAvgFat: weDates.isNotEmpty ? weFat / weDates.length : null,
      weekendAvgProtein: weDates.isNotEmpty ? weProt / weDates.length : null,
      byType: byType,
      frequentByType: freqByType,
      topFrequentDishes: topFreq,
      topFatDishes: topFat,
      topSodiumDishes: topSodium,
    );
  }

  /// Generates a complete local [DietPatternInsight] in `<10 ms` with `0` API tokens.
  static DietPatternInsight buildLocalInsight({
    required List<Meal> meals,
    required int days,
    required UserProfile? profile,
    String language = 'es',
  }) {
    if (meals.isEmpty) return DietPatternInsight.fallback(days: days, language: language);
    final isEn = _isEn(language);
    final m = analyzeMeals(meals, days, language: language);

    final fatTarget = profile?.targetFat;
    final protTarget = profile?.targetProtein;
    final calTarget = profile?.targetCalories;

    final fatCulprit = m.topFatDishes.isNotEmpty
        ? '${m.topFatDishes.first.name} (${m.topFatDishes.first.avgFat.toStringAsFixed(1)}g)'
        : null;
    final fatInsight = isEn
        ? 'Avg ${m.avgFat.toStringAsFixed(1)}g/day${fatTarget != null && fatTarget > 0 ? ' (goal ${fatTarget.round()}g)' : ''}.'
            '${fatCulprit != null ? ' Top source: $fatCulprit.' : ''}'
        : 'Promedio ${m.avgFat.toStringAsFixed(1)}g/día${fatTarget != null && fatTarget > 0 ? ' (meta ${fatTarget.round()}g)' : ''}.'
            '${fatCulprit != null ? ' Mayor aporte: $fatCulprit.' : ''}';

    final protInsight = isEn
        ? 'Avg ${m.avgProtein.toStringAsFixed(1)}g/day${protTarget != null && protTarget > 0 ? ' (goal ${protTarget.round()}g)' : ''}. '
            'Aim for 1 palm of lean protein per main meal.'
        : 'Promedio ${m.avgProtein.toStringAsFixed(1)}g/día${protTarget != null && protTarget > 0 ? ' (meta ${protTarget.round()}g)' : ''}. '
            'Incluye 1 palma de proteína magra por comida principal.';

    final fiberDef = m.fiberDeficitGrams;
    final sugarNote = m.avgSugar > maxDailySugarG
        ? (isEn ? ' Sugar high (${m.avgSugar.toStringAsFixed(1)}g/day).' : ' Azúcar alta (${m.avgSugar.toStringAsFixed(1)}g/día).')
        : (isEn ? ' Sugar avg ${m.avgSugar.toStringAsFixed(1)}g/day.' : ' Azúcar prom. ${m.avgSugar.toStringAsFixed(1)}g/día.');
    final fiberInsight = isEn
        ? 'Avg ${m.avgFiber.toStringAsFixed(1)}g/day${fiberDef > 0 ? ' (-${fiberDef.toStringAsFixed(1)}g vs 25g goal)' : ' (meets 25g goal)'}.$sugarNote'
        : 'Promedio ${m.avgFiber.toStringAsFixed(1)}g/día${fiberDef > 0 ? ' (-${fiberDef.toStringAsFixed(1)}g vs meta 25g)' : ' (cumple meta 25g)'}.$sugarNote';

    final sodCulprit = m.topSodiumDishes.isNotEmpty
        ? '${m.topSodiumDishes.first.name} (${m.topSodiumDishes.first.avgSodium.round()}mg)'
        : null;
    final sodiumInsight = isEn
        ? 'Avg ${m.avgSodium.round()}mg/day vs ${maxDailySodiumMg.round()}mg limit.'
            '${sodCulprit != null ? ' Top source: $sodCulprit.' : ''}'
        : 'Promedio ${m.avgSodium.round()}mg/día vs límite ${maxDailySodiumMg.round()}mg.'
            '${sodCulprit != null ? ' Mayor aporte: $sodCulprit.' : ''}';

    final visualHandMenu = _buildHandMenu(m, isEn);
    final swaps = _buildSwaps(m, isEn);
    final wkSplit = m.hasWeekdayAndWeekend
        ? (isEn
            ? ' Weekdays ${m.weekdayAvgCal!.round()} kcal vs weekends ${m.weekendAvgCal!.round()} kcal.'
            : ' Entre semana ${m.weekdayAvgCal!.round()} kcal vs fin de semana ${m.weekendAvgCal!.round()} kcal.')
        : '';
    final generalSummary = isEn
        ? '${m.loggedDays} of $days days logged (${m.mealCount} meals), avg ${m.avgCalories.round()} kcal/day'
            '${calTarget != null && calTarget > 0 ? ' (goal ${calTarget.round()} kcal)' : ''}.$wkSplit'
        : '${m.loggedDays} de $days días registrados (${m.mealCount} comidas), prom. ${m.avgCalories.round()} kcal/día'
            '${calTarget != null && calTarget > 0 ? ' (meta ${calTarget.round()} kcal)' : ''}.$wkSplit';

    return DietPatternInsight(
      daysAnalyzed: days,
      fatInsight: fatInsight,
      proteinInsight: protInsight,
      fiberInsight: fiberInsight,
      sodiumInsight: sodiumInsight,
      visualHandMenu: visualHandMenu,
      suggestedSwaps: swaps,
      generalSummary: generalSummary,
      analyzedAt: DateTime.now(),
    );
  }

  static List<String> _buildHandMenu(DietAdvisorMetrics m, bool isEn) {
    String pick(String slot, String fallbackEs, String fallbackEn, String portionHint) {
      final list = m.frequentByType[slot];
      final label = isEn
          ? (slot == 'Desayuno' ? 'Breakfast' : slot == 'Almuerzo' ? 'Lunch' : 'Dinner')
          : slot;
      if (list != null && list.isNotEmpty) {
        return '$label: ${list.first.name} ($portionHint)';
      }
      return isEn ? fallbackEn : fallbackEs;
    }

    return [
      pick('Desayuno', 'Desayuno: 2 huevos (palma) + avena (puño) + 1/4 aguacate (pulgar)',
          'Breakfast: 2 eggs (palm) + oats (fist) + 1/4 avocado (thumb)',
          isEn ? '1 palm protein + 1 fist carb' : '1 palma proteína + 1 puño carbo'),
      pick('Almuerzo', 'Almuerzo: Pollo a la plancha (palma) + arroz (puño) + ensalada (2 manos)',
          'Lunch: Grilled chicken (palm) + rice (fist) + salad (2 hands)',
          isEn ? '1 palm + 1 fist + 2 cupped hands' : '1 palma + 1 puño + 2 manos'),
      pick('Cena', 'Cena: Pescado blanco (palma) + vegetales salteados (2 manos) + 1 cdta aceite (pulgar)',
          'Dinner: White fish (palm) + sautéed veggies (2 hands) + 1 tsp oil (thumb)',
          isEn ? '1 palm + 2 cupped hands + 1 thumb fat' : '1 palma + 2 manos + 1 pulgar grasa'),
    ];
  }

  static List<String> _buildSwaps(DietAdvisorMetrics m, bool isEn) {
    final swaps = <String>[];
    if (m.topFatDishes.isNotEmpty) {
      final dish = m.topFatDishes.first.name;
      swaps.add(isEn
          ? 'Trim frying oil or creamy sauces in "$dish" (save ~100 kcal).'
          : 'Reduce aceite o salsas en "$dish" (ahorras ~100 kcal).');
    }
    if (m.topSodiumDishes.isNotEmpty) {
      final dish = m.topSodiumDishes.first.name;
      swaps.add(isEn
          ? 'Season "$dish" with herbs and citrus instead of extra salt.'
          : 'Sazona "$dish" con hierbas y limón en lugar de sal extra.');
    }
    if (m.fiberDeficitGrams > 0) {
      swaps.add(isEn
          ? 'Add 1 fist of beans, oats, or leafy greens to close the ${m.fiberDeficitGrams.toStringAsFixed(0)}g fiber gap.'
          : 'Suma 1 puño de legumbres, avena o vegetales para cubrir ${m.fiberDeficitGrams.toStringAsFixed(0)}g de fibra.');
    }
    if (m.avgSugar > maxDailySugarG) {
      swaps.add(isEn
          ? 'Swap sugary drinks or desserts for whole fresh fruit.'
          : 'Cambia bebidas o postres azucarados por fruta entera.');
    }
    if (swaps.isEmpty) {
      swaps.add(isEn
          ? 'Keep steady protein and vegetable portions across meals.'
          : 'Mantén porciones estables de proteína y vegetales en cada comida.');
    }
    return swaps;
  }
}
