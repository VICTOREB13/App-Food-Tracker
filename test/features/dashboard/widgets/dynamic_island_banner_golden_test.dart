import 'package:alchemist/alchemist.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/models/analysis_task.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/dashboard/widgets/analysis/dynamic_island_banner.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

Widget _scenarioWrap({required ThemeData theme, required Widget child}) {
  return Localizations(
    locale: const Locale('en'),
    delegates: AppLocalizations.localizationsDelegates,
    child: Theme(
      data: theme,
      child: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: ColoredBox(
          color: theme.scaffoldBackgroundColor,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: child,
          ),
        ),
      ),
    ),
  );
}

AnalysisTask _completedTask() {
  final date = DateTime(2026, 12, 29, 12, 30);
  return AnalysisTask(
    id: 'golden-done',
    mealType: 'Almuerzo',
    date: date,
    createdAt: date,
    updatedAt: date,
    status: AnalysisStatus.completed,
    progress: 1.0,
    resultMeal: Meal(
      id: 'm-golden',
      name: 'Grilled Salmon Bowl',
      mealType: 'Almuerzo',
      date: date,
      calories: 620,
      protein: 44,
      carbs: 52,
      fat: 24,
      items: [
        FoodItem(
          id: 'i-1',
          name: 'Salmon',
          estimatedGrams: 180,
          calories: 370,
          protein: 36,
          carbs: 0,
          fat: 24,
        ),
        FoodItem(
          id: 'i-2',
          name: 'Rice',
          estimatedGrams: 180,
          calories: 250,
          protein: 8,
          carbs: 52,
          fat: 0,
        ),
      ],
    ),
  );
}

AnalysisTask _pendingTask() {
  final date = DateTime(2026, 12, 29, 12, 30);
  return AnalysisTask(
    id: 'golden-pending',
    mealType: 'Almuerzo',
    date: date,
    createdAt: date,
    updatedAt: date,
    status: AnalysisStatus.processing,
    progress: 0.64,
    stage: 'Estimating macros...',
  );
}

Widget _banner(AnalysisTask task) => DynamicIslandBanner(
      task: task,
      stageMessage: 'Estimating macros...',
      onRetry: () {},
      onManualEdit: () {},
      onOpenMeal: () {},
      onDismiss: () {},
      onConfirmAnalyze: () {},
    );

void main() {
  group('DynamicIslandBanner Golden Tests', () {
    goldenTest(
      'renders pending and completed states across light and dark themes',
      fileName: 'dynamic_island_banner',
      builder: () => GoldenTestGroup(
        scenarioConstraints: const BoxConstraints(maxWidth: 420),
        children: [
          GoldenTestScenario(
            name: 'light pending',
            child: _scenarioWrap(
              theme: AppTheme.lightTheme,
              child: _banner(_pendingTask()),
            ),
          ),
          GoldenTestScenario(
            name: 'light completed',
            child: _scenarioWrap(
              theme: AppTheme.lightTheme,
              child: _banner(_completedTask()),
            ),
          ),
          GoldenTestScenario(
            name: 'dark pending',
            child: _scenarioWrap(
              theme: AppTheme.darkTheme,
              child: _banner(_pendingTask()),
            ),
          ),
          GoldenTestScenario(
            name: 'dark completed',
            child: _scenarioWrap(
              theme: AppTheme.darkTheme,
              child: _banner(_completedTask()),
            ),
          ),
        ],
      ),
    );
  });
}
