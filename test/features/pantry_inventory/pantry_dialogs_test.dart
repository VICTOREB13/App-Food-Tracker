import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';
import 'package:food_tracker/features/pantry_inventory/widgets/pantry_consumption_dialog.dart';
import 'package:food_tracker/features/pantry_inventory/widgets/pantry_item_editor_dialog.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrapPantry(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('PantryItemEditorDialog Widget Tests', () {
    testWidgets('renders input fields for reference portion and package weight', (tester) async {
      await tester.pumpWidget(_wrapPantry(const PantryItemEditorDialog()));
      await tester.pumpAndSettle();

      expect(find.text('Añadir Producto a Despensa'), findsOneWidget);
      expect(find.byKey(const Key('pantry_name_input')), findsOneWidget);
      expect(find.byKey(const Key('pantry_brand_input')), findsOneWidget);
      expect(find.byKey(const Key('pantry_serving_input')), findsOneWidget);
      expect(find.byKey(const Key('pantry_package_input')), findsOneWidget);
      expect(find.byKey(const Key('pantry_cal_input')), findsOneWidget);
      expect(find.byKey(const Key('pantry_prot_input')), findsOneWidget);
      expect(find.byKey(const Key('pantry_carbs_input')), findsOneWidget);
      expect(find.byKey(const Key('pantry_fat_input')), findsOneWidget);
      expect(find.byKey(const Key('pantry_save_button')), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);
    });

    testWidgets('pre-populates existing item servingSize and packageWeight', (tester) async {
      final existing = PantryItem(
        id: 'p1',
        name: 'Avena Quaker',
        brand: 'Quaker',
        servingSize: 40.0,
        packageWeight: 500.0,
        calories: 150,
        protein: 5.0,
        carbs: 27.0,
        fat: 3.0,
      );

      await tester.pumpWidget(_wrapPantry(PantryItemEditorDialog(initialItem: existing)));
      await tester.pumpAndSettle();

      expect(find.text('Editar Producto'), findsOneWidget);
      expect(find.text('Avena Quaker'), findsOneWidget);
      expect(find.text('Quaker'), findsOneWidget);
      expect(find.text('40'), findsOneWidget);
      expect(find.text('500'), findsOneWidget);
      expect(find.text('Guardar Cambios'), findsOneWidget);
    });
  });

  group('PantryConsumptionDialog Widget Tests', () {
    final testItem = PantryItem(
      id: 'p1',
      name: 'Yogur Griego',
      brand: 'Chobani',
      servingSize: 100.0,
      packageWeight: 900.0,
      calories: 100,
      protein: 10.0,
      carbs: 6.0,
      fat: 2.0,
    );

    testWidgets('renders initial 100g portion and live calculated macros', (tester) async {
      await tester.pumpWidget(_wrapPantry(PantryConsumptionDialog(pantryItem: testItem)));
      await tester.pumpAndSettle();

      expect(find.text('Registrar a Comida'), findsOneWidget);
      expect(find.text('Yogur Griego'), findsOneWidget);
      expect(find.text('Desayuno'), findsOneWidget);
      expect(find.text('Almuerzo'), findsOneWidget);
      expect(find.text('Cena'), findsOneWidget);
      expect(find.text('Snack'), findsOneWidget);
      expect(find.byKey(const Key('consumption_grams_input')), findsOneWidget);
      expect(find.text('100 kcal'), findsOneWidget);
      expect(find.text('10.0g'), findsOneWidget);
      expect(find.text('6.0g'), findsOneWidget);
      expect(find.text('2.0g'), findsOneWidget);
      expect(find.byKey(const Key('consumption_confirm_button')), findsOneWidget);
    });

    testWidgets('updating grams dynamically recalculates live macros (1.5x scaling)', (tester) async {
      await tester.pumpWidget(_wrapPantry(PantryConsumptionDialog(pantryItem: testItem)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('consumption_grams_input')), '150');
      await tester.pumpAndSettle();

      expect(find.text('150 kcal'), findsOneWidget);
      expect(find.text('15.0g'), findsOneWidget);
      expect(find.text('9.0g'), findsOneWidget);
      expect(find.text('3.0g'), findsOneWidget);
    });

    testWidgets('boundary validation: empty name keeps editor open', (tester) async {
      await tester.pumpWidget(_wrapPantry(const PantryItemEditorDialog()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pantry_save_button')));
      await tester.pumpAndSettle();
      final invalid = find.byKey(const Key('pantry_name_input'));
      expect(invalid, findsOneWidget);
    });

    testWidgets('happy path and invariant edge case: zero grams yields 0 kcal', (tester) async {
      await tester.pumpWidget(_wrapPantry(PantryConsumptionDialog(pantryItem: testItem)));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('consumption_grams_input')), '0');
      await tester.pumpAndSettle();
      final edge = find.text('0 kcal');
      final happy = find.byKey(const Key('consumption_confirm_button'));
      expect(edge, findsOneWidget);
      expect(happy, findsOneWidget);
    });
  });
}
