import 'dart:io';
import 'package:alchemist/alchemist.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/platform/local_telemetry_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/settings_profile/widgets/diagnostics_telemetry_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/settings_group_card.dart';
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
  late LocalTelemetryService service;

  setUp(() {
    service = LocalTelemetryService(
      directoryProvider: () => throw const FileSystemException('disabled in golden test'),
      persistDebounce: const Duration(hours: 1),
    );
  });

  tearDown(() => service.disposeForTesting());

  group('SettingsGroupCard and DiagnosticsTelemetryCard Golden Tests', () {
    goldenTest(
      'renders diagnostics telemetry inside settings group in light and dark themes',
      fileName: 'settings_diagnostics',
      builder: () => GoldenTestGroup(
        scenarioConstraints: const BoxConstraints(maxWidth: 384),
        children: [
          GoldenTestScenario(
            name: 'light 360',
            child: _wrap(
              theme: AppTheme.lightTheme,
              child: SizedBox(
                width: 360,
                child: SettingsGroupCard(
                  title: 'DIAGNOSTICS',
                  children: [DiagnosticsTelemetryCard(embedded: true, service: service)],
                ),
              ),
            ),
          ),
          GoldenTestScenario(
            name: 'dark 360',
            child: _wrap(
              theme: AppTheme.darkTheme,
              child: SizedBox(
                width: 360,
                child: SettingsGroupCard(
                  title: 'DIAGNOSTICS',
                  children: [DiagnosticsTelemetryCard(embedded: true, service: service)],
                ),
              ),
            ),
          ),
          GoldenTestScenario(
            name: 'light 320',
            child: _wrap(
              theme: AppTheme.lightTheme,
              child: SizedBox(
                width: 320,
                child: SettingsGroupCard(
                  title: 'DIAGNOSTICS',
                  children: [DiagnosticsTelemetryCard(embedded: true, service: service)],
                ),
              ),
            ),
          ),
          GoldenTestScenario(
            name: 'dark 320',
            child: _wrap(
              theme: AppTheme.darkTheme,
              child: SizedBox(
                width: 320,
                child: SettingsGroupCard(
                  title: 'DIAGNOSTICS',
                  children: [DiagnosticsTelemetryCard(embedded: true, service: service)],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  });
}
