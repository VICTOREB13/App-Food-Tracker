import 'package:alchemist/alchemist.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/fasting_tracker/fasting_tracker.controller.dart';
import 'package:food_tracker/features/fasting_tracker/fasting_tracker.model.dart';
import 'package:food_tracker/features/fasting_tracker/fasting_tracker.view.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class _GoldenFastingController extends ChangeNotifier
    implements FastingTrackerController {
  @override
  final bool isFastingActive;
  @override
  final double progressRatio;
  @override
  final KetosisPhase ketosisPhase;
  @override
  final String fastingDurationFormatted;
  @override
  final String remainingDurationFormatted;
  @override
  final double targetHours = 16.0;

  _GoldenFastingController({
    required this.isFastingActive,
    required this.progressRatio,
    required this.ketosisPhase,
    required this.fastingDurationFormatted,
    required this.remainingDurationFormatted,
  });

  @override
  Future<void> loadActiveFast() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _scenarioWrap({required ThemeData theme, required Widget child}) {
  return Localizations(
    locale: const Locale('en'),
    delegates: AppLocalizations.localizationsDelegates,
    child: Theme(
      data: theme,
      child: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: ColoredBox(
          color: theme.scaffoldBackgroundColor,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: child,
          ),
        ),
      ),
    ),
  );
}

Widget _compactCard() => FastingTrackerView(
      controller: _GoldenFastingController(
        isFastingActive: false,
        progressRatio: 0.0,
        ketosisPhase: KetosisPhase.anabolic,
        fastingDurationFormatted: '0h 0m',
        remainingDurationFormatted: '16h 0m',
      ),
    );

Widget _activeCard() => FastingTrackerView(
      controller: _GoldenFastingController(
        isFastingActive: true,
        progressRatio: 0.75,
        ketosisPhase: KetosisPhase.ketosis,
        fastingDurationFormatted: '12h 0m',
        remainingDurationFormatted: '4h 0m',
      ),
    );

void main() {
  group('FastingTrackerView Golden Tests', () {
    goldenTest(
      'renders compact and active states across light and dark themes',
      fileName: 'fasting_tracker_view',
      builder: () => GoldenTestGroup(
        scenarioConstraints: const BoxConstraints(maxWidth: 420),
        children: [
          GoldenTestScenario(
            name: 'light compact',
            child: _scenarioWrap(
              theme: AppTheme.lightTheme,
              child: _compactCard(),
            ),
          ),
          GoldenTestScenario(
            name: 'light active',
            child: _scenarioWrap(
              theme: AppTheme.lightTheme,
              child: _activeCard(),
            ),
          ),
          GoldenTestScenario(
            name: 'dark compact',
            child: _scenarioWrap(
              theme: AppTheme.darkTheme,
              child: _compactCard(),
            ),
          ),
          GoldenTestScenario(
            name: 'dark active',
            child: _scenarioWrap(
              theme: AppTheme.darkTheme,
              child: _activeCard(),
            ),
          ),
        ],
      ),
    );
  });
}
