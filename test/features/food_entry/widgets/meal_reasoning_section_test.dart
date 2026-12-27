import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_ai_validation_chips.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_reasoning_card.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_reasoning_section.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

void main() {
  Widget wrapApp({required Widget child, Locale locale = const Locale('es')}) {
    return MaterialApp(
      theme: AppTheme.darkTheme,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: child)),
    );
  }

  group('MealTelemetry & MealReasoningSection Tests', () {
    test('MealTelemetry.parse handles markdown fences, nested rawJson, and gate fields', () {
      final raw = '''
```json
{
  "model_used": "gemini-3.8-flash",
  "is_fallback": true,
  "thinking_level": "HIGH",
  "decision_gate_fail_open": true,
  "decision_gate_reason": "  Timeout >5s  ",
  "rawJson": "{\\"razonamiento_volumetrico\\": \\"Bowl de 20cm con caldo denso.\\"}"
}
```
''';
      final parsed = MealTelemetry.parse(raw);
      expect(parsed.modelUsed, equals('gemini-3.8-flash'));
      expect(parsed.isFallback, isTrue);
      expect(parsed.thinkingLevel, equals('HIGH'));
      expect(parsed.reasoning, equals('Bowl de 20cm con caldo denso.'));
      expect(parsed.decisionGateFailOpen, isTrue);
      expect(parsed.decisionGateReason, equals('Timeout >5s'));

      final empty = MealTelemetry.parse('   ');
      expect(empty.modelUsed, isNull);
      expect(empty.reasoning, isNull);
      expect(empty.decisionGateFailOpen, isFalse);
      expect(empty.decisionGateReason, isNull);
    });

    test('Meal.recalculateFromItems preserves decision_gate_fail_open and reason', () {
      final item = FoodItem(
        name: 'Pollo',
        estimatedGrams: 150,
        calories: 240,
        protein: 45,
        carbs: 0,
        fat: 5,
      );
      final meal = Meal(
        name: 'Pollo',
        items: [item],
        aiBreakdownJson: json.encode({
          'items': [item.toJson()],
          'razonamiento_volumetrico': 'Filete mediano',
          'decision_gate_fail_open': true,
          'decision_gate_reason': 'Timeout >5s',
        }),
      ).recalculateFromItems([item]);

      final telemetry = MealTelemetry.parse(meal.aiBreakdownJson);
      expect(telemetry.reasoning, equals('Filete mediano'));
      expect(telemetry.decisionGateFailOpen, isTrue);
      expect(telemetry.decisionGateReason, equals('Timeout >5s'));
    });

    test('MealTelemetry.parse extracts fallback_reason from top-level and nested rawJson', () {
      final raw = json.encode({
        'model_used': 'gemini-3.6-flash',
        'is_fallback': true,
        'fallback_reason': 'quota_exhausted',
      });
      final parsed = MealTelemetry.parse(raw);
      expect(parsed.fallbackReason, equals('quota_exhausted'));

      final nested = json.encode({
        'rawJson': json.encode({'fallbackReason': 'timeout'}),
      });
      expect(MealTelemetry.parse(nested).fallbackReason, equals('timeout'));
    });

    testWidgets('wires MealAiValidationChips and MealReasoningCard with Atwater warnings', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final mismatchedItem = FoodItem(
        name: 'Salsa casera',
        estimatedGrams: 60,
        calories: 250,
        protein: 2,
        carbs: 6,
        fat: 6,
      );

      await tester.pumpWidget(wrapApp(
        locale: const Locale('en'),
        child: MealReasoningSection(
          items: [mismatchedItem],
          confidencePercentage: 86,
          calorieErrorMargin: 45,
          modelUsed: 'gemini-3.8-flash',
          thinkingLevel: 'AUTO',
          reasoning: 'Top-down bowl volume deduction.',
          decisionGateFailOpen: true,
          decisionGateReason: 'Network unavailable',
        ),
      ));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(MealAiValidationChips), findsOneWidget);
      expect(find.byType(MealReasoningCard), findsOneWidget);
      expect(find.text('AUTO → fallback'), findsOneWidget);
      expect(find.text('Volumetric reasoning'), findsOneWidget);

      await tester.tap(find.text('Volumetric reasoning'));
      await tester.pumpAndSettle();

      expect(find.text('Top-down bowl volume deduction.'), findsOneWidget);
      expect(find.text('Check calories'), findsOneWidget);
      expect(find.text('No connection during quick pre-check.'), findsOneWidget);
    });

    testWidgets('omits MealReasoningCard when no reasoning, margin, gate fallback, or warnings exist', (tester) async {
      final validItem = FoodItem(
        name: 'Pollo',
        estimatedGrams: 100,
        calories: 165,
        protein: 31,
        carbs: 0,
        fat: 4,
      );

      await tester.pumpWidget(wrapApp(
        child: MealReasoningSection(
          items: [validItem],
          confidencePercentage: 90,
          modelUsed: 'gemini-3.8-flash',
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byType(MealAiValidationChips), findsOneWidget);
      expect(find.byType(MealReasoningCard), findsNothing);
    });
  });
}
