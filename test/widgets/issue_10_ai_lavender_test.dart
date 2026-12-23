import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_ai_insight_card.dart';
import 'package:food_tracker/features/dashboard/widgets/analysis/dynamic_island_banner.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_service.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_ai_validation_chips.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

void main() {
  Widget wrapApp({
    required Widget child,
    required ThemeData theme,
    Locale locale = const Locale('es'),
    bool disableAnimations = true,
  }) {
    return MaterialApp(
      theme: theme,
      themeAnimationDuration: Duration.zero,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(8),
            child: child,
          ),
        ),
      ),
    );
  }

  group('Issue #10 AI Lavender & Dynamic Island', () {
    testWidgets('VeAiInsightCard renders lavender tokens in light & dark and handles onTap', (tester) async {
      for (final isDark in [false, true]) {
        var tapped = false;
        final theme = isDark ? AppTheme.darkTheme : AppTheme.lightTheme;

        await tester.pumpWidget(
          wrapApp(
            theme: theme,
            child: VeAiInsightCard(
              leadingIcon: Icons.auto_awesome,
              title: 'Diagnóstico IA',
              trailing: const Icon(Icons.arrow_forward_ios, size: 12),
              onTap: () => tapped = true,
              child: const Text('Insight body'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final expectedSurface = isDark ? const Color(0xFF1E1B2E) : const Color(0xFFF5F3FF);
        final expectedBorder = isDark ? const Color(0xFF3B2F63) : const Color(0xFFDDD6FE);
        final expectedText = isDark ? const Color(0xFFC4B5FD) : const Color(0xFF5B21B6);

        final material = tester.widget<Material>(find.ancestor(of: find.byType(InkWell), matching: find.byType(Material)).first);
        expect(material.color, equals(expectedSurface));

        final icon = tester.widget<Icon>(find.byIcon(Icons.auto_awesome));
        expect(icon.color, equals(expectedText));

        final containers = tester.widgetList<Container>(find.descendant(of: find.byType(VeAiInsightCard), matching: find.byType(Container)));
        final hasLavenderBorder = containers.any((c) {
          final d = c.decoration;
          if (d is BoxDecoration && d.border is Border) {
            return (d.border! as Border).top.color == expectedBorder;
          }
          return false;
        });
        expect(hasLavenderBorder, isTrue);

        await tester.tap(find.byType(VeAiInsightCard));
        await tester.pumpAndSettle();
        expect(tapped, isTrue);
      }
    });

    testWidgets('DynamicIslandBanner renders all states at 320dp with RepaintBoundary and disableAnimations', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime(2026, 12, 23);
      final states = <AnalysisTask>[
        AnalysisTask(
          id: 'p-1',
          imagePath: '/definitely/missing/image.jpg',
          mealType: 'Almuerzo',
          date: now,
          status: AnalysisStatus.processing,
          progress: 0.42,
          stage: 'Analizando porciones...',
        ),
        AnalysisTask(
          id: 'c-1',
          imagePath: '/definitely/missing/done.jpg',
          mealType: 'Almuerzo',
          date: now,
          status: AnalysisStatus.completed,
          progress: 1.0,
          isPartial: true,
          resultMeal: Meal(name: 'Pollo con arroz integral y brócoli', mealType: 'Almuerzo', calories: 520),
        ),
        AnalysisTask(
          id: 'f-1',
          imagePath: '/definitely/missing/fail.jpg',
          mealType: 'Cena',
          date: now,
          status: AnalysisStatus.failed,
          error: 'Timeout de red al procesar imagen',
        ),
        AnalysisTask(
          id: 'w-1',
          imagePath: '/definitely/missing/warn.jpg',
          mealType: 'Snack',
          date: now,
          status: AnalysisStatus.waitingConfirmation,
          progress: 0.40,
          stage: 'Evaluando imagen...',
        ),
      ];

      await tester.pumpWidget(
        wrapApp(
          theme: AppTheme.darkTheme,
          disableAnimations: true,
          child: SingleChildScrollView(
            child: Column(
              children: states
                  .map(
                    (task) => DynamicIslandBanner(
                      task: task,
                      stageMessage: task.stage,
                      onRetry: () {},
                      onManualEdit: () {},
                      onOpenMeal: () {},
                      onDismiss: () {},
                      onConfirmAnalyze: () {},
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(DynamicIslandBanner), findsNWidgets(4));
      expect(find.byType(RepaintBoundary), findsWidgets);
      expect(find.text('42%'), findsOneWidget);
      expect(find.text('Análisis parcial'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.text('No parece comida'), findsOneWidget);
      expect(find.text('Tomar otra foto'), findsOneWidget);
      expect(find.text('Analizar de todos modos'), findsOneWidget);

      final darkDecorated = tester.widget<Container>(find.byKey(const ValueKey('p-1')));
      final darkBox = darkDecorated.decoration! as BoxDecoration;
      expect(darkBox.color, equals(const Color(0xFF1E1B2E)));
      expect(darkBox.boxShadow, isNull);
    });

    testWidgets('MealAiValidationChips renders in ES and EN at 320dp with lavender telemetry', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const widget = MealAiValidationChips(
        modelUsed: 'gemini-3.5-flash-lite',
        thinkingLevel: 'HIGH',
        isPartial: true,
        confidencePercentage: 88,
        calorieErrorMargin: 45,
      );

      await tester.pumpWidget(wrapApp(theme: AppTheme.lightTheme, locale: const Locale('es'), child: widget));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Gemini 3.5 Flash-Lite · Esfuerzo: Alto'), findsOneWidget);
      expect(find.text('Análisis parcial'), findsOneWidget);
      final lightIcon = tester.widget<Icon>(find.byIcon(Icons.auto_awesome));
      expect(lightIcon.color, equals(const Color(0xFF5B21B6)));

      await tester.pumpWidget(wrapApp(theme: AppTheme.darkTheme, locale: const Locale('en'), child: widget));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Gemini 3.5 Flash-Lite · Effort: High'), findsOneWidget);
      expect(find.text('Partial analysis'), findsOneWidget);
      final darkIcon = tester.widget<Icon>(find.byIcon(Icons.auto_awesome));
      expect(darkIcon.color, equals(const Color(0xFFC4B5FD)));
    });
  });
}
