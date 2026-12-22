import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/features/dashboard/widgets/meal_section_card.dart';
import 'package:food_tracker/features/dashboard/widgets/meal_tile_card.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

Widget _wrapWithLocale(Widget child, {Locale locale = const Locale('es')}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

void main() {
  group('MealSectionCard Widget Tests', () {
    testWidgets('MealSectionCard without meals renders empty label without Divider', (tester) async {
      await tester.pumpWidget(
        _wrapWithLocale(
          MealSectionCard(
            mealType: 'Desayuno',
            meals: const [],
            onMealTap: (_) {},
            onAddMeal: () {},
          ),
        ),
      );

      expect(find.text('Desayuno'), findsOneWidget);
      expect(find.text('Sin registros en esta comida.'), findsOneWidget);
      expect(find.byType(Divider), findsNothing);
    });

    testWidgets('MealSectionCard with meals renders meal tiles without redundant dividing line', (tester) async {
      final sampleMeal = Meal(
        name: 'Arroz con Pollo',
        mealType: 'Almuerzo',
        calories: 585,
        protein: 38,
        carbs: 62,
        fat: 19,
      );

      await tester.pumpWidget(
        _wrapWithLocale(
          MealSectionCard(
            mealType: 'Almuerzo',
            meals: [sampleMeal],
            onMealTap: (_) {},
            onAddMeal: () {},
          ),
        ),
      );

      expect(find.text('Almuerzo'), findsOneWidget);
      expect(find.text('585 kcal'), findsOneWidget);
      expect(find.text('Arroz con Pollo'), findsOneWidget);
      expect(find.byType(MealTileCard), findsOneWidget);
      expect(find.text('585 kcal · 38g P · 62g C · 19g G'), findsOneWidget);
      // Ensures the redundant gray line above food items is removed for visual cohesion
      expect(find.byType(Divider), findsNothing);
    });

    testWidgets('MealTileCard uses F unit in English locale and shows notes', (tester) async {
      final sampleMeal = Meal(
        name: 'Chicken Bowl',
        mealType: 'Almuerzo',
        calories: 585,
        protein: 38,
        carbs: 62,
        fat: 19,
        notes: 'Extra avocado',
      );

      await tester.pumpWidget(
        _wrapWithLocale(
          MealSectionCard(
            mealType: 'Almuerzo',
            meals: [sampleMeal],
            onMealTap: (_) {},
            onAddMeal: () {},
          ),
          locale: const Locale('en'),
        ),
      );

      expect(find.text('585 kcal · 38g P · 62g C · 19g F'), findsOneWidget);
      expect(find.text('Extra avocado'), findsOneWidget);
      expect(find.byType(MealTileCard), findsOneWidget);
    });

    testWidgets('MealSectionCard fits 320dp viewport without overflow and handles tap', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Meal? tappedMeal;
      final sampleMeal = Meal(
        name: 'Salmón a la plancha con vegetales y quinoa',
        mealType: 'Cena',
        calories: 640,
        protein: 45,
        carbs: 48,
        fat: 28,
        notes: 'Sin aceite adicional',
      );

      await tester.pumpWidget(
        _wrapWithLocale(
          MealSectionCard(
            mealType: 'Cena',
            meals: [sampleMeal],
            onMealTap: (meal) => tappedMeal = meal,
            onAddMeal: () {},
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(MealTileCard));
      await tester.pump();
      expect(tappedMeal?.name, equals(sampleMeal.name));
    });
  });
}
