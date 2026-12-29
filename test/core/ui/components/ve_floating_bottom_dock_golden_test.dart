import 'package:alchemist/alchemist.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_floating_bottom_dock.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap({required ThemeData theme, required Widget child}) {
  return Localizations(
    locale: const Locale('en'),
    delegates: AppLocalizations.localizationsDelegates,
    child: Theme(
      data: theme,
      child: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: ColoredBox(
          color: theme.scaffoldBackgroundColor,
          child: Padding(padding: const EdgeInsets.all(12), child: child),
        ),
      ),
    ),
  );
}

void main() {
  group('VeFloatingBottomDock Golden Tests', () {
    goldenTest(
      'renders opaque 4-tab dock across light/dark and 320/360dp',
      fileName: 've_floating_bottom_dock',
      builder: () => GoldenTestGroup(
        scenarioConstraints: const BoxConstraints(maxWidth: 384),
        children: [
          GoldenTestScenario(name: 'light today 360', child: _wrap(theme: AppTheme.lightTheme, child: SizedBox(width: 360, child: VeFloatingBottomDock(currentIndex: 0, onSelectTab: (_) {})))),
          GoldenTestScenario(name: 'dark metrics 360', child: _wrap(theme: AppTheme.darkTheme, child: SizedBox(width: 360, child: VeFloatingBottomDock(currentIndex: 1, onSelectTab: (_) {})))),
          GoldenTestScenario(name: 'light pantry 320', child: _wrap(theme: AppTheme.lightTheme, child: SizedBox(width: 320, child: VeFloatingBottomDock(currentIndex: 2, onSelectTab: (_) {})))),
          GoldenTestScenario(name: 'dark settings 320', child: _wrap(theme: AppTheme.darkTheme, child: SizedBox(width: 320, child: VeFloatingBottomDock(currentIndex: 3, onSelectTab: (_) {})))),
        ],
      ),
    );
  });
}
