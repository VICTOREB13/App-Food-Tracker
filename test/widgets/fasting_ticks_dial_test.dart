import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/fasting_tracker/widgets/fasting_ticks_dial.dart';

void main() {
  group('FastingTicksDial Widget Tests', () {
    testWidgets('renders inactive 0% state in light and dark themes', (tester) async {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        final expectedMuted = theme.brightness == Brightness.dark
            ? const Color(0xFF71717A)
            : const Color(0xFFA1A1AA);

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            themeAnimationDuration: Duration.zero,
            home: const Scaffold(
              body: Center(
                child: FastingTicksDial(
                  size: 56,
                  progress: 0.0,
                  activeColor: AppColors.primary,
                  trackColor: Color(0xFF27272A),
                  icon: Icons.hourglass_empty_rounded,
                  isActive: false,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final dialFinder = find.byType(FastingTicksDial);
        expect(dialFinder, findsOneWidget);

        final sizedBox = tester.widget<SizedBox>(
          find.descendant(of: dialFinder, matching: find.byType(SizedBox)).first,
        );
        expect(sizedBox.width, equals(56.0));
        expect(sizedBox.height, equals(56.0));

        final icon = tester.widget<Icon>(
          find.descendant(of: dialFinder, matching: find.byType(Icon)),
        );
        expect(icon.icon, equals(Icons.hourglass_empty_rounded));
        expect(icon.color, equals(expectedMuted));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('renders active 50% and 100% states across light and dark themes',
        (tester) async {
      final cases = [
        (progress: 0.5, color: AppColors.primary, theme: AppTheme.lightTheme),
        (progress: 1.0, color: AppColors.success, theme: AppTheme.darkTheme),
      ];

      for (final testCase in cases) {
        await tester.pumpWidget(
          MaterialApp(
            theme: testCase.theme,
            home: Scaffold(
              body: Center(
                child: FastingTicksDial(
                  progress: testCase.progress,
                  activeColor: testCase.color,
                  trackColor: const Color(0xFF52525B),
                  icon: Icons.timer_outlined,
                ),
              ),
            ),
          ),
        );

        final dialFinder = find.byType(FastingTicksDial);
        final customPaint = tester.widget<CustomPaint>(
          find.descendant(of: dialFinder, matching: find.byType(CustomPaint)),
        );
        final painter = customPaint.painter as FastingTicksPainter;
        expect(painter.progress, equals(testCase.progress));
        expect(painter.activeColor, equals(testCase.color));
        expect(painter.isActive, isTrue);

        final icon = tester.widget<Icon>(
          find.descendant(of: dialFinder, matching: find.byType(Icon)),
        );
        expect(icon.icon, equals(Icons.timer_outlined));
        expect(icon.color, equals(testCase.color));
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('FastingTicksPainter shouldRepaint', () {
    const base = FastingTicksPainter(
      progress: 0.5,
      activeColor: AppColors.primary,
      trackColor: Color(0xFF27272A),
      isActive: true,
    );

    test('returns false when all properties match', () {
      const same = FastingTicksPainter(
        progress: 0.5,
        activeColor: AppColors.primary,
        trackColor: Color(0xFF27272A),
        isActive: true,
      );
      expect(base.shouldRepaint(same), isFalse);
    });

    test('returns true when progress, activeColor, trackColor, or isActive changes', () {
      const diffProgress = FastingTicksPainter(
        progress: 0.75,
        activeColor: AppColors.primary,
        trackColor: Color(0xFF27272A),
        isActive: true,
      );
      const diffActiveColor = FastingTicksPainter(
        progress: 0.5,
        activeColor: AppColors.success,
        trackColor: Color(0xFF27272A),
        isActive: true,
      );
      const diffTrackColor = FastingTicksPainter(
        progress: 0.5,
        activeColor: AppColors.primary,
        trackColor: Color(0xFFE4E4E7),
        isActive: true,
      );
      const diffIsActive = FastingTicksPainter(
        progress: 0.5,
        activeColor: AppColors.primary,
        trackColor: Color(0xFF27272A),
        isActive: false,
      );

      expect(base.shouldRepaint(diffProgress), isTrue);
      expect(base.shouldRepaint(diffActiveColor), isTrue);
      expect(base.shouldRepaint(diffTrackColor), isTrue);
      expect(base.shouldRepaint(diffIsActive), isTrue);
    });
  });
}
