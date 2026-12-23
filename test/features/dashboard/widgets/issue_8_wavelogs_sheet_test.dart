import 'dart:async';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/services.dart' show MethodChannel, MissingPluginException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/dashboard/services/voice_audio_recorder_service.dart';
import 'package:food_tracker/features/dashboard/widgets/voice/waveform_painter.dart';
import 'package:food_tracker/features/dashboard/widgets/voice/wavelogs_bottom_sheet.dart';
import 'package:food_tracker/features/dashboard/widgets/voice_meal_recording_dialog.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

class _FakeVoiceRecorder implements IVoiceAudioRecorder {
  final StreamController<double> amplitudeController =
      StreamController<double>.broadcast();
  final StreamController<Duration> elapsedController =
      StreamController<Duration>.broadcast();

  final bool _supportsNative;
  bool _recording = false;
  int startCount = 0;
  int stopCount = 0;
  int cancelCount = 0;
  int disposeCount = 0;

  _FakeVoiceRecorder({bool supportsNative = true})
      : _supportsNative = supportsNative;

  @override
  Stream<double> get amplitudeStream => amplitudeController.stream;

  @override
  Stream<Duration> get elapsedStream => elapsedController.stream;

  @override
  bool get isRecording => _recording;

  @override
  bool get supportsNativeCapture => _supportsNative;

  @override
  Future<bool> start() async {
    startCount += 1;
    _recording = true;
    return true;
  }

  @override
  Future<Uint8List?> stop() async {
    stopCount += 1;
    _recording = false;
    return null;
  }

  @override
  Future<void> cancel() async {
    cancelCount += 1;
    _recording = false;
  }

  @override
  void dispose() {
    disposeCount += 1;
    _recording = false;
    if (!amplitudeController.isClosed) amplitudeController.close();
    if (!elapsedController.isClosed) elapsedController.close();
  }
}

void main() {
  Widget wrapApp({
    required Widget child,
    required ThemeData theme,
    Locale locale = const Locale('es'),
    bool disableAnimations = true,
  }) {
    return MaterialApp(
      theme: theme,
      themeAnimationDuration: Duration.zero,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Scaffold(body: child),
      ),
    );
  }

  group('Issue #8 WavelogsBottomSheet', () {
    testWidgets('toggles start/stop, updates live chronometer, and disposes recorder',
        (tester) async {
      final recorder = _FakeVoiceRecorder(supportsNative: true);

      await tester.pumpWidget(
        wrapApp(
          theme: AppTheme.lightTheme,
          child: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showVoiceMealRecordingDialog(
                context,
                recorder: recorder,
              ),
              child: const Text('Open Sheet'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Listo para grabar'), findsOneWidget);
      expect(find.text('00:00'), findsOneWidget);
      expect(find.text('Grabar'), findsOneWidget);
      expect(
        find.text('Audio nativo no disponible. Escribe o usa dictado del teclado.'),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('wavelogs_record_toggle_button')));
      await tester.pump();

      expect(recorder.startCount, equals(1));
      expect(find.text('Grabando audio'), findsOneWidget);
      expect(find.text('Detener'), findsOneWidget);

      recorder.elapsedController.add(const Duration(seconds: 5));
      recorder.amplitudeController.add(0.82);
      await tester.pump();

      expect(find.text('00:05'), findsOneWidget);

      await tester.tap(find.byKey(const Key('wavelogs_record_toggle_button')));
      await tester.pump();

      expect(recorder.stopCount, equals(1));
      expect(find.text('Listo para grabar'), findsOneWidget);
      expect(find.text('Grabar'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(recorder.disposeCount, equals(1));
      expect(recorder.amplitudeController.isClosed, isTrue);
      expect(recorder.elapsedController.isClosed, isTrue);
    });

    testWidgets('shows honest fallback notice when native capture is unavailable',
        (tester) async {
      final recorder = _FakeVoiceRecorder(supportsNative: false);

      await tester.pumpWidget(
        wrapApp(
          theme: AppTheme.darkTheme,
          locale: const Locale('en'),
          child: WavelogsBottomSheet(recorder: recorder),
        ),
      );
      await tester.pump();

      expect(
        find.text('Mic audio unavailable. Type or use keyboard dictation.'),
        findsOneWidget,
      );
      expect(find.text('Ready to record'), findsOneWidget);
      expect(find.text('Record'), findsOneWidget);
      expect(find.text('Analyze with AI'), findsOneWidget);
    });

    testWidgets('renders RepaintBoundary waveform with disableAnimations and semantics',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final recorder = _FakeVoiceRecorder(supportsNative: true);
        await tester.pumpWidget(
          wrapApp(
            theme: AppTheme.darkTheme,
            disableAnimations: true,
            child: WavelogsBottomSheet(recorder: recorder),
          ),
        );
        await tester.pump();

        expect(
          find.descendant(
            of: find.byType(WavelogsWaveform),
            matching: find.byType(RepaintBoundary),
          ),
          findsOneWidget,
        );
        final customPaint = tester.widget<CustomPaint>(
          find.descendant(
            of: find.byType(WavelogsWaveform),
            matching: find.byType(CustomPaint),
          ),
        );
        final painter = customPaint.painter! as WaveformPainter;
        expect(painter.calmStatic, isTrue);
        expect(tester.takeException(), isNull);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('renders cleanly at 320dp in light and dark themes with zero overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final isDark in [false, true]) {
        final recorder = _FakeVoiceRecorder(supportsNative: false);
        await tester.pumpWidget(
          wrapApp(
            theme: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
            locale: const Locale('es'),
            child: WavelogsBottomSheet(
              key: ValueKey('sheet_$isDark'),
              recorder: recorder,
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.byType(ChoiceChip), findsNWidgets(4));

        final closeButtonSize = tester.getSize(
          find.ancestor(
            of: find.byIcon(Icons.close),
            matching: find.byType(SizedBox),
          ).first,
        );
        expect(closeButtonSize.width, greaterThanOrEqualTo(48.0));
        expect(closeButtonSize.height, greaterThanOrEqualTo(48.0));
      }
    });

    test('PlatformChannelVoiceRecorder degrades safely without native plugin', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('test.foodtracker/voice_missing');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw MissingPluginException('No handler for ${call.method}');
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final recorder = PlatformChannelVoiceRecorder(channel: channel);
      expect(recorder.supportsNativeCapture, isFalse);

      final started = await recorder.start();
      expect(started, isTrue);
      expect(recorder.supportsNativeCapture, isFalse);
      expect(recorder.isRecording, isTrue);

      final bytes = await recorder.stop();
      expect(bytes, isNull);
      expect(recorder.isRecording, isFalse);

      await recorder.cancel();
      recorder.dispose();
      recorder.dispose();
    });
  });
}
