import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_nutrition_notice_banner.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_sticky_action_dock.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

Widget _wrap(
  Widget child, {
  Locale locale = const Locale('es'),
  ThemeData? theme,
  bool asBottomBar = false,
}) {
  return MaterialApp(
    theme: theme ?? AppTheme.lightTheme,
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: asBottomBar
        ? Scaffold(body: const SizedBox.shrink(), bottomNavigationBar: child)
        : Scaffold(body: child),
  );
}

void main() {
  group('MealStickyActionDock & MealNutritionNoticeBanner Tests', () {
    testWidgets('Create mode shows register and cancel actions and fires callbacks', (tester) async {
      var saveCount = 0;
      var cancelCount = 0;

      await tester.pumpWidget(
        _wrap(
          MealStickyActionDock(
            isSaving: false,
            isEditing: false,
            onSave: () => saveCount++,
            onCancel: () => cancelCount++,
          ),
          asBottomBar: true,
        ),
      );

      expect(find.text('Registrar Comida'), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);

      await tester.tap(find.text('Registrar Comida'));
      await tester.tap(find.text('Cancelar'));
      await tester.pump();

      expect(saveCount, equals(1));
      expect(cancelCount, equals(1));
    });

    testWidgets('Edit mode shows update and delete actions and fires callbacks', (tester) async {
      var saveCount = 0;
      var deleteCount = 0;

      await tester.pumpWidget(
        _wrap(
          MealStickyActionDock(
            isSaving: false,
            isEditing: true,
            onSave: () => saveCount++,
            onDelete: () => deleteCount++,
            onCancel: () {},
          ),
          asBottomBar: true,
        ),
      );

      expect(find.text('Actualizar Comida'), findsOneWidget);
      expect(find.text('Eliminar'), findsOneWidget);
      expect(find.text('Cancelar'), findsNothing);

      await tester.tap(find.text('Actualizar Comida'));
      await tester.tap(find.text('Eliminar'));
      await tester.pump();

      expect(saveCount, equals(1));
      expect(deleteCount, equals(1));
    });

    testWidgets('Saving state shows spinner and disables save and delete taps', (tester) async {
      var saveCount = 0;
      var deleteCount = 0;

      await tester.pumpWidget(
        _wrap(
          MealStickyActionDock(
            isSaving: true,
            isEditing: true,
            onSave: () => saveCount++,
            onDelete: () => deleteCount++,
          ),
          asBottomBar: true,
        ),
      );

      expect(find.text('Guardando...'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.tap(find.text('Guardando...'));
      await tester.tap(find.text('Eliminar'));
      await tester.pump();

      expect(saveCount, equals(0));
      expect(deleteCount, equals(0));
    });

    testWidgets('Edit mode fits 320dp viewport without overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          MealStickyActionDock(
            isSaving: false,
            isEditing: true,
            onSave: () {},
            onDelete: () {},
          ),
          asBottomBar: true,
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Actualizar Comida'), findsOneWidget);
      expect(find.text('Eliminar'), findsOneWidget);
    });

    testWidgets('MealNutritionNoticeBanner renders in light and dark themes and hides below thresholds', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const MealNutritionNoticeBanner(calories: 950, fat: 50),
          theme: AppTheme.lightTheme,
        ),
      );

      expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
      expect(find.text('Alta densidad calórica y contenido graso en esta comida.'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const MealNutritionNoticeBanner(calories: 920, fat: 20),
          locale: const Locale('en'),
          theme: AppTheme.darkTheme,
        ),
      );

      expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
      expect(find.text('High caloric density in this meal (920 kcal).'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const MealNutritionNoticeBanner(calories: 500, fat: 15),
          theme: AppTheme.darkTheme,
        ),
      );

      expect(find.byIcon(Icons.info_outline_rounded), findsNothing);
    });
  });
}
