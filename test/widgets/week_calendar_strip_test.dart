import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/dashboard/widgets/week_calendar_strip.dart';

void main() {
  group('WeekCalendarStrip Widget Tests', () {
    testWidgets('renders 7 days of the week and handles day selection', (tester) async {
      DateTime? selected;
      final testDate = DateTime(2026, 9, 6); // Sunday

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WeekCalendarStrip(
              selectedDate: testDate,
              onDateSelected: (d) => selected = d,
            ),
          ),
        ),
      );

      // Verify weekdays abbreviations exist
      expect(find.text('L'), findsOneWidget);
      expect(find.text('M'), findsOneWidget);
      expect(find.text('X'), findsOneWidget);
      expect(find.text('J'), findsOneWidget);
      expect(find.text('V'), findsOneWidget);
      expect(find.text('S'), findsOneWidget);
      expect(find.text('D'), findsOneWidget);

      // Verify selected day 6 is visible
      expect(find.text('6'), findsOneWidget);

      // Tap on day 'D' (Sunday, day 6)
      await tester.tap(find.text('6'));
      await tester.pumpAndSettle();

      expect(selected, isNotNull);
      expect(selected!.day, equals(6));
    });

    testWidgets('renders light theme with tabular numerals, 5x5 success dot, and shadow',
        (tester) async {
      final testDate = DateTime(2026, 9, 6);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: WeekCalendarStrip(
              selectedDate: testDate,
              onDateSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dayText = tester.widget<Text>(find.text('6'));
      expect(
        dayText.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );

      final containers = tester.widgetList<Container>(
        find.descendant(
          of: find.byType(WeekCalendarStrip),
          matching: find.byType(Container),
        ),
      );
      final outerDecoration = containers.first.decoration as BoxDecoration;
      expect(outerDecoration.boxShadow, isNotNull);
      expect(outerDecoration.boxShadow, hasLength(1));

      final dots = containers.where(
        (c) => c.constraints?.maxWidth == 5 && c.constraints?.maxHeight == 5,
      );
      expect(dots, hasLength(7));
      expect(
        dots.where((c) => (c.decoration as BoxDecoration?)?.color == AppColors.success),
        hasLength(1),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders dark theme without shadow and highlights unselected today',
        (tester) async {
      final today = DateTime.now();
      final otherDayInWeek = today.weekday == 1
          ? today.add(const Duration(days: 1))
          : today.subtract(const Duration(days: 1));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: WeekCalendarStrip(
              selectedDate: otherDayInWeek,
              onDateSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final containers = tester.widgetList<Container>(
        find.descendant(
          of: find.byType(WeekCalendarStrip),
          matching: find.byType(Container),
        ),
      );
      final outerDecoration = containers.first.decoration as BoxDecoration;
      expect(outerDecoration.boxShadow, isNull);

      final dots = containers.where(
        (c) => c.constraints?.maxWidth == 5 && c.constraints?.maxHeight == 5,
      );
      expect(
        dots.where((c) => (c.decoration as BoxDecoration?)?.color == AppColors.primary),
        hasLength(1),
      );
      expect(
        dots.where((c) => (c.decoration as BoxDecoration?)?.color == AppColors.success),
        hasLength(1),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('fits 7 days cleanly at 320dp narrow viewport in light and dark themes',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Monday is Aug 31, guaranteeing two-digit day labels in Ahem test font
      final testDate = DateTime(2026, 9, 6);

      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: WeekCalendarStrip(
                selectedDate: testDate,
                onDateSelected: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('31'), findsOneWidget);
        expect(find.text('6'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
