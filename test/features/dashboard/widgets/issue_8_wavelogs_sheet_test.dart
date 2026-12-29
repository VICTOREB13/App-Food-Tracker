import 'dart:async';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/services.dart' show MethodChannel, MissingPluginException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/dashboard/services/voice_audio_recorder_service.dart';
import 'package:food_tracker/features/dashboard/widgets/voice/waveform_painter.dart';
import 'package:food_tracker/features/dashboard/widgets/voice/wavelogs_bottom_sheet.dart';
import 'package:food_tracker/features/dashboard/widgets/voice_meal_recording_dialog.dart';
import 'package:food_tracker/features/food_entry/food_entry.controller.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import '../../../support/fake_secure_storage.dart';

class _FakeAudioVision extends Fake implements GeminiVisionService {
  Uint8List? receivedAudio;
  String? receivedMime;

  @override
  Future<MealAnalysisResult> analyzeSpeechMeal({
    required Uint8List audioBytes, String mimeType = 'audio/mp3',
    String? userNotes, String? overrideModel, String? pantryContext,
    String? thinkingLevel, int? maxOutputTokens, String language = 'es',
  }) async {
    receivedAudio = audioBytes;
    receivedMime = mimeType;
    return MealAnalysisResult(
      dishName: 'Pollo asado',
      items: [FoodItem(name: 'Pollo', estimatedGrams: 150, calories: 250, protein: 40, carbs: 0, fat: 9)],
      totalCalories: 250, totalProtein: 40, totalCarbs: 0, totalFat: 9, rawJson: '{}',
    );
  }
}

class _FakeSheetMealController extends Fake implements FoodEntryController {
  Meal? saved;
  @override DateTime get selectedDate => DateTime(2026, 12, 27);
  @override Future<void> upsertMeal(Meal meal) async => saved = meal;
}

class _FakeVoiceRecorder implements IVoiceAudioRecorder {
  final StreamController<double> amplitudeController =
      StreamController<double>.broadcast();
  final StreamController<Duration> elapsedController =
      StreamController<Duration>.broadcast();

  final bool _supportsNative;
  final Uint8List? _stopBytes;
  bool _recording = false;
  int startCount = 0;
  int stopCount = 0;
  int cancelCount = 0;
  int disposeCount = 0;

  _FakeVoiceRecorder({bool supportsNative = true, Uint8List? stopBytes})
      : _supportsNative = supportsNative,
        _stopBytes = stopBytes;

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
    return _stopBytes;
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

    test('PlatformChannelVoiceRecorder cancels native mic on dispose while active or pending', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('test.foodtracker/voice_leak');
      final invokedMethods = <String>[];
      final startCompleter = Completer<bool>();
      var deferStart = false;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        invokedMethods.add(call.method);
        if (call.method == 'start') {
          return deferStart ? startCompleter.future : true;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final activeRecorder = PlatformChannelVoiceRecorder(channel: channel);
      expect(await activeRecorder.start(), isTrue);
      activeRecorder.dispose();
      await pumpEventQueue();
      expect(invokedMethods, containsAllInOrder(['start', 'cancel']));

      invokedMethods.clear();
      deferStart = true;
      final pendingRecorder = PlatformChannelVoiceRecorder(channel: channel);
      final startFuture = pendingRecorder.start();
      pendingRecorder.dispose();
      startCompleter.complete(true);
      expect(await startFuture, isFalse);
      await pumpEventQueue();
      expect(invokedMethods, containsAllInOrder(['start', 'cancel']));
    });

    testWidgets('WavelogsBottomSheet retains recorded audio bytes and submits them to AI', (tester) async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
      SharedPreferences.setMockInitialValues({});
      final db = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (d, _) => DatabaseSchema.createPantryTable(d),
        ),
      );
      DatabaseService.instance.setDatabaseForTesting(db);
      final store = FakeSecureStorage()..data['gemini_api_key'] = 'gem-test-key';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(store));
      final mealCtrl = _FakeSheetMealController();
      FoodEntryController.setMockInstance(mealCtrl);
      addTearDown(() async {
        await DatabaseService.instance.closeForTesting();
        SecureStorageService.resetInstance();
        FoodEntryController.resetInstance();
      });

      final audioPayload = Uint8List.fromList([10, 20, 30, 40]);
      final recorder = _FakeVoiceRecorder(supportsNative: true, stopBytes: audioPayload);
      final vision = _FakeAudioVision();

      await tester.pumpWidget(
        wrapApp(
          theme: AppTheme.lightTheme,
          child: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showWavelogsBottomSheet(
                context,
                recorder: recorder,
                visionService: vision,
              ),
              child: const Text('Open Voice'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open Voice'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('wavelogs_record_toggle_button')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('wavelogs_record_toggle_button')));
      await tester.pump();
      expect(recorder.stopCount, equals(1));

      await tester.tap(find.text('Analizar con IA'));
      await tester.pumpAndSettle();

      expect(vision.receivedAudio, equals(audioPayload));
      expect(vision.receivedMime, equals('audio/m4a'));
      expect(mealCtrl.saved?.name, equals('Pollo asado'));
    });
  });
}
