import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_ai_validation_chips.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

void main() {
  Widget buildTestableWidget(
    Widget child, {
    Locale? locale,
    ThemeData? theme,
  }) {
    return MaterialApp(
      theme: theme ?? ThemeData.dark(),
      locale: locale ?? const Locale('es'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Center(child: child),
      ),
    );
  }

  group('MealAiValidationChips Widget Tests', () {
    testWidgets('renders empty shrink widget when both metrics are null', (tester) async {
      await tester.pumpWidget(buildTestableWidget(
        const MealAiValidationChips(
          confidencePercentage: null,
          calorieErrorMargin: null,
        ),
      ));

      expect(find.byType(MealAiValidationChips), findsOneWidget);
      expect(find.byType(Wrap), findsNothing);
      expect(find.byIcon(Icons.verified_outlined), findsNothing);
      expect(find.byIcon(Icons.tune), findsNothing);
    });

    testWidgets('renders green confidence chip for high confidence (>= 85)', (tester) async {
      await tester.pumpWidget(buildTestableWidget(
        const MealAiValidationChips(
          confidencePercentage: 90,
          calorieErrorMargin: null,
        ),
      ));

      expect(find.text('90% Certeza'), findsOneWidget);
      expect(find.byIcon(Icons.verified_outlined), findsOneWidget);
      expect(find.byIcon(Icons.tune), findsNothing);

      final icon = tester.widget<Icon>(find.byIcon(Icons.verified_outlined));
      expect(icon.color, equals(AppColors.success));
    });

    testWidgets('renders amber confidence chip for medium confidence (>= 70 and < 85)', (tester) async {
      await tester.pumpWidget(buildTestableWidget(
        const MealAiValidationChips(
          confidencePercentage: 75,
          calorieErrorMargin: null,
        ),
      ));

      expect(find.text('75% Certeza'), findsOneWidget);
      final icon = tester.widget<Icon>(find.byIcon(Icons.verified_outlined));
      expect(icon.color, equals(AppColors.carbs));
    });

    testWidgets('renders orange confidence chip for lower confidence (< 70)', (tester) async {
      await tester.pumpWidget(buildTestableWidget(
        const MealAiValidationChips(
          confidencePercentage: 62,
          calorieErrorMargin: null,
        ),
      ));

      expect(find.text('62% Certeza'), findsOneWidget);
      final icon = tester.widget<Icon>(find.byIcon(Icons.verified_outlined));
      expect(icon.color, equals(AppColors.caloriesFlame));
    });

    testWidgets('renders error margin chip with tune icon and ±kcal', (tester) async {
      await tester.pumpWidget(buildTestableWidget(
        const MealAiValidationChips(
          confidencePercentage: null,
          calorieErrorMargin: 45,
        ),
      ));

      expect(find.text('±45 kcal'), findsOneWidget);
      expect(find.byIcon(Icons.tune), findsOneWidget);
      expect(find.byIcon(Icons.verified_outlined), findsNothing);

      final icon = tester.widget<Icon>(find.byIcon(Icons.tune));
      expect(icon.color, equals(AppColors.portion));
    });

    testWidgets('renders both confidence and margin chips when both provided', (tester) async {
      await tester.pumpWidget(buildTestableWidget(
        const MealAiValidationChips(
          confidencePercentage: 92,
          calorieErrorMargin: 50,
        ),
      ));

      expect(find.text('92% Certeza'), findsOneWidget);
      expect(find.text('±50 kcal'), findsOneWidget);
      expect(find.byIcon(Icons.verified_outlined), findsOneWidget);
      expect(find.byIcon(Icons.tune), findsOneWidget);
    });

    testWidgets('renders subtle failOpen chip with tooltip reason in ES and EN at 320dp', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const chipWidget = MealAiValidationChips(
        decisionGateFailOpen: true,
        decisionGateReason: 'Timeout >5s',
      );

      await tester.pumpWidget(buildTestableWidget(chipWidget, locale: const Locale('es')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Gate omitido'), findsOneWidget);
      expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
      final esTooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(esTooltip.message, equals('Gate omitido: La evaluación rápida tardó demasiado.'));

      await tester.pumpWidget(buildTestableWidget(chipWidget, locale: const Locale('en')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('AUTO → fallback'), findsOneWidget);
      final enTooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(enTooltip.message, equals('Pre-gate skipped: Quick pre-check timed out.'));

      await tester.pumpWidget(buildTestableWidget(
        const MealAiValidationChips(
          decisionGateFailOpen: true,
          decisionGateReason:
              'GeminiApiException (400): {"error":{"message":"Unknown parameter \'input[0].mimeType\'.","code":"invalid_request"}}',
        ),
        locale: const Locale('es'),
      ));
      await tester.pumpAndSettle();
      final rawTooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(rawTooltip.message, equals('Gate omitido: La evaluación rápida no pudo procesar esta foto.'));
      expect(rawTooltip.message, isNot(contains('GeminiApiException')));
      expect(rawTooltip.message, isNot(contains('mimeType')));
      expect(rawTooltip.message, isNot(contains('{')));

      await tester.pumpWidget(buildTestableWidget(
        const MealAiValidationChips(
          decisionGateFailOpen: true,
          decisionGateFallbackLabel: 'Fallback manual',
        ),
        locale: const Locale('es'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Fallback manual'), findsOneWidget);
      final defaultTooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(defaultTooltip.message, contains('Gate no disponible'));
    });

    testWidgets('suppresses ±0 kcal, formats provider prefix, and shows honest fallbackReason tooltip', (tester) async {
      await tester.pumpWidget(buildTestableWidget(
        const MealAiValidationChips(
          calorieErrorMargin: 0,
        ),
        locale: const Locale('es'),
      ));
      expect(find.text('±0 kcal'), findsNothing);
      expect(find.byType(Wrap), findsNothing);

      await tester.pumpWidget(buildTestableWidget(
        const MealAiValidationChips(
          modelUsed: 'openai/gpt-4o-mini',
          isFallback: true,
          fallbackReason: 'rate_limited',
        ),
        locale: const Locale('es'),
      ));
      expect(find.text('Fallback: OpenAI · GPT 4o Mini'), findsOneWidget);
      final esTooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(esTooltip.message, equals('Se usó un modelo de reserva. (Límite temporal de solicitudes.)'));
      expect(esTooltip.message, isNot(contains('corte de red')));

      await tester.pumpWidget(buildTestableWidget(
        const MealAiValidationChips(
          modelUsed: 'gemini-3.6-flash',
          isFallback: true,
          fallbackReason: 'quota_exhausted',
        ),
        locale: const Locale('en'),
      ));
      final enTooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(enTooltip.message, equals('A fallback model was used. (Quota or token limit reached.)'));
      expect(enTooltip.message, isNot(contains('network interruption')));
    });
  });
}
