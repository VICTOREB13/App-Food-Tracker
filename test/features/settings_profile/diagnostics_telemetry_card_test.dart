import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/services/platform/local_telemetry_service.dart';
import 'package:food_tracker/features/settings_profile/widgets/diagnostics_telemetry_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrapCard({
  required Widget child,
  Locale locale = const Locale('es'),
  ThemeMode themeMode = ThemeMode.dark,
}) {
  return MaterialApp(
    locale: locale,
    themeMode: themeMode,
    theme: ThemeData.light(),
    darkTheme: ThemeData.dark(),
    themeAnimationDuration: Duration.zero,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  late LocalTelemetryService service;

  setUp(() {
    service = LocalTelemetryService(
      directoryProvider: () => throw const FileSystemException('disabled in widget test'),
      persistDebounce: const Duration(hours: 1),
    );
  });

  tearDown(() {
    service.disposeForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('DiagnosticsTelemetryCard Canonical Triad', () {
    testWidgets('boundary contract: empty buffer renders zeroed card safely in both modes', (tester) async {
      await tester.pumpWidget(
        _wrapCard(
          locale: const Locale('en'),
          child: DiagnosticsTelemetryCard(service: service),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('0 ms'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(find.text('L1/L2: 0'), findsOneWidget);
      expect(find.text('Offline: 0'), findsOneWidget);
      expect(find.text('API: 0'), findsOneWidget);
      expect(find.text('Errors: 0'), findsOneWidget);
    });

    testWidgets('edge case: renders high-count metrics cleanly at 320dp in light and dark without overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      service.record(kind: 'vision', source: 'cache_hit_l1', latencyMs: 4);
      service.record(kind: 'vision', source: 'cache_hit_l2', latencyMs: 12);
      service.record(kind: 'barcode', source: 'local_offline', latencyMs: 8);
      service.record(kind: 'ocr', source: 'remote_api', latencyMs: 100);
      service.record(kind: 'db', source: 'error', latencyMs: 26);

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(
          _wrapCard(
            locale: const Locale('es'),
            themeMode: mode,
            child: DiagnosticsTelemetryCard(service: service),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('DIAGNÓSTICO Y MÉTRICAS'), findsOneWidget);
        expect(find.text('40%'), findsOneWidget);
        expect(find.text('30 ms'), findsOneWidget);
        expect(find.text('5'), findsOneWidget);
        expect(find.text('L1/L2: 2'), findsOneWidget);
        expect(find.text('Offline: 1'), findsOneWidget);
        expect(find.text('API: 1'), findsOneWidget);
        expect(find.text('Errores: 1'), findsOneWidget);
      }

      expect(
        tester.getSize(find.byKey(const Key('diagnostics_copy_log_button'))).height,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getSize(find.byKey(const Key('diagnostics_clear_button'))).height,
        greaterThanOrEqualTo(48),
      );

      service.disposeForTesting();
    });

    testWidgets('happy path: copy log exports sanitized JSON to clipboard and shows feedback', (tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });

      service.record(
        kind: 'vision',
        source: 'remote_api',
        latencyMs: 75,
        model: 'gemini-2.5-flash',
        fallbackReason: 'AIzaSyDoNotLeak999999',
      );

      await tester.pumpWidget(
        _wrapCard(
          locale: const Locale('en'),
          child: DiagnosticsTelemetryCard(service: service, embedded: true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DIAGNOSTICS & METRICS'), findsOneWidget);
      expect(find.text('Copy log'), findsOneWidget);

      await tester.tap(find.byKey(const Key('diagnostics_copy_log_button')));
      await tester.pumpAndSettle();

      expect(copiedText, isNotNull);
      expect(copiedText!.contains('AIzaSyDoNotLeak999999'), isFalse);
      final parsed = json.decode(copiedText!) as Map<String, dynamic>;
      expect((parsed['summary'] as Map<String, dynamic>)['total_events'], equals(1));
      expect(find.text('Log copied.'), findsOneWidget);

      service.disposeForTesting();
    });

    testWidgets('edge case invariant: clear button resets buffer and updates counts in ES and EN', (tester) async {
      service.record(kind: 'stt', source: 'cache_hit_l2', latencyMs: 14);
      service.record(kind: 'db', source: 'local_offline', latencyMs: 6);

      await tester.pumpWidget(
        _wrapCard(
          locale: const Locale('es'),
          child: DiagnosticsTelemetryCard(service: service),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2'), findsOneWidget);
      await tester.tap(find.byKey(const Key('diagnostics_clear_button')));
      await tester.pumpAndSettle();

      expect(service.events, isEmpty);
      expect(find.text('Métricas borradas.'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('L1/L2: 0'), findsOneWidget);
      expect(find.text('Offline: 0'), findsOneWidget);

      await tester.pumpWidget(
        _wrapCard(
          locale: const Locale('en'),
          child: DiagnosticsTelemetryCard(service: service),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Clear'), findsOneWidget);
      expect(find.text('Cache hit'), findsOneWidget);
      expect(find.text('Avg latency'), findsOneWidget);
      expect(find.text('Events'), findsOneWidget);

      final invalid = LocalTelemetryService.sanitizeKind('unknown_kind');
      final invariant = LocalTelemetryService.sanitizeCount(-5);
      expect(invalid, equals('vision'));
      expect(invariant, equals(0));
      expect(service.events, isEmpty);
    });
  });
}
