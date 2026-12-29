import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/errors/failures.dart';
import 'package:food_tracker/core/errors/result.dart';
import 'package:food_tracker/core/interfaces/fasting_dao_interface.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/dashboard/widgets/fasting_window_bento_card.dart';
import 'package:food_tracker/features/fasting_tracker/widgets/fasting_ticks_dial.dart';
import 'package:material_ui/material_ui.dart';

class _FastingCardFakeDao implements IFastingDao {
  FastingLog? activeLog;

  @override
  Future<int> insertFastingLog(FastingLog log) async {
    if (log.isActive) activeLog = log;
    return 1;
  }

  @override
  Future<int> updateFastingLog(FastingLog log) async {
    activeLog = log.isActive ? log : null;
    return 1;
  }

  @override
  Future<int> deleteFastingLog(String id) async {
    if (activeLog?.id == id) activeLog = null;
    return 1;
  }

  @override
  Future<FastingLog?> getActiveFastingLog() async => activeLog;

  @override
  Future<List<FastingLog>> getAllFastingLogs() async => activeLog != null ? [activeLog!] : [];

  @override
  Future<FastingLog?> getFastingLogById(String id) async => activeLog?.id == id ? activeLog : null;

  @override
  Future<List<FastingLog>> getRecentFastingLogs({int limit = 10}) async =>
      activeLog != null ? [activeLog!] : [];

  @override
  Future<Result<int, DatabaseFailure>> insertFastingLogResult(FastingLog log) async {
    final id = await insertFastingLog(log);
    return Success(id);
  }

  @override
  Future<Result<FastingLog?, DatabaseFailure>> getActiveFastingLogResult() async =>
      Success(activeLog);

  @override
  Future<Result<List<FastingLog>, DatabaseFailure>> getAllFastingLogsResult() async =>
      Success(activeLog != null ? [activeLog!] : []);
}

void main() {
  group('FastingTicksDial Widget Tests', () {
    testWidgets('renders inactive 0% state in light and dark themes', (tester) async {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        final expectedMuted = theme.brightness == Brightness.dark
            ? const Color(0xFF94949E)
            : const Color(0xFF52525B);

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

    testWidgets('renders active 50% and 100% states across light and dark themes', (tester) async {
      final cases = [
        (progress: 0.5, color: AppColors.primary, theme: AppTheme.lightTheme),
        (progress: 1.0, color: AppColors.success, theme: AppTheme.darkTheme),
      ];

      for (final testCase in cases) {
        await tester.pumpWidget(
          MaterialApp(
            theme: testCase.theme,
            themeAnimationDuration: Duration.zero,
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
        await tester.pumpAndSettle();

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

  group('FastingWindowBentoCard Widget Tests', () {
    testWidgets('renders compact pill when inactive and expands on tap', (tester) async {
      final dao = _FastingCardFakeDao();
      final controller = FastingController(fastingDao: dao);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: FastingWindowBentoCard(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('fasting_bento_compact_pill')), findsOneWidget);
      expect(find.text('AYUNO INTERMITENTE'), findsOneWidget);
      expect(find.text('• Sin ayuno activo'), findsOneWidget);
      expect(find.byKey(const Key('fasting_compact_start_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('fasting_bento_compact_pill')));
      await tester.pumpAndSettle();

      expect(find.text('Inicia para dar seguimiento a tu ventana de comida'), findsOneWidget);
      expect(find.text('Iniciar'), findsWidgets);
    });

    testWidgets('renders fully expanded view when active fasting in progress', (tester) async {
      final dao = _FastingCardFakeDao();
      final now = DateTime.now();
      dao.activeLog = FastingLog(
        startTime: now.subtract(const Duration(hours: 4)),
        targetHours: 16.0,
        isActive: true,
      );
      final controller = FastingController(fastingDao: dao);
      await controller.init();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: FastingWindowBentoCard(controller: controller)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('AYUNO INTERMITENTE'), findsOneWidget);
      expect(find.text('En curso'), findsOneWidget);
      expect(find.text('Terminar'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });

    test('boundary validation: FastingLog clamps out-of-range targetHours', () {
      final invalid = FastingLog(targetHours: 0);
      final limit = FastingLog(targetHours: 999);
      expect(invalid.targetHours, equals(1.0));
      expect(limit.targetHours, equals(168.0));
    });
  });
}
