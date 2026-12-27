import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_animated_counter.dart';
import 'package:food_tracker/core/ui/components/ve_bounceable.dart';

double _contrastRatio(Color foreground, Color background) {
  final l1 = foreground.computeLuminance();
  final l2 = background.computeLuminance();
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

Future<BuildContext> _pumpThemedContext(
  WidgetTester tester,
  ThemeData theme,
) async {
  late BuildContext captured;
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      themeAnimationDuration: Duration.zero,
      home: Builder(
        builder: (context) {
          captured = context;
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return captured;
}

void main() {
  group('WCAG AA theme tokens', () {
    testWidgets('light mode text tokens pass AA on #FFFFFF and #F4F4F5', (
      tester,
    ) async {
      final context = await _pumpThemedContext(tester, AppTheme.lightTheme);
      const white = Color(0xFFFFFFFF);
      const subtle = Color(0xFFF4F4F5);

      for (final fg in [
        AppColors.textPrimary(context),
        AppColors.textSecondary(context),
        AppColors.textMuted(context),
      ]) {
        expect(_contrastRatio(fg, white), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(fg, subtle), greaterThanOrEqualTo(4.5));
      }

      expect(
        _contrastRatio(
          AppColors.aiText(context),
          AppColors.aiSurface(context),
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('dark mode text tokens pass AA on #121215 and #18181B', (
      tester,
    ) async {
      final context = await _pumpThemedContext(tester, AppTheme.darkTheme);
      const surface = Color(0xFF121215);
      const subtle = Color(0xFF18181B);

      for (final fg in [
        AppColors.textPrimary(context),
        AppColors.textSecondary(context),
        AppColors.textMuted(context),
      ]) {
        expect(_contrastRatio(fg, surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(fg, subtle), greaterThanOrEqualTo(4.5));
      }

      expect(
        _contrastRatio(
          AppColors.aiText(context),
          AppColors.aiSurface(context),
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('light mode textForAccent passes AA on #FFFFFF and #F4F4F5', (
      tester,
    ) async {
      final context = await _pumpThemedContext(tester, AppTheme.lightTheme);
      const white = Color(0xFFFFFFFF);
      const subtle = Color(0xFFF4F4F5);

      for (final accent in const [
        AppColors.protein,
        AppColors.carbs,
        AppColors.fat,
        AppColors.water,
        AppColors.caloriesFlame,
        AppColors.primary,
        AppColors.portion,
      ]) {
        final safeColor = AppColors.textForAccent(context, accent);
        expect(_contrastRatio(safeColor, white), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(safeColor, subtle), greaterThanOrEqualTo(4.5));
      }
    });

    testWidgets('ThemeManager.isEffectiveDark follows active Theme brightness', (
      tester,
    ) async {
      final lightContext = await _pumpThemedContext(tester, AppTheme.lightTheme);
      expect(ThemeManager.instance.isEffectiveDark(lightContext), isFalse);

      final darkContext = await _pumpThemedContext(tester, AppTheme.darkTheme);
      expect(ThemeManager.instance.isEffectiveDark(darkContext), isTrue);
    });

    test('light snackbar border matches dark snackbar surface', () {
      final shape =
          AppTheme.lightTheme.snackBarTheme.shape as RoundedRectangleBorder;
      expect(shape.side.color, const Color(0xFF27272A));
      expect(AppTheme.lightTheme.dialogTheme.backgroundColor, const Color(0xFFFFFFFF));
      expect(AppTheme.darkTheme.dialogTheme.backgroundColor, const Color(0xFF121215));
      expect(
        AppTheme.lightTheme.bottomSheetTheme.backgroundColor,
        const Color(0xFFFFFFFF),
      );
      expect(
        AppTheme.darkTheme.bottomSheetTheme.backgroundColor,
        const Color(0xFF121215),
      );
    });
  });

  group('UI primitives', () {
    testWidgets('VeAnimatedCounter rounds 1999.9 to 2000', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: VeAnimatedCounter(value: 1999.9),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2000'), findsOneWidget);
    });

    testWidgets('VeBounceable fires onTap once for pointer and semantics tap', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        var tapCount = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Scaffold(
                body: VeBounceable(
                  onTap: () => tapCount += 1,
                  child: const Text('Save'),
                ),
              ),
            ),
          ),
        );

        final semantics = tester.widget<Semantics>(
          find
              .descendant(
                of: find.byType(VeBounceable),
                matching: find.byType(Semantics),
              )
              .first,
        );
        expect(semantics.properties.button, isTrue);
        expect(semantics.properties.enabled, isTrue);
        expect(semantics.properties.onTap, isNotNull);

        await tester.tap(find.text('Save'));
        await tester.pump();
        expect(tapCount, equals(1));

        semantics.properties.onTap!();
        await tester.pump();
        expect(tapCount, equals(2));
      } finally {
        handle.dispose();
      }
    });

    test('filled AA action button backgrounds pass 4.5:1 with white text', () {
      expect(_contrastRatio(Colors.white, const Color(0xFFB91C1C)), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(Colors.white, const Color(0xFF047857)), greaterThanOrEqualTo(4.5));
    });
  });
}
