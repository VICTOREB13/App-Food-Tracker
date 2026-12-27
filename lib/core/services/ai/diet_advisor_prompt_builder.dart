import 'package:food_tracker/core/models/models.dart';

/// Builds bilingual system instructions, enriched longitudinal history summaries,
/// and personalized user prompts (including `masterPrompt`) for `DietAdvisorService`.
class DietAdvisorPromptBuilder {
  DietAdvisorPromptBuilder._();

  static const String _systemPromptEs =
      'Eres un nutricionista clínico experto en análisis de patrones alimentarios cotidianos. '
      'Responde únicamente en JSON válido acorde al esquema solicitado.';

  static const String _systemPromptEn =
      'You are an expert clinical nutritionist analyzing everyday dietary patterns. '
      'Respond only in valid JSON matching the requested schema.';

  static String systemPrompt(String language) =>
      _isEn(language) ? _systemPromptEn : _systemPromptEs;

  static String openAiJsonReminder(String language) => _isEn(language)
      ? 'Return a JSON object with: days_analyzed (int), fat_insight, protein_insight, '
          'fiber_insight, sodium_insight, visual_hand_menu (array), suggested_swaps (array), '
          'general_summary. Write all narrative text in English.'
      : 'Devuelve un objeto JSON con: days_analyzed (int), fat_insight, protein_insight, '
          'fiber_insight, sodium_insight, visual_hand_menu (array), suggested_swaps (array), '
          'general_summary. Redacta todo el texto en español.';

  static bool _isEn(String language) => language.toLowerCase().startsWith('en');

  static String _formatPct(double actual, double? target) {
    if (target == null || target <= 0) return '';
    return ' (${((actual / target) * 100).round()}%)';
  }

  /// Summarizes averages, adherence, meal-type breakdown, weekday/weekend split,
  /// frequent dishes, and top fat/sodium drivers for longitudinal coaching.
  static String computeMetricsSummary(
    List<Meal> meals,
    int days,
    UserProfile? profile, {
    String language = 'es',
  }) {
    final isEn = _isEn(language);
    double totalCal = 0, totalProt = 0, totalCarbs = 0, totalFat = 0;
    double totalFiber = 0, totalSodium = 0, totalSugar = 0;
    final loggedDates = <String>{};
    final byType = <String, ({int count, double cal, double prot, double fat})>{};
    final dishes = <String, ({int count, double cal, double fat, double sodium})>{};
    final weekdayDates = <String>{};
    final weekendDates = <String>{};
    double weekdayCal = 0, weekdayFat = 0, weekendCal = 0, weekendFat = 0;

    for (final m in meals) {
      final dayKey = '${m.date.year.toString().padLeft(4, '0')}-'
          '${m.date.month.toString().padLeft(2, '0')}-'
          '${m.date.day.toString().padLeft(2, '0')}';
      loggedDates.add(dayKey);
      totalCal += m.calories;
      totalProt += m.protein;
      totalCarbs += m.carbs;
      totalFat += m.fat;
      totalFiber += m.fiber;
      totalSodium += m.sodium;
      totalSugar += m.sugar;

      final type = m.mealType.trim().isEmpty ? (isEn ? 'Other' : 'Otro') : m.mealType.trim();
      final prevType = byType[type] ?? (count: 0, cal: 0.0, prot: 0.0, fat: 0.0);
      byType[type] = (
        count: prevType.count + 1,
        cal: prevType.cal + m.calories,
        prot: prevType.prot + m.protein,
        fat: prevType.fat + m.fat,
      );

      final dishName = m.name.trim().isEmpty ? (isEn ? 'Unnamed meal' : 'Comida sin nombre') : m.name.trim();
      final prevDish = dishes[dishName] ?? (count: 0, cal: 0.0, fat: 0.0, sodium: 0.0);
      dishes[dishName] = (
        count: prevDish.count + 1,
        cal: prevDish.cal + m.calories,
        fat: prevDish.fat + m.fat,
        sodium: prevDish.sodium + m.sodium,
      );

      if (m.date.weekday >= DateTime.saturday) {
        weekendDates.add(dayKey);
        weekendCal += m.calories;
        weekendFat += m.fat;
      } else {
        weekdayDates.add(dayKey);
        weekdayCal += m.calories;
        weekdayFat += m.fat;
      }
    }

    final divisor = loggedDates.isNotEmpty ? loggedDates.length : days;
    final avgCal = totalCal / divisor;
    final avgProt = totalProt / divisor;
    final avgCarbs = totalCarbs / divisor;
    final avgFat = totalFat / divisor;
    final avgMealsPerDay = meals.length / divisor;

    final topDishes = dishes.entries.toList()..sort((a, b) => b.value.count.compareTo(a.value.count));
    final freqStr = topDishes
        .take(8)
        .map((e) =>
            '${e.key} (${e.value.count}x, ~${(e.value.cal / e.value.count).round()} kcal, ${(e.value.fat / e.value.count).toStringAsFixed(1)}g F)')
        .join('; ');

    final highFat = dishes.entries.where((e) => e.value.fat > 0).toList()
      ..sort((a, b) => (b.value.fat / b.value.count).compareTo(a.value.fat / a.value.count));
    final highFatStr = highFat
        .take(5)
        .map((e) => '${e.key} (${(e.value.fat / e.value.count).toStringAsFixed(1)}g)')
        .join(', ');

    final highSodium = dishes.entries.where((e) => e.value.sodium > 0).toList()
      ..sort((a, b) => (b.value.sodium / b.value.count).compareTo(a.value.sodium / a.value.count));
    final highSodiumStr = highSodium
        .take(5)
        .map((e) => '${e.key} (${(e.value.sodium / e.value.count).round()}mg)')
        .join(', ');

    final typeLines = byType.entries
        .map((e) =>
            '  - ${e.key}: ${e.value.count}x (~${(e.value.cal / e.value.count).round()} kcal, '
            'P: ${(e.value.prot / e.value.count).toStringAsFixed(1)}g, '
            'F: ${(e.value.fat / e.value.count).toStringAsFixed(1)}g)')
        .join('\n');

    final splitLine = (weekdayDates.isNotEmpty && weekendDates.isNotEmpty)
        ? (isEn
            ? '\nWeekday vs weekend avg: '
                'Weekdays ${(weekdayCal / weekdayDates.length).round()} kcal / ${(weekdayFat / weekdayDates.length).toStringAsFixed(1)}g fat vs '
                'Weekends ${(weekendCal / weekendDates.length).round()} kcal / ${(weekendFat / weekendDates.length).toStringAsFixed(1)}g fat.'
            : '\nPromedio entre semana vs fin de semana: '
                'Entre semana ${(weekdayCal / weekdayDates.length).round()} kcal / ${(weekdayFat / weekdayDates.length).toStringAsFixed(1)}g grasa vs '
                'Fin de semana ${(weekendCal / weekendDates.length).round()} kcal / ${(weekendFat / weekendDates.length).toStringAsFixed(1)}g grasa.')
        : '';

    final buf = StringBuffer();
    if (isEn) {
      buf.writeln('Logged days: ${loggedDates.length} of $days days (${meals.length} meals, ${avgMealsPerDay.toStringAsFixed(1)} meals/day).');
      buf.writeln('Daily averages:');
      buf.writeln('- Calories: ${avgCal.round()} kcal (Target: ${profile?.targetCalories.round() ?? 'N/A'})${_formatPct(avgCal, profile?.targetCalories)}');
      buf.writeln('- Protein: ${avgProt.toStringAsFixed(1)} g (Target: ${profile?.targetProtein.round() ?? 'N/A'})${_formatPct(avgProt, profile?.targetProtein)}');
      buf.writeln('- Carbs: ${avgCarbs.toStringAsFixed(1)} g (Target: ${profile?.targetCarbs.round() ?? 'N/A'})${_formatPct(avgCarbs, profile?.targetCarbs)}');
      buf.writeln('- Fat: ${avgFat.toStringAsFixed(1)} g (Target: ${profile?.targetFat.round() ?? 'N/A'})${_formatPct(avgFat, profile?.targetFat)}');
      buf.writeln('- Avg fiber: ${(totalFiber / divisor).toStringAsFixed(1)} g/day');
      buf.writeln('- Avg sodium: ${(totalSodium / divisor).round()} mg/day');
      buf.writeln('- Avg sugar: ${(totalSugar / divisor).toStringAsFixed(1)} g/day');
      buf.writeln('Meal-type breakdown:\n$typeLines$splitLine');
      buf.writeln('Most frequent dishes: $freqStr.');
      if (highFatStr.isNotEmpty) buf.writeln('Highest-fat dishes (avg/serving): $highFatStr.');
      if (highSodiumStr.isNotEmpty) buf.writeln('Highest-sodium dishes (avg/serving): $highSodiumStr.');
    } else {
      buf.writeln('Días con registros: ${loggedDates.length} de $days días (${meals.length} comidas, ${avgMealsPerDay.toStringAsFixed(1)} comidas/día).');
      buf.writeln('Promedios diarios:');
      buf.writeln('- Calorías: ${avgCal.round()} kcal (Meta: ${profile?.targetCalories.round() ?? 'N/A'})${_formatPct(avgCal, profile?.targetCalories)}');
      buf.writeln('- Proteínas: ${avgProt.toStringAsFixed(1)} g (Meta: ${profile?.targetProtein.round() ?? 'N/A'})${_formatPct(avgProt, profile?.targetProtein)}');
      buf.writeln('- Carbohidratos: ${avgCarbs.toStringAsFixed(1)} g (Meta: ${profile?.targetCarbs.round() ?? 'N/A'})${_formatPct(avgCarbs, profile?.targetCarbs)}');
      buf.writeln('- Grasas: ${avgFat.toStringAsFixed(1)} g (Meta: ${profile?.targetFat.round() ?? 'N/A'})${_formatPct(avgFat, profile?.targetFat)}');
      buf.writeln('- Fibra promedio: ${(totalFiber / divisor).toStringAsFixed(1)} g/día');
      buf.writeln('- Sodio promedio: ${(totalSodium / divisor).round()} mg/día');
      buf.writeln('- Azúcar promedio: ${(totalSugar / divisor).toStringAsFixed(1)} g/día');
      buf.writeln('Desglose por tipo de comida:\n$typeLines$splitLine');
      buf.writeln('Platos más frecuentes: $freqStr.');
      if (highFatStr.isNotEmpty) buf.writeln('Platos con más grasa (prom/porción): $highFatStr.');
      if (highSodiumStr.isNotEmpty) buf.writeln('Platos con más sodio (prom/porción): $highSodiumStr.');
    }
    return buf.toString();
  }

  static String buildAdvisorPrompt({
    required String metricsSummary,
    required int days,
    required UserProfile? profile,
    String? masterPrompt,
    String language = 'es',
  }) {
    final isEn = _isEn(language);
    final trimmedMaster = masterPrompt?.trim();
    final buf = StringBuffer();
    if (isEn) {
      buf.writeln('Analyze the diner nutrition history from the last $days days:\n');
      buf.writeln(metricsSummary);
      buf.writeln('Diner goal: ${profile?.bodyGoal ?? 'maintenance'}.');
      if (trimmedMaster != null && trimmedMaster.isNotEmpty) {
        buf.writeln('\n--- DINER CONTEXT & GOALS (MASTER PROMPT) ---');
        buf.writeln(trimmedMaster);
      }
      buf.writeln(
        '\nProvide diagnostics for fats, protein, fiber, and sodium, a visual hand menu '
        '(breakfast/lunch/dinner), practical local swaps, and a concise clinical summary. Write in English.',
      );
    } else {
      buf.writeln('Analiza el historial nutricional del comensal de los últimos $days días:\n');
      buf.writeln(metricsSummary);
      buf.writeln('Objetivo del comensal: ${profile?.bodyGoal ?? 'mantenimiento'}.');
      if (trimmedMaster != null && trimmedMaster.isNotEmpty) {
        buf.writeln('\n--- CONTEXTO Y METAS DEL COMENSAL (MASTER PROMPT) ---');
        buf.writeln(trimmedMaster);
      }
      buf.writeln(
        '\nGenera diagnósticos de grasas, proteína, fibra y sodio, menú visual por mano '
        '(desayuno/almuerzo/cena), sustituciones prácticas locales y un resumen clínico conciso. Responde en español.',
      );
    }
    return buf.toString();
  }
}
