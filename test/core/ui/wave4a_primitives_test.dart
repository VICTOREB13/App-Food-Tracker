import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/confirmation_dialog.dart';
import 'package:food_tracker/core/ui/components/macro_indicator_chip.dart';
import 'package:food_tracker/core/ui/components/ve_bottom_sheet_scaffold.dart';
import 'package:food_tracker/core/ui/components/ve_dialog_header.dart';
import 'package:food_tracker/core/ui/components/ve_floating_bottom_dock.dart';
import 'package:food_tracker/core/utils/number_parser.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

Widget _wrap({
  required Widget child,
  ThemeData? theme,
  double viewInsetsBottom = 0,
}) {
  return MaterialApp(
    theme: theme ?? AppTheme.lightTheme,
    themeAnimationDuration: Duration.zero,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        viewInsets: EdgeInsets.only(bottom: viewInsetsBottom),
        disableAnimations: true,
      ),
      child: Scaffold(resizeToAvoidBottomInset: false, body: child),
    ),
  );
}

void main() {
  group('parseLocalizedDouble', () {
    test('normalizes commas, whitespace, and rejects invalid/non-finite inputs', () {
      expect(parseLocalizedDouble('12,5'), 12.5);
      expect(parseLocalizedDouble('12.5'), 12.5);
      expect(parseLocalizedDouble('  42,75  '), 42.75);
      expect(parseLocalizedDouble(''), isNull);
      expect(parseLocalizedDouble('   '), isNull);
      expect(parseLocalizedDouble('NaN'), isNull);
      expect(parseLocalizedDouble('Infinity'), isNull);
      expect(parseLocalizedDouble('-Infinity'), isNull);
      expect(parseLocalizedDouble('abc'), isNull);
    });
  });

  group('AppColors & AppTheme Wave 4A tokens', () {
    test('solid fills and theme tokens match WCAG AA contract', () {
      expect(AppColors.primaryFill, const Color(0xFFB91C1C));
      expect(AppColors.successFill, const Color(0xFF047857));
      expect(AppColors.aiFill, const Color(0xFF6D28D9));

      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        expect(theme.dialogTheme.elevation, 0);
        expect(
          (theme.dialogTheme.shape as RoundedRectangleBorder).borderRadius,
          const BorderRadius.all(Radius.circular(AppColors.cardRadius)),
        );
        expect(theme.bottomSheetTheme.elevation, 0);
        expect(
          (theme.bottomSheetTheme.shape as RoundedRectangleBorder).borderRadius,
          const BorderRadius.vertical(top: Radius.circular(AppColors.cardRadius)),
        );
        expect(theme.snackBarTheme.backgroundColor, const Color(0xFF18181B));
        expect(theme.snackBarTheme.contentTextStyle?.color, const Color(0xFFFAFAFA));
        expect(theme.chipTheme.selectedColor, AppColors.primaryFill);
        expect(
          theme.elevatedButtonTheme.style?.backgroundColor?.resolve({}),
          AppColors.primaryFill,
        );
        expect(
          theme.filledButtonTheme.style?.backgroundColor?.resolve({}),
          AppColors.primaryFill,
        );
      }
    });

    testWidgets('context-dependent warningText, cardShadow, and dockShadow adapt to theme', (tester) async {
      late Color lightWarning;
      late Color darkWarning;
      List<BoxShadow>? lightCardShadow;
      List<BoxShadow>? darkCardShadow;
      List<BoxShadow>? lightDockShadow;
      List<BoxShadow>? darkDockShadow;

      await tester.pumpWidget(_wrap(
        theme: AppTheme.lightTheme,
        child: Builder(builder: (context) {
          lightWarning = AppColors.warningText(context);
          lightCardShadow = AppColors.cardShadow(context);
          lightDockShadow = AppColors.dockShadow(context);
          return const SizedBox();
        }),
      ));
      await tester.pumpWidget(_wrap(
        theme: AppTheme.darkTheme,
        child: Builder(builder: (context) {
          darkWarning = AppColors.warningText(context);
          darkCardShadow = AppColors.cardShadow(context);
          darkDockShadow = AppColors.dockShadow(context);
          return const SizedBox();
        }),
      ));

      expect(lightWarning, const Color(0xFF92400E));
      expect(darkWarning, const Color(0xFFFCD34D));
      expect(lightCardShadow, isNotNull);
      expect(darkCardShadow, isNull);
      expect(lightDockShadow, isNotNull);
      expect(darkDockShadow, isNull);
    });
  });

  group('VeBottomSheetScaffold', () {
    testWidgets('renders 22dp top radius, 36x4 drag handle, keyboard inset, and >=48dp close button', (tester) async {
      var closed = false;
      await tester.pumpWidget(_wrap(
        viewInsetsBottom: 240,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: VeBottomSheetScaffold(
            title: 'Edit Goal',
            subtitle: 'Daily calorie target',
            onClose: () => closed = true,
            child: const Text('Body'),
          ),
        ),
      ));

      final sheetPadding = tester.widget<Padding>(
        find.descendant(
          of: find.byType(VeBottomSheetScaffold),
          matching: find.byType(Padding),
        ).first,
      );
      expect(sheetPadding.padding, const EdgeInsets.only(bottom: 240));

      final sheetContainer = tester.widget<Container>(
        find.descendant(
          of: find.byType(VeBottomSheetScaffold),
          matching: find.byType(Container),
        ).first,
      );
      final deco = sheetContainer.decoration as BoxDecoration;
      expect(
        deco.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(AppColors.cardRadius)),
      );

      final handleSize = tester.getSize(find.byKey(const ValueKey('ve_sheet_drag_handle')));
      expect(handleSize, const Size(36, 4));

      final closeFinder = find.byKey(const ValueKey('ve_sheet_close_button'));
      final closeSize = tester.getSize(closeFinder);
      expect(closeSize.width, greaterThanOrEqualTo(48));
      expect(closeSize.height, greaterThanOrEqualTo(48));

      await tester.tap(closeFinder);
      expect(closed, isTrue);
    });
  });

  group('VeDialogHeader & VeDialogSurface', () {
    testWidgets('renders flat 22dp surface, icon pill, title, and >=48dp close button', (tester) async {
      var closed = false;
      await tester.pumpWidget(_wrap(
        child: VeDialogSurface(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: VeDialogHeader(
              title: 'Log Weight',
              subtitle: 'Morning check-in',
              icon: Icons.monitor_weight_outlined,
              onClose: () => closed = true,
            ),
          ),
        ),
      ));

      final dialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(dialog.elevation, 0);
      expect(
        (dialog.shape as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(AppColors.cardRadius),
      );
      expect(find.text('Log Weight'), findsOneWidget);

      final closeFinder = find.byKey(const ValueKey('ve_dialog_close_button'));
      final closeSize = tester.getSize(closeFinder);
      expect(closeSize.width, greaterThanOrEqualTo(48));
      expect(closeSize.height, greaterThanOrEqualTo(48));

      await tester.tap(closeFinder);
      expect(closed, isTrue);
    });
  });

  group('VeFloatingBottomDock opaque & GPU-friendly', () {
    testWidgets('uses RepaintBoundary without BackdropFilter and keeps >=48dp targets', (tester) async {
      await tester.pumpWidget(_wrap(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: VeFloatingBottomDock(currentIndex: 0, onSelectTab: (_) {}),
        ),
      ));

      expect(
        find.descendant(
          of: find.byType(VeFloatingBottomDock),
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );
      expect(
        find.descendant(
          of: find.byType(VeFloatingBottomDock),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );

      for (var i = 0; i < 4; i++) {
        final size = tester.getSize(find.byKey(ValueKey('dock_tab_$i')));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
    });
  });

  group('MacroIndicatorChip AA & numeric polish', () {
    testWidgets('uses textForAccent for label and tabular figures for value', (tester) async {
      await tester.pumpWidget(_wrap(
        theme: AppTheme.lightTheme,
        child: const MacroIndicatorChip(
          label: 'P',
          value: '140g',
          accentColor: AppColors.protein,
        ),
      ));

      final labelText = tester.widget<Text>(find.text('P'));
      expect(labelText.style?.color, const Color(0xFF047857));

      final valueText = tester.widget<Text>(find.text('140g'));
      expect(valueText.style?.fontFamily, AppTypography.family);
      expect(
        valueText.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });
  });

  group('showVeConfirmationDialog', () {
    testWidgets('uses 22dp radius, elevation 0, minHeight 48, and primaryFill for destructive action', (tester) async {
      bool? result;
      await tester.pumpWidget(_wrap(
        child: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              result = await showVeConfirmationDialog(
                context,
                title: 'Delete item?',
                message: 'This action cannot be undone.',
                confirmLabel: 'Delete',
                cancelLabel: 'Cancel',
                isDestructive: true,
              );
            },
            child: const Text('Open'),
          ),
        ),
      ));

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final alert = tester.widget<AlertDialog>(find.byType(AlertDialog));
      expect(alert.elevation, 0);
      expect(
        (alert.shape as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(AppColors.cardRadius),
      );

      final deleteButton = find.widgetWithText(ElevatedButton, 'Delete');
      final cancelButton = find.widgetWithText(TextButton, 'Cancel');
      expect(tester.getSize(deleteButton).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(cancelButton).height, greaterThanOrEqualTo(48));

      final elevated = tester.widget<ElevatedButton>(deleteButton);
      expect(elevated.style?.backgroundColor?.resolve({}), AppColors.primaryFill);

      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });
  });
}
