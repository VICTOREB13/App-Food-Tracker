import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/meal_accent_palette.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';

void main() {
  group('VeCard elevation tests', () {
    testWidgets('light mode applies subtle shadow when enableShadow is true', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: VeCard(child: Text('Light')),
          ),
        ),
      );

      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(VeCard),
          matching: find.byType(Container),
        ),
      );
      final decoration = container.decoration as BoxDecoration;

      expect(decoration.boxShadow, isNotNull);
      expect(decoration.boxShadow!.length, 1);
      expect(decoration.boxShadow!.first.color, const Color(0x06000000));
      expect(decoration.boxShadow!.first.blurRadius, 18);
      expect(decoration.boxShadow!.first.offset, const Offset(0, 4));
    });

    testWidgets('light mode omits shadow when enableShadow is false', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: VeCard(enableShadow: false, child: Text('Flat')),
          ),
        ),
      );

      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(VeCard),
          matching: find.byType(Container),
        ),
      );
      final decoration = container.decoration as BoxDecoration;

      expect(decoration.boxShadow, isNull);
    });

    testWidgets('dark mode has no shadow even when enableShadow is true', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(
            body: VeCard(enableShadow: true, child: Text('Dark')),
          ),
        ),
      );

      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(VeCard),
          matching: find.byType(Container),
        ),
      );
      final decoration = container.decoration as BoxDecoration;

      expect(decoration.boxShadow, isNull);
      expect(decoration.color, const Color(0xFF121215));
      expect((decoration.border as Border).top.color, const Color(0xFF27272A));
    });

    testWidgets('tappable VeCard paints surface on Material and preserves ripple', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: VeCard(
              onTap: () => tapped = true,
              child: const Text('Tap me'),
            ),
          ),
        ),
      );

      final material = tester.widget<Material>(
        find.descendant(
          of: find.byType(VeCard),
          matching: find.byType(Material),
        ),
      );
      expect(material.color, const Color(0xFFFFFFFF));

      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(InkWell),
          matching: find.byType(Container),
        ),
      );
      final decoration = container.decoration as BoxDecoration;
      expect(decoration.color, isNull);
      expect((decoration.border as Border).top.color, const Color(0xFFE4E4E7));

      final outerBox = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(VeCard),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final outerDecoration = outerBox.decoration as BoxDecoration;
      expect(outerDecoration.color, isNull);
      expect(outerDecoration.boxShadow, isNotNull);

      await tester.tap(find.text('Tap me'));
      await tester.pump();
      expect(tapped, isTrue);
    });
  });

  group('MealAccentPalette tests', () {
    test('maps Spanish meal types accurately', () {
      final desayuno = MealAccentPalette.forMealType('Desayuno');
      expect(desayuno.accent, MealAccentPalette.breakfast);
      expect(desayuno.tint, MealAccentPalette.breakfast.withValues(alpha: 0.12));
      expect(desayuno.icon, Icons.wb_sunny_outlined);

      final almuerzo = MealAccentPalette.forMealType('Almuerzo');
      expect(almuerzo.accent, MealAccentPalette.lunch);
      expect(almuerzo.tint, MealAccentPalette.lunch.withValues(alpha: 0.12));
      expect(almuerzo.icon, Icons.restaurant_outlined);

      final cena = MealAccentPalette.forMealType('Cena');
      expect(cena.accent, MealAccentPalette.dinner);
      expect(cena.tint, MealAccentPalette.dinner.withValues(alpha: 0.12));
      expect(cena.icon, Icons.nightlight_round_outlined);

      final agua = MealAccentPalette.forMealType('Agua');
      expect(agua.accent, MealAccentPalette.water);
      expect(agua.tint, MealAccentPalette.water.withValues(alpha: 0.12));
      expect(agua.icon, Icons.water_drop_outlined);

      final snack = MealAccentPalette.forMealType('Snack');
      expect(snack.accent, MealAccentPalette.snack);
      expect(snack.tint, MealAccentPalette.snack.withValues(alpha: 0.12));
      expect(snack.icon, Icons.cookie_outlined);
    });

    test('maps English meal types accurately', () {
      expect(MealAccentPalette.forMealType('breakfast').accent, MealAccentPalette.breakfast);
      expect(MealAccentPalette.forMealType('lunch').accent, MealAccentPalette.lunch);
      expect(MealAccentPalette.forMealType('dinner').accent, MealAccentPalette.dinner);
      expect(MealAccentPalette.forMealType('water').accent, MealAccentPalette.water);
      expect(MealAccentPalette.forMealType('snack').accent, MealAccentPalette.snack);
    });

    test('normalizes whitespace, casing, merienda, and unknown fallback', () {
      final trimmedBreakfast = MealAccentPalette.forMealType('  DESAYUNO  ');
      expect(trimmedBreakfast.accent, MealAccentPalette.breakfast);

      final merienda = MealAccentPalette.forMealType('Merienda');
      expect(merienda.accent, MealAccentPalette.snack);
      expect(merienda.icon, Icons.cookie_outlined);

      final fallback = MealAccentPalette.forMealType('Otro');
      expect(fallback.accent, MealAccentPalette.snack);
      expect(fallback.tint, MealAccentPalette.snack.withValues(alpha: 0.12));
      expect(fallback.icon, Icons.cookie_outlined);
    });
  });

  group('AppTypography numeric tests', () {
    test('numeric includes FontFeature.tabularFigures()', () {
      final style = AppTypography.numeric(fontSize: 16);
      expect(style.fontFamily, AppTypography.family);
      expect(style.fontFeatures, contains(const FontFeature.tabularFigures()));
    });
  });
}
