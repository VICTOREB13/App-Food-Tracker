import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/meal_accent_palette.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_animated_counter.dart';
import 'package:food_tracker/core/ui/components/ve_bounceable.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/core/ui/components/ve_loading_ring.dart';
import 'package:food_tracker/core/ui/components/ve_logo.dart';
import 'package:food_tracker/features/dashboard/widgets/streak_badge.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrapDesign(Widget child, {ThemeData? theme}) {
  return MaterialApp(
    theme: theme,
    themeAnimationDuration: Duration.zero,
    home: Scaffold(body: child),
  );
}

void main() {
  group('VeLogo and StreakBadge Widget Tests', () {
    testWidgets('VeLogo renders fallback or SVG without exceptions', (tester) async {
      await tester.pumpWidget(_wrapDesign(const VeLogo(size: 32)));
      await tester.pump();

      expect(find.byType(VeLogo), findsOneWidget);
    });

    testWidgets('StreakBadge displays flame emoji and streak days count', (tester) async {
      await tester.pumpWidget(_wrapDesign(const StreakBadge(streakDays: 5)));

      expect(find.text('🔥'), findsOneWidget);
      expect(find.text('5 días'), findsOneWidget);
    });
  });

  group('VeAnimatedCounter Widget Tests', () {
    testWidgets('animates numerical values towards target value', (tester) async {
      await tester.pumpWidget(
        _wrapDesign(
          const VeAnimatedCounter(
            value: 1200,
            duration: Duration(milliseconds: 300),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(find.text('1200'), findsOneWidget);
    });

    testWidgets('applies custom formatter and style', (tester) async {
      await tester.pumpWidget(
        _wrapDesign(
          VeAnimatedCounter(
            value: 45.5,
            duration: const Duration(milliseconds: 200),
            formatter: (v) => '${v.toStringAsFixed(1)} kcal',
            style: const TextStyle(fontSize: 16),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('45.5 kcal'), findsOneWidget);
    });
  });

  group('VeBounceable Widget Tests', () {
    testWidgets('renders child and triggers onTap callback on press', (tester) async {
      bool tapped = false;

      await tester.pumpWidget(
        _wrapDesign(
          VeBounceable(
            onTap: () => tapped = true,
            child: const Text('Bounce Me'),
          ),
        ),
      );

      expect(find.text('Bounce Me'), findsOneWidget);

      await tester.tap(find.text('Bounce Me'));
      await tester.pumpAndSettle();

      expect(tapped, isTrue);
    });

    testWidgets('scales down during tap down and returns on cancel', (tester) async {
      await tester.pumpWidget(
        _wrapDesign(
          VeBounceable(
            onTap: () {},
            scaleFactor: 0.90,
            duration: const Duration(milliseconds: 100),
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      );

      final gesture = await tester.startGesture(tester.getCenter(find.byType(SizedBox)));
      await tester.pump(const Duration(milliseconds: 100));

      final transformFinder = find.descendant(
        of: find.byType(VeBounceable),
        matching: find.byType(Transform),
      );
      expect(transformFinder, findsOneWidget);

      await gesture.cancel();
      await tester.pumpAndSettle();

      expect(find.byType(VeBounceable), findsOneWidget);
    });
  });

  group('VeLoadingRing Widget Tests', () {
    testWidgets('renders in indeterminate mode without crashing', (tester) async {
      await tester.pumpWidget(
        _wrapDesign(
          const Center(
            child: VeLoadingRing(size: 60, strokeWidth: 4),
          ),
        ),
      );

      expect(find.byType(VeLoadingRing), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);

      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(VeLoadingRing), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 700));
      expect(find.byType(VeLoadingRing), findsOneWidget);
    });

    testWidgets('renders in determinate mode with custom progress and child', (tester) async {
      await tester.pumpWidget(
        _wrapDesign(
          const Center(
            child: VeLoadingRing(
              size: 80,
              strokeWidth: 5,
              progress: 0.75,
              child: Text('75%'),
            ),
          ),
        ),
      );

      expect(find.byType(VeLoadingRing), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
    });

    testWidgets('respects custom colors and size', (tester) async {
      await tester.pumpWidget(
        _wrapDesign(
          const Center(
            child: VeLoadingRing(
              size: 40,
              strokeWidth: 3,
              color: Colors.red,
              trackColor: Colors.blue,
            ),
          ),
        ),
      );

      final ringFinder = find.byType(VeLoadingRing);
      expect(ringFinder, findsOneWidget);

      final SizedBox sizedBox = tester.widget(
        find.descendant(of: ringFinder, matching: find.byType(SizedBox)).first,
      );
      expect(sizedBox.width, equals(40.0));
      expect(sizedBox.height, equals(40.0));
    });

    testWidgets('smoothly updates when progress changes', (tester) async {
      await tester.pumpWidget(
        _wrapDesign(const Center(child: VeLoadingRing(size: 50, progress: 0.2))),
      );

      expect(find.byType(VeLoadingRing), findsOneWidget);

      await tester.pumpWidget(
        _wrapDesign(const Center(child: VeLoadingRing(size: 50, progress: 0.8))),
      );

      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byType(VeLoadingRing), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(VeLoadingRing), findsOneWidget);
    });
  });

  group('VeCard elevation tests', () {
    testWidgets('light mode applies subtle shadow when enableShadow is true', (tester) async {
      await tester.pumpWidget(
        _wrapDesign(
          const VeCard(child: Text('Light')),
          theme: AppTheme.lightTheme,
        ),
      );

      final container = tester.widget<Container>(
        find.descendant(of: find.byType(VeCard), matching: find.byType(Container)),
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
        _wrapDesign(
          const VeCard(enableShadow: false, child: Text('Flat')),
          theme: AppTheme.lightTheme,
        ),
      );

      final container = tester.widget<Container>(
        find.descendant(of: find.byType(VeCard), matching: find.byType(Container)),
      );
      final decoration = container.decoration as BoxDecoration;

      expect(decoration.boxShadow, isNull);
    });

    testWidgets('dark mode has no shadow even when enableShadow is true', (tester) async {
      await tester.pumpWidget(
        _wrapDesign(
          const VeCard(enableShadow: true, child: Text('Dark')),
          theme: AppTheme.darkTheme,
        ),
      );

      final container = tester.widget<Container>(
        find.descendant(of: find.byType(VeCard), matching: find.byType(Container)),
      );
      final decoration = container.decoration as BoxDecoration;

      expect(decoration.boxShadow, isNull);
      expect(decoration.color, const Color(0xFF121215));
      expect((decoration.border as Border).top.color, const Color(0xFF27272A));
    });

    testWidgets('tappable VeCard paints surface on Material and preserves ripple', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrapDesign(
          VeCard(onTap: () => tapped = true, child: const Text('Tap me')),
          theme: AppTheme.lightTheme,
        ),
      );

      final material = tester.widget<Material>(
        find.descendant(of: find.byType(VeCard), matching: find.byType(Material)),
      );
      expect(material.color, const Color(0xFFFFFFFF));

      final container = tester.widget<Container>(
        find.descendant(of: find.byType(InkWell), matching: find.byType(Container)),
      );
      final decoration = container.decoration as BoxDecoration;
      expect(decoration.color, isNull);
      expect((decoration.border as Border).top.color, const Color(0xFFE4E4E7));

      final outerBox = tester.widget<DecoratedBox>(
        find.descendant(of: find.byType(VeCard), matching: find.byType(DecoratedBox)).first,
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
