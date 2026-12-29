import 'package:alchemist/alchemist.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/domain/meal.dart';
import 'package:food_tracker/core/domain/weight_log.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/macro_distribution_bento_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/weight_trend_bento_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap({required ThemeData theme, required Widget child}) {
  return Localizations(
    locale: const Locale('en'),
    delegates: AppLocalizations.localizationsDelegates,
    child: Theme(
      data: theme,
      child: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: ColoredBox(
          color: theme.scaffoldBackgroundColor,
          child: Padding(padding: const EdgeInsets.all(12), child: child),
        ),
      ),
    ),
  );
}

void main() {
  final base = DateTime(2026, 12, 22);
  final logs = [
    WeightLog(id: 'w1', date: base, weight: 80.4),
    WeightLog(id: 'w2', date: base.add(const Duration(days: 2)), weight: 80.0),
    WeightLog(id: 'w3', date: base.add(const Duration(days: 4)), weight: 79.6),
    WeightLog(id: 'w4', date: base.add(const Duration(days: 6)), weight: 79.2),
  ];
  final meals = [
    Meal(id: 'm1', name: 'Chicken Bowl', mealType: 'Almuerzo', date: base, calories: 720, protein: 58, carbs: 70, fat: 22),
    Meal(id: 'm2', name: 'Salmon Dinner', mealType: 'Cena', date: base, calories: 640, protein: 46, carbs: 42, fat: 30),
  ];
  const goals = DailyGoals(calories: 1600, protein: 130, carbs: 160, fat: 52);

  group('WeightTrendBentoCard and MacroDistributionBentoCard Golden Tests', () {
    goldenTest(
      'renders weight trend and macro distribution in light and dark themes',
      fileName: 'weight_and_macro_bento',
      builder: () => GoldenTestGroup(
        scenarioConstraints: const BoxConstraints(maxWidth: 384),
        children: [
          GoldenTestScenario(name: 'light weight', child: _wrap(theme: AppTheme.lightTheme, child: SizedBox(width: 360, child: WeightTrendBentoCard(logs: logs)))),
          GoldenTestScenario(name: 'dark weight', child: _wrap(theme: AppTheme.darkTheme, child: SizedBox(width: 360, child: WeightTrendBentoCard(logs: logs)))),
          GoldenTestScenario(name: 'light macros', child: _wrap(theme: AppTheme.lightTheme, child: SizedBox(width: 360, child: MacroDistributionBentoCard(meals: meals, goals: goals)))),
          GoldenTestScenario(name: 'dark macros', child: _wrap(theme: AppTheme.darkTheme, child: SizedBox(width: 360, child: MacroDistributionBentoCard(meals: meals, goals: goals)))),
        ],
      ),
    );
  });
}
