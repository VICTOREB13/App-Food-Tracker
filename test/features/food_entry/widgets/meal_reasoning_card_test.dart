import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/food_entry/services/atwater_validator.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_reasoning_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

void main() {
  Widget wrapApp({
    required Widget child,
    ThemeData? theme,
    Locale locale = const Locale('es'),
  }) {
    return MaterialApp(
      theme: theme ?? AppTheme.darkTheme,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    );
  }

  const sampleWarning = AtwaterCheckResult(
    itemName: 'Salsa casera',
    reportedCalories: 250,
    expectedCalories: 85,
    deltaCalories: 165,
    deltaRatio: 1.94,
    isFlagged: true,
  );

  group('MealReasoningCard Widget Tests', () {
    testWidgets('renders SizedBox.shrink when all inputs are empty or absent', (tester) async {
      await tester.pumpWidget(wrapApp(child: const MealReasoningCard()));
      expect(find.byType(AnimatedCrossFade), findsNothing);
      expect(find.byType(InkWell), findsNothing);
    });

    testWidgets('collapsed by default, >=48dp tap target, expands to show all details', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(wrapApp(
          child: const MealReasoningCard(
            reasoning: 'Plato de 26 cm con arroz cocido y pollo a la plancha.',
            calorieErrorMargin: 45,
            decisionGateFailOpen: true,
            decisionGateReason: 'Timeout >5s',
            atwaterWarnings: [sampleWarning],
          ),
        ));
        await tester.pumpAndSettle();

        expect(find.text('Razonamiento IA'), findsOneWidget);
        expect(find.byIcon(Icons.warning_amber_rounded), findsWidgets);
        expect(find.bySemanticsLabel('Razonamiento IA, revisar calorías'), findsOneWidget);
        expect(tester.getSize(find.byType(InkWell)).height, greaterThanOrEqualTo(48));

        final initialCrossFade = tester.widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade));
        expect(initialCrossFade.crossFadeState, equals(CrossFadeState.showFirst));
        final excludeFocusFinder = find.byKey(const Key('reasoning_details_exclude_focus'));
        expect(tester.widget<ExcludeFocus>(excludeFocusFinder).excluding, isTrue);

        await tester.tap(find.byType(InkWell));
        await tester.pumpAndSettle();

        final expandedCrossFade = tester.widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade));
        expect(expandedCrossFade.crossFadeState, equals(CrossFadeState.showSecond));
        expect(tester.widget<ExcludeFocus>(excludeFocusFinder).excluding, isFalse);
        expect(find.text('Margen estimado: ±45 kcal'), findsOneWidget);
        expect(find.text('Gate omitido: se usó análisis estándar.'), findsOneWidget);
        expect(find.text('La evaluación rápida tardó demasiado.'), findsOneWidget);
        expect(find.text('Plato de 26 cm con arroz cocido y pollo a la plancha.'), findsOneWidget);
        expect(find.text('Revisar calorías (Atwater)'), findsOneWidget);
        expect(find.text('Salsa casera: 250 kcal vs 85 kcal estimadas'), findsOneWidget);
        expect(find.text('Aviso informativo. La comida se guarda sin cambios.'), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('renders margin preview when collapsed without Atwater warnings', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(wrapApp(
          child: const MealReasoningCard(calorieErrorMargin: 60),
        ));
        await tester.pumpAndSettle();
        expect(find.text('±60 kcal'), findsOneWidget);
        expect(find.bySemanticsLabel('Razonamiento IA, ±60 kcal'), findsOneWidget);
        expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('renders cleanly at 320dp in light/dark modes and EN locale with overrides', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const card = MealReasoningCard(
        reasoning: 'Volumetric estimate combining top-down area and side depth across two photos.',
        calorieErrorMargin: 55,
        decisionGateFailOpen: true,
        decisionGateReason: 'Network unavailable',
        atwaterWarnings: [sampleWarning],
        initiallyExpanded: true,
      );

      await tester.pumpWidget(wrapApp(theme: AppTheme.lightTheme, locale: const Locale('en'), child: card));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('AI reasoning'), findsOneWidget);
      expect(find.text('Estimated margin: ±55 kcal'), findsOneWidget);
      expect(find.text('Pre-gate skipped: default analysis used.'), findsOneWidget);
      expect(find.text('Check calories (Atwater)'), findsOneWidget);
      expect(find.text('Salsa casera: 250 kcal vs 85 kcal expected'), findsOneWidget);
      expect(find.text('Advisory only. Your meal is saved unchanged.'), findsOneWidget);
      final warningHeading = tester.widget<Text>(find.text('Check calories (Atwater)'));
      expect(warningHeading.style?.color, equals(const Color(0xFF92400E)));

      await tester.pumpWidget(wrapApp(
        theme: AppTheme.darkTheme,
        locale: const Locale('es'),
        child: const MealReasoningCard(
          reasoning: 'Cálculo compacto.',
          decisionGateFailOpen: true,
          atwaterWarnings: [sampleWarning],
          initiallyExpanded: true,
          titleOverride: 'Detalle técnico',
          atwaterTitleOverride: 'Atención macros',
          gateNoticeOverride: 'Sin pre-evaluación.',
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Detalle técnico'), findsOneWidget);
      expect(find.text('Atención macros'), findsOneWidget);
      expect(find.text('Sin pre-evaluación.'), findsOneWidget);
    });

    testWidgets('sanitizes persisted raw GeminiApiException JSON in gate notice', (tester) async {
      const rawErr =
          'GeminiApiException (400): {"error":{"message":"Unknown parameter \'input[0].mimeType\'.","code":"invalid_request"}}';
      await tester.pumpWidget(wrapApp(
        locale: const Locale('en'),
        child: const MealReasoningCard(
          decisionGateFailOpen: true,
          decisionGateReason: rawErr,
          initiallyExpanded: true,
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Quick pre-check could not process this photo.'), findsOneWidget);
      expect(find.textContaining('GeminiApiException'), findsNothing);
      expect(find.textContaining('mimeType'), findsNothing);
      expect(find.textContaining('{'), findsNothing);
    });

    testWidgets('renders localized fallback reason notice when fallbackReason is provided', (tester) async {
      await tester.pumpWidget(wrapApp(
        locale: const Locale('es'),
        child: const MealReasoningCard(
          fallbackReason: 'service_unavailable',
          initiallyExpanded: true,
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Se usó un modelo de reserva'), findsOneWidget);
      expect(find.text('Modelo principal no disponible.'), findsOneWidget);

      await tester.pumpWidget(wrapApp(
        locale: const Locale('en'),
        child: const MealReasoningCard(
          fallbackReason: 'rate_limited',
          initiallyExpanded: true,
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Fallback model used'), findsOneWidget);
      expect(find.text('Temporary request limit reached.'), findsOneWidget);
    });
  });
}
