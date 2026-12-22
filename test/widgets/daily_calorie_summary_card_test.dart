import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/dashboard/dashboard.model.dart';
import 'package:food_tracker/features/dashboard/widgets/daily_calorie_summary_card.dart';
import 'package:food_tracker/features/dashboard/widgets/stacked_macro_bar.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

void main() {
  const goals = DailyGoals(
    calories: 2000,
    protein: 150,
    carbs: 200,
    fat: 65,
  );

  Widget wrapCard({
    required double currentCalories,
    required double currentProtein,
    required double currentCarbs,
    required double currentFat,
    Locale locale = const Locale('es'),
  }) {
    return MaterialApp(
      theme: AppTheme.darkTheme,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: DailyCalorieSummaryCard(
          currentCalories: currentCalories,
          currentProtein: currentProtein,
          currentCarbs: currentCarbs,
          currentFat: currentFat,
          goals: goals,
        ),
      ),
    );
  }

  testWidgets('DailyCalorieSummaryCard muestra calorias y macros correctamente',
      (tester) async {
    await tester.pumpWidget(
      wrapCard(
        currentCalories: 1450,
        currentProtein: 110,
        currentCarbs: 160,
        currentFat: 45,
      ),
    );

    expect(find.text('RESUMEN DEL DÍA'), findsOneWidget);
    expect(find.text('1450'), findsOneWidget);
    expect(find.text('/ 2000 kcal'), findsOneWidget);
    expect(find.text('550 restantes'), findsOneWidget);
    expect(find.text('Proteína'), findsOneWidget);
    expect(find.text('Carbohidratos'), findsOneWidget);
    expect(find.text('Grasa'), findsOneWidget);
    expect(find.byType(StackedMacroBar), findsOneWidget);
    expect(find.text('P 30%'), findsOneWidget);
    expect(find.text('C 43%'), findsOneWidget);
    expect(find.text('G 27%'), findsOneWidget);
  });

  testWidgets('DailyCalorieSummaryCard maneja estado vacio sin errores',
      (tester) async {
    await tester.pumpWidget(
      wrapCard(
        currentCalories: 0,
        currentProtein: 0,
        currentCarbs: 0,
        currentFat: 0,
        locale: const Locale('es'),
      ),
    );

    expect(find.text('0%'), findsNWidgets(5));
    expect(find.text('P 0%'), findsOneWidget);
    expect(find.text('C 0%'), findsOneWidget);
    expect(find.text('G 0%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DailyCalorieSummaryCard muestra exceso cuando supera la meta',
      (tester) async {
    await tester.pumpWidget(
      wrapCard(
        currentCalories: 2450,
        currentProtein: 180,
        currentCarbs: 260,
        currentFat: 80,
        locale: const Locale('es'),
      ),
    );

    expect(find.text('2450'), findsOneWidget);
    expect(find.text('100%'), findsNWidgets(5));
    expect(find.text('+450 exceso'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DailyCalorieSummaryCard no desborda en viewport 320dp',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      wrapCard(
        currentCalories: 1450,
        currentProtein: 110,
        currentCarbs: 160,
        currentFat: 45,
        locale: const Locale('es'),
      ),
    );

    expect(find.byType(StackedMacroBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('MacroBreakdown.distribution retorna MacroDistribution exacta', () {
    const breakdown = MacroBreakdown(
      protein: 100,
      carbs: 200,
      fat: 50,
      proteinTarget: 150,
      carbsTarget: 250,
      fatTarget: 70,
    );

    final dist = breakdown.distribution;
    expect(dist.protein, 100);
    expect(dist.carbs, 200);
    expect(dist.fat, 50);
    expect(dist.proteinCalories, 400);
    expect(dist.carbsCalories, 800);
    expect(dist.fatCalories, 450);
    expect(dist.totalCalories, 1650);
  });
}
