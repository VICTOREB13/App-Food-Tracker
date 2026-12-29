import 'package:alchemist/alchemist.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/dashboard/widgets/daily_calorie_summary_card.dart';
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
  const card = DailyCalorieSummaryCard(
    currentCalories: 1120,
    currentProtein: 92,
    currentCarbs: 110,
    currentFat: 34,
    goals: DailyGoals(calories: 1600, protein: 130, carbs: 160, fat: 52),
  );

  group('DailyCalorieSummaryCard Golden Tests', () {
    goldenTest(
      'renders cleanly in light and dark themes at 320dp and 360dp',
      fileName: 'daily_calorie_summary_card',
      builder: () => GoldenTestGroup(
        scenarioConstraints: const BoxConstraints(maxWidth: 384),
        children: [
          GoldenTestScenario(name: 'light 360', child: _wrap(theme: AppTheme.lightTheme, child: const SizedBox(width: 360, child: card))),
          GoldenTestScenario(name: 'dark 360', child: _wrap(theme: AppTheme.darkTheme, child: const SizedBox(width: 360, child: card))),
          GoldenTestScenario(name: 'light 320', child: _wrap(theme: AppTheme.lightTheme, child: const SizedBox(width: 320, child: card))),
          GoldenTestScenario(name: 'dark 320', child: _wrap(theme: AppTheme.darkTheme, child: const SizedBox(width: 320, child: card))),
        ],
      ),
    );
  });
}
