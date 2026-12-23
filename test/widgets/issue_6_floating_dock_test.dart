import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/models/models.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_floating_bottom_dock.dart';
import 'package:food_tracker/features/dashboard/widgets/dashboard_fab_menu.dart';
import 'package:food_tracker/features/dashboard/widgets/recommendations/recommendation_diagnostic_card.dart';
import 'package:food_tracker/features/dashboard/widgets/recommendations/recommendation_dish_card.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/widgets/food_items_list_card.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_nutrition_notice_banner.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

void main() {
  Widget wrapApp({
    required Widget child,
    ThemeData? theme,
    Locale locale = const Locale('es'),
    bool disableAnimations = true,
  }) {
    return MaterialApp(
      theme: theme ?? AppTheme.lightTheme,
      themeAnimationDuration: Duration.zero,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(320, 740),
          disableAnimations: disableAnimations,
        ),
        child: Scaffold(body: child),
      ),
    );
  }

  void setViewport(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  const sampleReport = NutritionalAnalysisReport(
    daysAnalyzed: 7,
    mealsLogged: 5,
    averageDailyCalories: 1900,
    averageDailyProtein: 130,
    averageDailyCarbs: 210,
    averageDailyFat: 55,
    targetCalories: 2000,
    targetProtein: 140,
    targetCarbs: 220,
    targetFat: 60,
    fatDiagnosis: 'Balanced fat intake.',
    proteinDiagnosis: 'Adequate protein.',
    carbsDiagnosis: 'Balanced carbs.',
    calorieDiagnosis: 'Calories in range.',
    fatReductionSwaps: [
      FoodSwapSuggestion(
        originalFood: 'Oil',
        substituteFood: 'Spray',
        rationale: 'Lower fat',
        fatSavedGrams: 10,
      ),
    ],
    proteinIncreaseSuggestions: [],
    suggestedPlates: [],
  );

  group('Issue #6 VeFloatingBottomDock & i18n Sweep', () {
    testWidgets('VeFloatingBottomDock renders 4 tabs at 320dp in light & dark with >=48dp targets & semantics', (tester) async {
      setViewport(tester, const Size(320, 740));
      final handle = tester.ensureSemantics();
      try {
        for (final isDark in [false, true]) {
          for (final locale in const [Locale('es'), Locale('en')]) {
            final labels = locale.languageCode == 'en'
                ? const ['Today', 'Metrics', 'Pantry', 'Settings']
                : const ['Hoy', 'Métricas', 'Despensa', 'Ajustes'];

            await tester.pumpWidget(
              wrapApp(
                theme: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
                locale: locale,
                child: Stack(
                  children: [
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 0,
                      child: VeFloatingBottomDock(
                        currentIndex: 2,
                        onSelectTab: (_) {},
                      ),
                    ),
                  ],
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            for (var i = 0; i < labels.length; i++) {
              expect(find.text(labels[i]), findsOneWidget);
              final size = tester.getSize(find.byKey(ValueKey('dock_tab_$i')));
              expect(size.width, greaterThanOrEqualTo(48.0));
              expect(size.height, greaterThanOrEqualTo(48.0));
            }

            final activeSem = tester.widget<Semantics>(
              find.ancestor(of: find.byKey(const ValueKey('dock_tab_2')), matching: find.byType(Semantics)).first,
            );
            expect(activeSem.properties.button, isTrue);
            expect(activeSem.properties.selected, isTrue);
            expect(activeSem.properties.label, equals(labels[2]));

            final inactiveSem = tester.widget<Semantics>(
              find.ancestor(of: find.byKey(const ValueKey('dock_tab_0')), matching: find.byType(Semantics)).first,
            );
            expect(inactiveSem.properties.selected, isFalse);

            final decorated = tester.widget<DecoratedBox>(
              find.descendant(of: find.byType(VeFloatingBottomDock), matching: find.byType(DecoratedBox)).first,
            );
            final box = decorated.decoration as BoxDecoration;
            expect(box.boxShadow, isDark ? isNull : isNotNull);
          }
        }
      } finally {
        handle.dispose();
      }
    });

    testWidgets('VeFloatingBottomDock fires onSelectTab with exact index', (tester) async {
      setViewport(tester, const Size(320, 740));
      final tapped = <int>[];

      await tester.pumpWidget(
        wrapApp(
          child: Stack(
            children: [
              Positioned(
                left: 16,
                right: 16,
                bottom: 0,
                child: VeFloatingBottomDock(
                  currentIndex: 0,
                  onSelectTab: tapped.add,
                ),
              ),
            ],
          ),
        ),
      );

      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byKey(ValueKey('dock_tab_$i')));
        await tester.pump();
      }
      expect(tapped, equals(const [0, 1, 2, 3]));
    });

    testWidgets('DashboardFabMenu opens and renders all actions at 320dp in ES & EN without overflow', (tester) async {
      setViewport(tester, const Size(320, 740));
      for (final locale in const [Locale('es'), Locale('en')]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            themeAnimationDuration: Duration.zero,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: locale,
            home: Scaffold(
              floatingActionButton: DashboardFabMenu(
                onAiPhotoScan: () {},
                onGalleryScan: () {},
                onBarcodeScan: () {},
                onManualEntry: () {},
                onQuickWater: () {},
                onQuickMeal: () {},
                onVoiceDictation: () {},
                onVideoScan: () {},
                onWhatToEat: () {},
              ),
            ),
          ),
        );

        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final clipFinder = find.ancestor(
          of: find.byType(BackdropFilter),
          matching: find.byType(ClipRRect),
        );
        expect(clipFinder, findsWidgets);
        expect(
          tester.widget<ClipRRect>(clipFinder.first).borderRadius,
          equals(BorderRadius.circular(24)),
        );
        if (locale.languageCode == 'en') {
          expect(find.text('Multi-Angle'), findsOneWidget);
          expect(find.text('2-3 photos 3D'), findsOneWidget);
        } else {
          expect(find.text('Multi-Ángulo'), findsOneWidget);
          expect(find.text('2-3 fotos 3D'), findsOneWidget);
        }

        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('RecommendationDiagnosticCard localizes EN & ES without hardcoded Spanish in EN', (tester) async {
      setViewport(tester, const Size(320, 740));

      await tester.pumpWidget(
        wrapApp(
          locale: const Locale('en'),
          child: const SingleChildScrollView(
            child: RecommendationDiagnosticCard(initialReport: sampleReport),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('AI Diagnostic'), findsOneWidget);
      expect(find.text('Deep AI Audit (7d)'), findsOneWidget);
      expect(find.text('Diagnóstico IA'), findsNothing);
      expect(find.text('Auditoría Profunda con IA (7d)'), findsNothing);

      await tester.pumpWidget(
        wrapApp(
          locale: const Locale('es'),
          child: const SingleChildScrollView(
            child: RecommendationDiagnosticCard(initialReport: sampleReport),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Diagnóstico IA'), findsOneWidget);
      expect(find.text('Auditoría Profunda con IA (7d)'), findsOneWidget);
    });

    testWidgets('MealNutritionNoticeBanner renders localized EN & ES strings for all thresholds', (tester) async {
      setViewport(tester, const Size(320, 740));
      final cases = <(double, double, Locale, String)>[
        (950, 50, const Locale('en'), 'High caloric density and fat content in this meal.'),
        (950, 50, const Locale('es'), 'Alta densidad calórica y contenido graso en esta comida.'),
        (920, 20, const Locale('en'), 'High caloric density in this meal (920 kcal).'),
        (920, 20, const Locale('es'), 'Alta densidad calórica en esta comida (920 kcal).'),
        (500, 48, const Locale('en'), 'High fat content in this meal (48 g).'),
        (500, 48, const Locale('es'), 'Alto contenido graso en esta comida (48 g).'),
      ];

      for (final c in cases) {
        await tester.pumpWidget(
          wrapApp(
            locale: c.$3,
            child: MealNutritionNoticeBanner(calories: c.$1, fat: c.$2),
          ),
        );
        expect(find.text(c.$4), findsOneWidget);
      }

      await tester.pumpWidget(
        wrapApp(
          locale: const Locale('en'),
          child: const MealNutritionNoticeBanner(calories: 400, fat: 10),
        ),
      );
      expect(find.byIcon(Icons.info_outline_rounded), findsNothing);
    });

    testWidgets('RecommendationDishCard & FoodItemsListCard localize fat macro initial', (tester) async {
      setViewport(tester, const Size(320, 740));
      const dish = RecommendedDish(
        id: 'd1',
        name: 'Chicken Bowl',
        mealType: 'Almuerzo',
        calories: 450,
        protein: 42,
        carbs: 45,
        fat: 8,
        fitScore: 95,
        description: 'High protein bowl',
        ingredients: ['Chicken'],
        whyRecommended: 'Great balance',
      );
      final item = FoodItem(
        id: 'i1',
        name: 'Chicken breast',
        estimatedGrams: 150,
        calories: 248,
        protein: 46.5,
        carbs: 0,
        fat: 5.4,
      );

      for (final locale in const [Locale('en'), Locale('es')]) {
        final expectedFat = locale.languageCode == 'en' ? 'F' : 'G';
        await tester.pumpWidget(
          wrapApp(
            locale: locale,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  RecommendationDishCard(dish: dish, isAdding: false, onAdd: () {}),
                  FoodItemsListCard(
                    items: [item],
                    onEditItem: (_) {},
                    onDeleteItem: (_) {},
                    onAddItem: () {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.textContaining('$expectedFat: 8g'), findsOneWidget);
        expect(find.text(expectedFat), findsOneWidget);
      }
    });
  });
}
