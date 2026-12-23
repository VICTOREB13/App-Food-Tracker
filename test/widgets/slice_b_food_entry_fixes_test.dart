import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/dashboard/widgets/meal_tile_card.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_image_card.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_micronutrient_chips_row.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

Widget _wrap320(Widget child, {required ThemeData theme}) {
  return MaterialApp(
    theme: theme,
    themeAnimationDuration: Duration.zero,
    locale: const Locale('es'),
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

void _setViewport320(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('Slice B food_entry & MealTileCard fixes', () {
    testWidgets('MealMicronutrientChipsRow wraps at 320dp in light theme', (tester) async {
      _setViewport320(tester);

      await tester.pumpWidget(
        _wrap320(
          const MealMicronutrientChipsRow(
            fiber: 12.5,
            sodium: 1450,
            sugar: 24.8,
          ),
          theme: AppTheme.lightTheme,
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(Wrap), findsOneWidget);
      expect(find.text('Fibra: '), findsOneWidget);
      expect(find.text('12.5g'), findsOneWidget);
      expect(find.text('Sodio: '), findsOneWidget);
      expect(find.text('1450mg'), findsOneWidget);
      expect(find.text('Azúcar: '), findsOneWidget);
      expect(find.text('24.8g'), findsOneWidget);
    });

    testWidgets('MealMicronutrientChipsRow wraps at 320dp in dark theme', (tester) async {
      _setViewport320(tester);

      await tester.pumpWidget(
        _wrap320(
          const MealMicronutrientChipsRow(
            fiber: 12.5,
            sodium: 1450,
            sugar: 24.8,
          ),
          theme: AppTheme.darkTheme,
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(Wrap), findsOneWidget);
      expect(find.text('Fibra: '), findsOneWidget);
      expect(find.text('Sodio: '), findsOneWidget);
      expect(find.text('Azúcar: '), findsOneWidget);
    });

    testWidgets('MealTileCard renders at 320dp without IntrinsicHeight and fires onTap', (tester) async {
      _setViewport320(tester);
      var tapped = false;
      Color? expectedSurface;
      final meal = Meal(
        name: 'Salmón con quinoa y vegetales salteados',
        mealType: 'Cena',
        calories: 640,
        protein: 45,
        carbs: 48,
        fat: 28,
        notes: 'Porción estándar',
      );

      await tester.pumpWidget(
        _wrap320(
          Builder(
            builder: (context) {
              expectedSurface = AppColors.surface(context);
              return MealTileCard(
                meal: meal,
                onTap: () => tapped = true,
              );
            },
          ),
          theme: AppTheme.lightTheme,
        ),
      );

      expect(tester.takeException(), isNull);
      final tile = find.byType(MealTileCard);
      expect(find.descendant(of: tile, matching: find.byType(IntrinsicHeight)), findsNothing);

      final inkWell = find.descendant(of: tile, matching: find.byType(InkWell));
      expect(inkWell, findsOneWidget);

      final tileMaterials = find.descendant(of: tile, matching: find.byType(Material));
      expect(tileMaterials, findsOneWidget);

      final material = tester.widget<Material>(
        find.ancestor(of: inkWell, matching: find.byType(Material)).first,
      );
      expect(material.color, equals(expectedSurface));

      await tester.tap(tile);
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('MealImageCard renders at 320dp with empty image path', (tester) async {
      _setViewport320(tester);

      await tester.pumpWidget(
        _wrap320(
          MealImageCard(
            imagePath: '',
            onPickImage: () {},
          ),
          theme: AppTheme.lightTheme,
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Sin imagen del plato'), findsOneWidget);
      expect(find.text('Tomar foto'), findsOneWidget);
      expect(find.text('Inspeccionar comida'), findsNothing);
    });

    testWidgets('MealImageCard renders at 320dp with invalid path without button overlap', (tester) async {
      _setViewport320(tester);

      await tester.pumpWidget(
        _wrap320(
          MealImageCard(
            imagePath: '/nonexistent/path/missing_meal.jpg',
            dishName: 'Pollo',
            onPickImage: () {},
          ),
          theme: AppTheme.darkTheme,
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final inspectBtn = find.ancestor(
        of: find.text('Inspeccionar comida'),
        matching: find.byWidgetPredicate((w) => w is ElevatedButton),
      );
      final changeBtn = find.ancestor(
        of: find.text('Cambiar foto'),
        matching: find.byWidgetPredicate((w) => w is ElevatedButton),
      );
      expect(inspectBtn, findsOneWidget);
      expect(changeBtn, findsOneWidget);
      expect(tester.getRect(inspectBtn).overlaps(tester.getRect(changeBtn)), isFalse);
    });
  });
}
