import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/features/biometrics_weight/models/weight_log.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/calorie_compliance_bento_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/macro_distribution_bento_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/weekly_digest_card.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/weight_line_chart_painter.dart';
import 'package:food_tracker/features/biometrics_weight/widgets/weight_trend_bento_card.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';

Widget _wrap320(Widget child, {ThemeMode themeMode = ThemeMode.light}) {
  return MaterialApp(
    theme: ThemeData.light(),
    darkTheme: ThemeData.dark(),
    themeMode: themeMode,
    themeAnimationDuration: Duration.zero,
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: child,
      ),
    ),
  );
}

void main() {
  void setViewport320(WidgetTester tester) {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('Slice C Metrics Fixes', () {
    testWidgets('MacroDistributionBentoCard uses 4/4/9 kcal split and fits 320 dp', (tester) async {
      setViewport320(tester);
      const goals = DailyGoals(calories: 2000, protein: 150, carbs: 200, fat: 65);
      // 50g P (200 kcal), 50g C (200 kcal), 50g F (450 kcal) => 850 kcal total
      // Split by kcal: 24% / 24% / 53% (raw grams would be 33% / 33% / 33%)
      final meals = [
        Meal(
          name: 'Macro Check',
          calories: 850,
          protein: 50,
          carbs: 50,
          fat: 50,
          date: DateTime(2026, 12, 1, 12),
        ),
      ];

      await tester.pumpWidget(
        _wrap320(MacroDistributionBentoCard(meals: meals, goals: goals)),
      );
      await tester.pumpAndSettle();

      expect(find.text('24% kcal'), findsNWidgets(2));
      expect(find.text('53% kcal'), findsOneWidget);
      expect(find.text('33% kcal'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('MacroDistributionBentoCard falls back to 0% when total kcal is zero', (tester) async {
      setViewport320(tester);
      const goals = DailyGoals(calories: 2000, protein: 150, carbs: 200, fat: 65);

      await tester.pumpWidget(
        _wrap320(const MacroDistributionBentoCard(meals: [], goals: goals)),
      );
      await tester.pumpAndSettle();

      expect(find.text('0% kcal'), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('WeeklyDigestCard uses activeDays divisor inside VeCard (light & dark)', (tester) async {
      setViewport320(tester);
      final now = DateTime.now();
      final todayNoon = DateTime(now.year, now.month, now.day, 12);
      const goals = DailyGoals(calories: 2000, protein: 150, carbs: 200, fat: 60);
      final meals = [
        Meal(
          name: 'Day 1',
          calories: 1800,
          protein: 120,
          carbs: 180,
          fat: 60,
          date: todayNoon,
        ),
        Meal(
          name: 'Day 2',
          calories: 2200,
          protein: 160,
          carbs: 220,
          fat: 70,
          date: todayNoon.subtract(const Duration(days: 1)),
        ),
      ];

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(
          _wrap320(WeeklyDigestCard(meals: meals, goals: goals), themeMode: mode),
        );
        await tester.pumpAndSettle();

        expect(find.byType(VeCard), findsOneWidget);
        expect(find.text('2 / 7 días con registro'), findsOneWidget);
        // 4000 / 2 active days = 2000 kcal (NOT 4000 / 7 = 571 kcal)
        expect(find.text('2000 kcal'), findsOneWidget);
        expect(find.text('571 kcal'), findsNothing);
        // Macro daily averages over 2 active days
        expect(find.text('140g/150g'), findsOneWidget);
        expect(find.text('200g/200g'), findsOneWidget);
        expect(find.text('65g/60g'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('WeightTrendBentoCard handles 100+ kg multi-logs at 320 dp with semantics', (tester) async {
      setViewport320(tester);
      final logs = [
        WeightLog(id: 'w1', weight: 108.4, date: DateTime(2026, 12, 1)),
        WeightLog(id: 'w2', weight: 105.2, date: DateTime(2026, 12, 8)),
        WeightLog(id: 'w3', weight: 102.6, date: DateTime(2026, 12, 15)),
      ];

      await tester.pumpWidget(_wrap320(WeightTrendBentoCard(logs: logs)));
      await tester.pumpAndSettle();

      expect(find.text('102.6'), findsOneWidget);
      expect(find.text('108.4 kg'), findsOneWidget);
      expect(find.text('-5.8 kg'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(WeightTrendBentoCard),
          matching: find.byType(Wrap),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(WeightTrendBentoCard),
          matching: find.byType(RepaintBoundary),
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is WeightLineChartPainter,
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('CalorieComplianceBentoCard fits half-width 320 dp row without overflow', (tester) async {
      setViewport320(tester);
      const goals = DailyGoals(calories: 2500, protein: 180, carbs: 260, fat: 75);
      final today = DateTime.now();
      final meals = [
        Meal(
          name: 'Large Total Part 1',
          calories: 6450,
          protein: 150,
          carbs: 450,
          fat: 225,
          date: today,
        ),
        Meal(
          name: 'Large Total Part 2',
          calories: 6000,
          protein: 150,
          carbs: 450,
          fat: 225,
          date: today,
        ),
      ];

      await tester.pumpWidget(
        _wrap320(
          Row(
            children: [
              Expanded(
                child: CalorieComplianceBentoCard(
                  meals: meals,
                  days: 30,
                  goals: goals,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(child: SizedBox()),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('12450'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(CalorieComplianceBentoCard),
          matching: find.byType(FittedBox),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('CalorieComplianceBentoCard renders passed custom DailyGoals target', (tester) async {
      setViewport320(tester);
      const customGoals = DailyGoals(calories: 1573, protein: 130, carbs: 165, fat: 44);
      final today = DateTime.now();
      final meals = [
        Meal(
          name: 'Lunch',
          calories: 1573,
          protein: 120,
          carbs: 160,
          fat: 45,
          date: today,
        ),
      ];

      await tester.pumpWidget(
        _wrap320(
          CalorieComplianceBentoCard(
            meals: meals,
            days: 30,
            goals: customGoals,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('1573 kcal'), findsOneWidget);
      expect(find.textContaining('2000 kcal'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
