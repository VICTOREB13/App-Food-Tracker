import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/dashboard/dashboard.controller.dart';
import 'package:food_tracker/features/food_entry/food_entry.controller.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.controller.dart';

class _MemStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> data = {};
  @override
  Future<String?> read({
    required String key, AppleOptions? iOptions, AndroidOptions? aOptions,
    LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions,
  }) async => data[key];
  @override
  Future<void> write({
    required String key, required String? value, AppleOptions? iOptions, AndroidOptions? aOptions,
    LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions,
  }) async {
    if (value != null) { data[key] = value; } else { data.remove(key); }
  }
  @override
  Future<void> delete({
    required String key, AppleOptions? iOptions, AndroidOptions? aOptions,
    LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions,
  }) async => data.remove(key);
}

class _ControlledImageProcessor extends Fake implements ImageProcessingService {
  final Directory dir;
  final List<int> compressDims = [];
  int saveCalls = 0;
  Uint8List? lastSavedBytes;
  Completer<void>? saveStarted;
  Completer<String>? saveGate;
  _ControlledImageProcessor(this.dir);

  @override
  Future<Uint8List> compressAndResizeAsync(
    Uint8List rawBytes, {int targetMaxDimension = 768, int quality = 74}
  ) async {
    compressDims.add(targetMaxDimension);
    return rawBytes;
  }

  @override
  Future<String> saveMealImage(
    Uint8List imageBytes, {String? mealType, DateTime? date, String? mealId, int? index, Directory? customDirectory}
  ) async {
    saveCalls++;
    lastSavedBytes = imageBytes;
    if (saveStarted != null && !saveStarted!.isCompleted) saveStarted!.complete();
    if (saveGate != null) return saveGate!.future;
    final file = File('${dir.path}/saved_$saveCalls.jpg');
    await file.writeAsBytes(imageBytes);
    return file.path;
  }
}

class _StubGate extends Fake implements DecisionGateService {
  DecisionGateResult next = const DecisionGateResult(
    isFood: true, imageQuality: 'high', dishComplexity: 'simple', mealCategory: 'lunch',
  );
  @override
  Future<DecisionGateResult> evaluatePhoto({required Uint8List photoBytes, String? userNotes}) async => next;
}

class _SpyVision extends Fake implements GeminiVisionService {
  int calls = 0;
  Uint8List? lastBytes;
  bool? lastHighDetail;
  @override
  Future<MealAnalysisResult> analyzeMealPhoto({
    required Uint8List rawImageBytes, String? userContext, String? overrideModel, String? overrideMasterPrompt,
    double? dishwareDiameterCm, double? dishDepthCm, String? dishShape, String? pantryContext,
    DecisionGateResult? precomputedDecision, bool skipDecisionGate = false, String? thinkingLevel,
    int? maxOutputTokens, String language = 'es', bool highDetail = false,
  }) async {
    calls++;
    lastBytes = rawImageBytes;
    lastHighDetail = highDetail;
    return MealAnalysisResult(
      dishName: 'Taco',
      items: [FoodItem(name: 'Pollo', estimatedGrams: 120, calories: 220, protein: 28, carbs: 10, fat: 8)],
      totalCalories: 220, totalProtein: 28, totalCarbs: 10, totalFat: 8, rawJson: '{}',
    );
  }
}

Uint8List _makeSolidJpeg(int width, int height) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final v = (x * 255 ~/ (width - 1)).clamp(0, 255);
      image.setPixelRgb(x, y, v, v, v);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 85));
}

void main() {
  group('Issue #73: AnalysisQueueService instant enqueue, precompressed reuse & presave race safety', () {
    late Directory tempDir;
    late Database db;
    late _ControlledImageProcessor processor;
    late _StubGate gate;
    late _SpyVision vision;

    setUpAll(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('queue_latency_test_');
      db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          singleInstance: false,
          onCreate: (d, _) => DatabaseSchema.createAllTables(d),
        ),
      );
      DatabaseService.instance.setDatabaseForTesting(db);
      FoodEntryController.resetInstance();
      DashboardController.resetInstance();
      final storage = _MemStorage()
        ..data['gemini_api_key'] = 'k'
        ..data['gemini_selected_model'] = 'gemini-3.8-flash'
        ..data['gemini_thinking_level'] = 'AUTO';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(storage));
      processor = _ControlledImageProcessor(tempDir);
      ImageProcessingService.setMockInstance(processor);
      SharedPreferences.setMockInitialValues({});
      await SettingsProfileController.instance.setLocale(const Locale('en'));

      gate = _StubGate();
      vision = _SpyVision();
      AnalysisQueueService.instance.clearAllTasksForTesting();
      AnalysisQueueService.instance.decisionGateOverride = gate;
      AnalysisQueueService.instance.visionFactoryOverride =
          ({required apiKey, required modelName, masterPrompt}) => vision;
    });

    tearDown(() async {
      AnalysisQueueService.instance.decisionGateOverride = null;
      AnalysisQueueService.instance.visionFactoryOverride = null;
      AnalysisQueueService.instance.clearAllTasksForTesting();
      SecureStorageService.resetInstance();
      ImageProcessingService.resetInstance();
      SettingsProfileController.resetInstance();
      FoodEntryController.resetInstance();
      DashboardController.resetInstance();
      await DatabaseService.instance.closeForTesting();
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    Future<void> waitSettled(AnalysisTask task) async {
      bool done(AnalysisStatus s) => s == AnalysisStatus.completed || s == AnalysisStatus.failed;
      if (done(task.status)) return;
      final c = Completer<void>();
      void l() { if (done(task.status) && !c.isCompleted) c.complete(); }
      AnalysisQueueService.instance.addListener(l);
      try { await c.future.timeout(const Duration(seconds: 5)); } finally { AnalysisQueueService.instance.removeListener(l); }
    }

    test('boundary & race: notifies synchronously with currentActiveTask before presave finishes and worker waits safely', () async {
      final service = AnalysisQueueService.instance;
      final saveStarted = Completer<void>();
      final saveGate = Completer<String>();
      processor.saveStarted = saveStarted;
      processor.saveGate = saveGate;

      var notifyCount = 0;
      String? activeIdOnFirstNotify;
      String? imagePathOnFirstNotify;
      void listener() {
        notifyCount++;
        if (notifyCount == 1) {
          activeIdOnFirstNotify = service.currentActiveTask?.id;
          imagePathOnFirstNotify = service.currentActiveTask?.imagePath;
        }
      }
      service.addListener(listener);

      final precompressed = Uint8List.fromList([0x01, 0x02, 0x03, 0x04, 0x05]);
      final enqueueFuture = service.enqueueMealAnalysis(
        rawImageBytes: Uint8List.fromList([0x10, 0x20, 0x30, 0x40, 0x50]),
        precompressedBytes: precompressed,
        imageDhash: 'deadbeef01234567',
        mealType: 'Almuerzo',
        date: DateTime(2026, 12, 29),
      );

      // Synchronously visible BEFORE awaiting enqueueFuture or disk presave.
      expect(notifyCount, equals(1));
      expect(service.currentActiveTask, isNotNull);
      expect(activeIdOnFirstNotify, equals(service.currentActiveTask!.id));
      expect(imagePathOnFirstNotify, isEmpty);
      expect(service.currentActiveTask!.imageDhash, equals('deadbeef01234567'));

      // Worker starts while presave is still blocked on saveGate and must wait safely.
      await saveStarted.future.timeout(const Duration(seconds: 5));
      expect(service.currentActiveTask?.status, isNot(equals(AnalysisStatus.failed)));
      expect(vision.calls, equals(0));

      final savedFile = File('${tempDir.path}/delayed_save.jpg')..writeAsBytesSync(precompressed);
      saveGate.complete(savedFile.path);

      final task = await enqueueFuture;
      await waitSettled(task);
      service.removeListener(listener);

      expect(task.status, equals(AnalysisStatus.completed));
      expect(task.imagePath, equals(savedFile.path));
      expect(processor.saveCalls, equals(1));
      expect(processor.lastSavedBytes, equals(precompressed));
      expect(processor.compressDims, isEmpty);
      expect(vision.calls, equals(1));
      expect(vision.lastBytes, equals(precompressed));
      expect(task.resultMeal?.imageDhash, equals('deadbeef01234567'));
      expect(task.resultMeal?.imagePath, equals(savedFile.path));
    });

    test('happy path: preserves high-detail 1024px upgrade while skipping 768px precompression', () async {
      gate.next = const DecisionGateResult(
        isFood: true, imageQuality: 'high', dishComplexity: 'complex', mealCategory: 'dinner',
      );
      final raw = Uint8List.fromList([0xAA, 0xBB, 0xCC, 0xDD, 0xEE]);
      final precompressed = Uint8List.fromList([0x01, 0x02, 0x03, 0x04, 0x05]);

      final task = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: raw,
        precompressedBytes: precompressed,
        imageDhash: '0123456789abcdef',
        mealType: 'Cena',
        date: DateTime(2026, 12, 29),
      );
      await waitSettled(task);

      expect(task.status, equals(AnalysisStatus.completed));
      expect(processor.compressDims, equals([1024]));
      expect(processor.lastSavedBytes, equals(precompressed));
      expect(vision.lastHighDetail, isTrue);
      expect(task.resultMeal?.imageDhash, equals('0123456789abcdef'));
    });

    test('edge: computes imageDhash in isolate when task.imageDhash is null', () async {
      final jpeg = _makeSolidJpeg(320, 240);
      final expectedHash = ImageQualityAnalyzer.analyzeBytes(jpeg)!.dHash;

      final task = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: jpeg,
        mealType: 'Desayuno',
        date: DateTime(2026, 12, 29),
      );
      await waitSettled(task);

      expect(task.status, equals(AnalysisStatus.completed));
      expect(task.imageDhash, equals(expectedHash));
      expect(task.resultMeal?.imageDhash, equals(expectedHash));
    });
  });
}