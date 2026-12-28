import 'package:food_tracker/core/models/models.dart';
import 'package:food_tracker/core/services/ai/diet_advisor_deterministic_builder.dart';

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
    final m = DietAdvisorDeterministicBuilder.analyzeMeals(
      meals,
      days,
      language: language,
    );
    final div = m.loggedDays > 0 ? m.loggedDays : (days > 0 ? days : 1);
    final avgMealsPerDay = m.mealCount / div;

    final freqStr = m.topFrequentDishes
        .take(8)
        .map((d) =>
            '${d.name} (${d.count}x, ~${d.avgCalories.round()} kcal, ${d.avgFat.toStringAsFixed(1)}g F)')
        .join('; ');
    final highFatStr = m.topFatDishes
        .take(5)
        .map((d) => '${d.name} (${d.avgFat.toStringAsFixed(1)}g)')
        .join(', ');
    final highSodiumStr = m.topSodiumDishes
        .take(5)
        .map((d) => '${d.name} (${d.avgSodium.round()}mg)')
        .join(', ');

    final typeLines = m.byType.entries
        .map((e) =>
            '  - ${e.key}: ${e.value.count}x (~${(e.value.cal / e.value.count).round()} kcal, '
            'P: ${(e.value.prot / e.value.count).toStringAsFixed(1)}g, '
            'F: ${(e.value.fat / e.value.count).toStringAsFixed(1)}g)')
        .join('\n');

    final splitLine = m.hasWeekdayAndWeekend
        ? (isEn
            ? '\nWeekday vs weekend avg: '
                'Weekdays ${m.weekdayAvgCal!.round()} kcal / ${m.weekdayAvgFat!.toStringAsFixed(1)}g fat vs '
                'Weekends ${m.weekendAvgCal!.round()} kcal / ${m.weekendAvgFat!.toStringAsFixed(1)}g fat.'
            : '\nPromedio entre semana vs fin de semana: '
                'Entre semana ${m.weekdayAvgCal!.round()} kcal / ${m.weekdayAvgFat!.toStringAsFixed(1)}g grasa vs '
                'Fin de semana ${m.weekendAvgCal!.round()} kcal / ${m.weekendAvgFat!.toStringAsFixed(1)}g grasa.')
        : '';

    final buf = StringBuffer();
    if (isEn) {
      buf.writeln('Logged days: ${m.loggedDays} of $days days (${m.mealCount} meals, ${avgMealsPerDay.toStringAsFixed(1)} meals/day).');
      buf.writeln('Daily averages:');
      buf.writeln('- Calories: ${m.avgCalories.round()} kcal (Target: ${profile?.targetCalories.round() ?? 'N/A'})${_formatPct(m.avgCalories, profile?.targetCalories)}');
      buf.writeln('- Protein: ${m.avgProtein.toStringAsFixed(1)} g (Target: ${profile?.targetProtein.round() ?? 'N/A'})${_formatPct(m.avgProtein, profile?.targetProtein)}');
      buf.writeln('- Carbs: ${m.avgCarbs.toStringAsFixed(1)} g (Target: ${profile?.targetCarbs.round() ?? 'N/A'})${_formatPct(m.avgCarbs, profile?.targetCarbs)}');
      buf.writeln('- Fat: ${m.avgFat.toStringAsFixed(1)} g (Target: ${profile?.targetFat.round() ?? 'N/A'})${_formatPct(m.avgFat, profile?.targetFat)}');
      buf.writeln('- Avg fiber: ${m.avgFiber.toStringAsFixed(1)} g/day');
      buf.writeln('- Avg sodium: ${m.avgSodium.round()} mg/day');
      buf.writeln('- Avg sugar: ${m.avgSugar.toStringAsFixed(1)} g/day');
      buf.writeln('Meal-type breakdown:\n$typeLines$splitLine');
      buf.writeln('Most frequent dishes: $freqStr.');
      if (highFatStr.isNotEmpty) buf.writeln('Highest-fat dishes (avg/serving): $highFatStr.');
      if (highSodiumStr.isNotEmpty) buf.writeln('Highest-sodium dishes (avg/serving): $highSodiumStr.');
    } else {
      buf.writeln('Días con registros: ${m.loggedDays} de $days días (${m.mealCount} comidas, ${avgMealsPerDay.toStringAsFixed(1)} comidas/día).');
      buf.writeln('Promedios diarios:');
      buf.writeln('- Calorías: ${m.avgCalories.round()} kcal (Meta: ${profile?.targetCalories.round() ?? 'N/A'})${_formatPct(m.avgCalories, profile?.targetCalories)}');
      buf.writeln('- Proteínas: ${m.avgProtein.toStringAsFixed(1)} g (Meta: ${profile?.targetProtein.round() ?? 'N/A'})${_formatPct(m.avgProtein, profile?.targetProtein)}');
      buf.writeln('- Carbohidratos: ${m.avgCarbs.toStringAsFixed(1)} g (Meta: ${profile?.targetCarbs.round() ?? 'N/A'})${_formatPct(m.avgCarbs, profile?.targetCarbs)}');
      buf.writeln('- Grasas: ${m.avgFat.toStringAsFixed(1)} g (Meta: ${profile?.targetFat.round() ?? 'N/A'})${_formatPct(m.avgFat, profile?.targetFat)}');
      buf.writeln('- Fibra promedio: ${m.avgFiber.toStringAsFixed(1)} g/día');
      buf.writeln('- Sodio promedio: ${m.avgSodium.round()} mg/día');
      buf.writeln('- Azúcar promedio: ${m.avgSugar.toStringAsFixed(1)} g/día');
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
