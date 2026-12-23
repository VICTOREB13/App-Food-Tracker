import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/ui/components/macro_indicator_chip.dart';
import 'package:food_tracker/core/ui/components/ve_loading_ring.dart';
import 'package:food_tracker/features/dashboard/widgets/quick_meal_dialog.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/widgets/food_items_list_card.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_ai_reanalyze_button.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_analysis_pacing.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_form_fields.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_micronutrient_chips_row.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrapFoodEntry(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('MealFormFields Widget Tests', () {
    testWidgets('renders fields and handles mealType change', (tester) async {
      final nameCtrl = TextEditingController(text: 'Pechuga a la plancha');
      final notesCtrl = TextEditingController(text: 'Con ensalada');
      String selectedType = 'Almuerzo';

      await tester.pumpWidget(
        _wrapFoodEntry(
          StatefulBuilder(
            builder: (context, setState) {
              return MealFormFields(
                nameController: nameCtrl,
                notesController: notesCtrl,
                mealType: selectedType,
                onMealTypeChanged: (val) {
                  if (val != null) setState(() => selectedType = val);
                },
              );
            },
          ),
        ),
      );

      expect(find.text('Pechuga a la plancha'), findsOneWidget);
      expect(find.text('Con ensalada'), findsOneWidget);
      expect(find.text('Almuerzo'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      nameCtrl.dispose();
      notesCtrl.dispose();
    });
  });

  group('QuickMealDialog Widget Tests', () {
    testWidgets('shows dialog and returns quick meal on submit', (tester) async {
      Meal? returnedMeal;

      await tester.pumpWidget(
        _wrapFoodEntry(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                returnedMeal = await showQuickMealDialog(context);
              },
              child: const Text('Open Quick Dialog'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Quick Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Registro Rápido'), findsOneWidget);
      expect(find.text('Añadir'), findsOneWidget);

      await tester.tap(find.text('Añadir'));
      await tester.pumpAndSettle();

      expect(returnedMeal, isNotNull);
      expect(returnedMeal!.name, equals('Comida rápida'));
      expect(returnedMeal!.calories, equals(300.0));
      expect(returnedMeal!.mealType, equals('Snack'));
    });
  });

  group('MealAnalysisPacing Tests', () {
    final l10n = AppLocalizationsEs();

    test('getStageMessage returns expected stages across the progress range', () {
      expect(MealAnalysisPacing.getStageMessage(0.05, l10n), equals(l10n.analysisStageOptimizing));
      expect(MealAnalysisPacing.getStageMessage(0.25, l10n), equals(l10n.analysisStageConnecting));
      expect(MealAnalysisPacing.getStageMessage(0.55, l10n), equals(l10n.analysisStageVolumetric));
      expect(MealAnalysisPacing.getStageMessage(0.75, l10n), equals(l10n.analysisStageDensities));
      // At 95% (max pacing), must still be analysisStageMacros, NOT complete.
      expect(MealAnalysisPacing.getStageMessage(0.95, l10n), equals(l10n.analysisStageMacros));
      expect(MealAnalysisPacing.getStageMessage(0.99, l10n), equals(l10n.analysisStageMacros));
      expect(MealAnalysisPacing.getStageMessage(1.0, l10n), equals(l10n.analysisStageComplete));
    });

    test('nextProgress smoothly increases progress and caps at maxPacingProgress', () {
      double p = MealAnalysisPacing.initialProgress;
      for (int i = 0; i < 200; i++) {
        p = MealAnalysisPacing.nextProgress(p);
      }
      expect(p, equals(MealAnalysisPacing.maxPacingProgress));
      expect(p, equals(0.95));
      expect(MealAnalysisPacing.getStageMessage(p, l10n), equals(l10n.analysisStageMacros));
    });
  });

  group('MealMicronutrientChipsRow Widget Tests', () {
    testWidgets('renders nothing when all zero', (tester) async {
      await tester.pumpWidget(
        _wrapFoodEntry(
          const MealMicronutrientChipsRow(fiber: 0.0, sodium: 0.0, sugar: 0.0),
        ),
      );

      expect(find.byType(MealMicronutrientChipsRow), findsOneWidget);
      expect(find.text('Fibra: '), findsNothing);
      expect(find.text('Sodio: '), findsNothing);
      expect(find.text('Azúcar: '), findsNothing);
    });
  });

  group('MealAiReanalyzeButton Widget Tests', () {
    testWidgets('renders idle state with icon and text, triggers onPressed', (tester) async {
      bool pressed = false;

      await tester.pumpWidget(
        _wrapFoodEntry(
          MealAiReanalyzeButton(
            isReanalyzing: false,
            onPressed: () => pressed = true,
          ),
        ),
      );

      expect(find.text('Re-analizar con correcciones'), findsOneWidget);
      expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
      expect(find.byType(VeLoadingRing), findsNothing);

      await tester.tap(find.byType(OutlinedButton));
      expect(pressed, isTrue);
    });

    testWidgets('renders loading state when isReanalyzing is true and disables tap', (tester) async {
      bool pressed = false;

      await tester.pumpWidget(
        _wrapFoodEntry(
          MealAiReanalyzeButton(
            isReanalyzing: true,
            onPressed: () => pressed = true,
          ),
        ),
      );

      expect(find.text('Re-analizando con IA...'), findsOneWidget);
      expect(find.byType(VeLoadingRing), findsOneWidget);
      expect(find.byIcon(Icons.auto_awesome), findsNothing);

      final button = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
      expect(button.onPressed, isNull);
      expect(pressed, isFalse);
    });

    testWidgets('renders secondary HD button cleanly at 320dp in ES/EN and disables while busy', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      bool hdPressed = false;
      Widget buildLocalized(Locale locale, {bool busy = false}) => MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: MealAiReanalyzeButton(
                  isReanalyzing: busy,
                  onPressed: () {},
                  onHighDetailPressed: () => hdPressed = true,
                ),
              ),
            ),
          );

      await tester.pumpWidget(buildLocalized(const Locale('es')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Alta resolución'), findsOneWidget);
      final hdFinder = find.byKey(const Key('reanalyze_high_detail_button'));
      expect(tester.getSize(hdFinder).height, greaterThanOrEqualTo(48));
      await tester.tap(hdFinder);
      expect(hdPressed, isTrue);

      await tester.pumpWidget(buildLocalized(const Locale('en'), busy: true));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('High detail'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(hdFinder).onPressed, isNull);
    });
  });

  group('FoodItemsListCard Widget Tests', () {
    testWidgets('displays empty state message when items list is empty', (tester) async {
      bool addTapped = false;
      await tester.pumpWidget(
        _wrapFoodEntry(
          FoodItemsListCard(
            items: const [],
            onAddItem: () => addTapped = true,
            onEditItem: (_) {},
            onDeleteItem: (_) {},
          ),
        ),
      );

      expect(find.text('DESGLOSE DE INGREDIENTES (0)'), findsOneWidget);
      expect(find.text('No hay ingredientes desglosados en este plato.'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add_circle_outline));
      await tester.pump();
      expect(addTapped, isTrue);
    });

    testWidgets('renders items with grams chip and no duplicate badge next to title', (tester) async {
      final testItem = FoodItem(
        id: 'item-1',
        name: 'Pechuga de pollo',
        estimatedGrams: 150,
        calories: 248,
        protein: 46.5,
        carbs: 0.0,
        fat: 5.4,
      );
      FoodItem? editedItem;
      FoodItem? deletedItem;

      await tester.pumpWidget(
        _wrapFoodEntry(
          FoodItemsListCard(
            items: [testItem],
            onAddItem: () {},
            onEditItem: (item) => editedItem = item,
            onDeleteItem: (item) => deletedItem = item,
          ),
        ),
      );

      expect(find.text('DESGLOSE DE INGREDIENTES (1)'), findsOneWidget);
      expect(find.text('Pechuga de pollo'), findsOneWidget);
      expect(find.text('150g'), findsOneWidget);
      expect(find.text('Gramos'), findsOneWidget);
      expect(find.text('Cal'), findsOneWidget);
      expect(find.text('248 kcal'), findsOneWidget);
      expect(find.text('P'), findsOneWidget);
      expect(find.text('46.5g'), findsOneWidget);
      expect(find.text('C'), findsOneWidget);
      expect(find.text('0.0g'), findsOneWidget);
      expect(find.text('G'), findsOneWidget);
      expect(find.text('5.4g'), findsOneWidget);

      final macroChips = tester.widgetList<MacroIndicatorChip>(find.byType(MacroIndicatorChip));
      expect(macroChips.where((c) => c.label == 'Gramos').length, equals(1));
      expect(macroChips.where((c) => c.value == '150g').length, equals(1));

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pump();
      expect(editedItem, equals(testItem));

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pump();
      expect(deletedItem, equals(testItem));
    });

    testWidgets('purges visual justification from items list card', (tester) async {
      final testItem = FoodItem(
        id: 'item-2',
        name: 'Arroz cocido',
        estimatedGrams: 200,
        calories: 260,
        protein: 5.4,
        carbs: 56.4,
        fat: 0.6,
        visualJustification: 'Aproximadamente 1 taza colmada',
      );

      await tester.pumpWidget(
        _wrapFoodEntry(
          FoodItemsListCard(
            items: [testItem],
            onAddItem: () {},
            onEditItem: (_) {},
            onDeleteItem: (_) {},
          ),
        ),
      );

      expect(find.text('Estimación: Aproximadamente 1 taza colmada'), findsNothing);
    });
  });
}
