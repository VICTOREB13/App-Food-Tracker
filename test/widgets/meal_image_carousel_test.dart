import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/food_entry/widgets/food_image_viewer_dialog.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_image_card.dart';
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
  group('Multi-image MealImageCard & FoodImageViewerScreen Carousel', () {
    late Directory tempDir;
    late File img1;
    late File img2;
    late File img3;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('meal_carousel_test_');
      img1 = File('${tempDir.path}/angle_1.jpg')..writeAsStringSync('a1');
      img2 = File('${tempDir.path}/angle_2.jpg')..writeAsStringSync('a2');
      img3 = File('${tempDir.path}/angle_3.jpg')..writeAsStringSync('a3');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    testWidgets('single image and duplicate extras keep non-carousel layout', (tester) async {
      _setViewport320(tester);
      await tester.pumpWidget(
        _wrap320(
          MealImageCard(
            imagePath: img1.path,
            extraImagePaths: [img1.path, '  '],
            dishName: 'Tostada',
            onPickImage: () {},
          ),
          theme: AppTheme.lightTheme,
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(PageView), findsNothing);
      expect(find.text('1/1'), findsNothing);
      expect(find.text('Inspeccionar comida'), findsOneWidget);
    });

    testWidgets('3-angle carousel renders at 320dp in light theme, swipes, and opens viewer at index', (tester) async {
      _setViewport320(tester);
      await tester.pumpWidget(
        _wrap320(
          MealImageCard(
            imagePath: img1.path,
            extraImagePaths: [img2.path, img3.path],
            dishName: 'Bowl 3D',
            onPickImage: () {},
          ),
          theme: AppTheme.lightTheme,
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(PageView), findsOneWidget);
      expect(find.text('1/3'), findsOneWidget);

      final inspectBtn = find.ancestor(
        of: find.text('Inspeccionar comida'),
        matching: find.byWidgetPredicate((w) => w is ElevatedButton),
      );
      final changeBtn = find.ancestor(
        of: find.text('Cambiar foto'),
        matching: find.byWidgetPredicate((w) => w is ElevatedButton),
      );
      expect(tester.getRect(inspectBtn).overlaps(tester.getRect(changeBtn)), isFalse);

      await tester.drag(find.byType(PageView), const Offset(-280, 0));
      await tester.pumpAndSettle();
      expect(find.text('2/3'), findsOneWidget);

      await tester.tap(find.text('Inspeccionar comida'));
      await tester.pumpAndSettle();

      expect(find.byType(FoodImageViewerScreen), findsOneWidget);
      expect(find.text('2 / 3'), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsWidgets);

      await tester.drag(
        find.descendant(of: find.byType(FoodImageViewerScreen), matching: find.byType(PageView)),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(FoodImageViewerScreen), findsNothing);
    });

    testWidgets('3-angle carousel renders cleanly at 320dp in dark theme', (tester) async {
      _setViewport320(tester);
      await tester.pumpWidget(
        _wrap320(
          MealImageCard(
            imagePath: img1.path,
            extraImagePaths: [img2.path, img3.path],
            dishName: 'Pasta',
            onPickImage: () {},
          ),
          theme: AppTheme.darkTheme,
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('1/3'), findsOneWidget);
    });
  });
}
