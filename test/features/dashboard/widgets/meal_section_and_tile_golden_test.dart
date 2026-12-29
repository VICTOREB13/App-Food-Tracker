import 'package:alchemist/alchemist.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/domain/meal.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/dashboard/widgets/meal_section_card.dart';
import 'package:food_tracker/features/dashboard/widgets/meal_tile_card.dart';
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
  final date = DateTime(2026, 12, 29, 8, 30);
  final meal = Meal(
    id: 'm-1',
    name: 'Scrambled Eggs & Avocado',
    mealType: 'Desayuno',
    date: date,
    calories: 430,
    protein: 24,
    carbs: 28,
    fat: 25,
  );

  group('MealSectionCard and MealTileCard Golden Tests', () {
    goldenTest(
      'renders section and tile in light and dark themes',
      fileName: 'meal_section_and_tile',
      builder: () => GoldenTestGroup(
        scenarioConstraints: const BoxConstraints(maxWidth: 384),
        children: [
          GoldenTestScenario(name: 'light section 360', child: _wrap(theme: AppTheme.lightTheme, child: SizedBox(width: 360, child: MealSectionCard(mealType: 'Desayuno', meals: [meal], onMealTap: (_) {}, onAddMeal: () {})))),
          GoldenTestScenario(name: 'dark section 360', child: _wrap(theme: AppTheme.darkTheme, child: SizedBox(width: 360, child: MealSectionCard(mealType: 'Desayuno', meals: [meal], onMealTap: (_) {}, onAddMeal: () {})))),
          GoldenTestScenario(name: 'light tile 320', child: _wrap(theme: AppTheme.lightTheme, child: SizedBox(width: 320, child: MealTileCard(meal: meal, onTap: () {})))),
          GoldenTestScenario(name: 'dark empty 320', child: _wrap(theme: AppTheme.darkTheme, child: SizedBox(width: 320, child: MealSectionCard(mealType: 'Snack', meals: const [], onMealTap: (_) {}, onAddMeal: () {})))),
        ],
      ),
    );
  });
}
