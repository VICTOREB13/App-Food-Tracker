import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/food_entry.controller.dart';
import 'package:food_tracker/features/food_entry/models/calibrated_dishware.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_service.dart';
import 'package:food_tracker/features/food_entry/services/correction_memory_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.controller.dart';

class _FakeStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> data = {};
  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => data[key];
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value != null) {
      data[key] = value;
    } else {
      data.remove(key);
    }
  }
  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => data.remove(key);
}

class _FakeImageProcessor extends Fake implements ImageProcessingService {
  final Directory dir;
  final List<int> requestedDimensions = [];
  int count = 0;
  _FakeImageProcessor(this.dir);

  @override
  Future<Uint8List> compressAndResizeAsync(Uint8List rawBytes, {int targetMaxDimension = 768, int quality = 85}) async {
    requestedDimensions.add(targetMaxDimension);
    return rawBytes;
  }

  @override
  Future<String> saveMealImage(Uint8List imageBytes, {String? mealType, DateTime? date, String? mealId, int? index, Directory? customDirectory}) async {
    final file = File('${dir.path}/meal_${++count}.jpg');
    await file.writeAsBytes(imageBytes);
    return file.path;
  }
}

class _FakeDecisionGate extends Fake implements DecisionGateService {
  int evaluateCalls = 0;
  DecisionGateResult nextResult = const DecisionGateResult(
    isFood: true,
    imageQuality: 'high',
    dishComplexity: 'complex',
    mealCategory: 'lunch',
  );

  @override
  Future<DecisionGateResult> evaluatePhoto({required Uint8List photoBytes, String? userNotes, Uint8List? gateImageBytes, String? gateImagePath}) async {
    evaluateCalls++;
    return nextResult;
  }
}

class _FakeVisionService extends Fake implements GeminiVisionService {
  int photoCalls = 0;
  int videoCalls = 0;
  DecisionGateResult? lastPrecomputed;
  double? lastDiameter, lastDepth;
  String? lastShape, lastPantry, lastThinking, lastLanguage, lastUserContext;
  int? lastMaxTokens;
  int lastFramesCount = 0;
  bool nextFailOpen = false;
  String? nextFailOpenReason;

  @override
  Future<MealAnalysisResult> analyzeMealPhoto({
    required Uint8List rawImageBytes,
    String? userContext,
    String? overrideModel,
    String? overrideMasterPrompt,
    double? dishwareDiameterCm,
    double? dishDepthCm,
    String? dishShape,
    String? pantryContext,
    DecisionGateResult? precomputedDecision,
    bool skipDecisionGate = false,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
    bool highDetail = false,
  }) async {
    photoCalls++;
    lastPrecomputed = precomputedDecision;
    lastDiameter = dishwareDiameterCm;
    lastDepth = dishDepthCm;
    lastShape = dishShape;
    lastPantry = pantryContext;
    lastThinking = thinkingLevel;
    lastMaxTokens = maxOutputTokens;
    lastLanguage = language;
    lastUserContext = userContext;
    return MealAnalysisResult(
      dishName: 'Pollo con arroz',
      items: [FoodItem(name: 'Pollo', estimatedGrams: 150, calories: 240, protein: 45, carbs: 0, fat: 5)],
      totalCalories: 240,
      totalProtein: 45,
      totalCarbs: 0,
      totalFat: 5,
      rawJson: '{}',
      decisionGateFailOpen: nextFailOpen,
      decisionGateReason: nextFailOpenReason,
    );
  }

  @override
  Future<MealAnalysisResult> analyzeVideoFramesMeal({
    required List<Uint8List> frameBytesList,
    String? userNotes,
    double? dishwareDiameterCm,
    double? dishDepthCm,
    String? dishShape,
    String? pantryContext,
    String? overrideModel,
    DecisionGateResult? precomputedDecision,
    bool skipDecisionGate = false,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
    bool highDetail = false,
  }) async {
    videoCalls++;
    lastFramesCount = frameBytesList.length;
    lastPrecomputed = precomputedDecision;
    lastDiameter = dishwareDiameterCm;
    lastDepth = dishDepthCm;
    lastShape = dishShape;
    lastPantry = pantryContext;
    lastThinking = thinkingLevel;
    lastMaxTokens = maxOutputTokens;
    lastLanguage = language;
    lastUserContext = userNotes;
    return MealAnalysisResult(
      dishName: 'Bowl 3D',
      items: [FoodItem(name: 'Salmón', estimatedGrams: 140, calories: 280, protein: 30, carbs: 0, fat: 18)],
      totalCalories: 280,
      totalProtein: 30,
      totalCarbs: 0,
      totalFat: 18,
      rawJson: '{}',
    );
  }
}

void main() {
  group('AnalysisQueueService Context & Multi-Angle Wiring Tests', () {
    late Directory tempDir;
    late Database db;
    late _FakeStorage storage;
    late _FakeImageProcessor imageProcessor;
    late _FakeDecisionGate gate;
    late _FakeVisionService vision;

    setUpAll(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('queue_wiring_test_');
      db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (d, _) => DatabaseSchema.createAllTables(d),
        ),
      );
      DatabaseService.instance.setDatabaseForTesting(db);
      FoodEntryController.resetInstance();
      storage = _FakeStorage();
      storage.data['gemini_api_key'] = 'test-key';
      storage.data['gemini_selected_model'] = 'gemini-3.8-flash';
      storage.data['gemini_thinking_level'] = 'AUTO';
      storage.data['gemini_max_output_tokens'] = '8192';
      storage.data['user_master_prompt'] = 'Meta proteica';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(storage));
      imageProcessor = _FakeImageProcessor(tempDir);
      ImageProcessingService.setMockInstance(imageProcessor);
      SharedPreferences.setMockInitialValues({});
      await SettingsProfileController.instance.setLocale(const Locale('en'));

      await DatabaseService.instance.dishwareDao.insertDishware(
        CalibratedDishware(id: 'd1', name: 'Bowl', diameterCm: 20.0, depthCm: 6.5, shape: 'bowl', isDefault: true),
      );
      await db.insert('pantry_items', {
        'id': 'p1', 'name': 'Avena', 'calories': 380, 'protein': 13, 'carbs': 67, 'fat': 7,
      });

      gate = _FakeDecisionGate();
      vision = _FakeVisionService();
      AnalysisQueueService.instance.clearAllTasksForTesting();
      AnalysisQueueService.instance.decisionGateOverride = gate;
      AnalysisQueueService.instance.visionFactoryOverride = ({required apiKey, required modelName, masterPrompt}) => vision;
    });

    tearDown(() async {
      AnalysisQueueService.instance.decisionGateOverride = null;
      AnalysisQueueService.instance.visionFactoryOverride = null;
      AnalysisQueueService.instance.clearAllTasksForTesting();
      SecureStorageService.resetInstance();
      ImageProcessingService.resetInstance();
      SettingsProfileController.resetInstance();
      FoodEntryController.resetInstance();
      await db.close();
      await DatabaseService.instance.closeForTesting();
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    Future<void> awaitTaskSettled(AnalysisTask task, {bool allowWaitingConfirmation = true}) async {
      bool isTerminal(AnalysisStatus s) =>
          s == AnalysisStatus.completed ||
          s == AnalysisStatus.failed ||
          (allowWaitingConfirmation && s == AnalysisStatus.waitingConfirmation);
      if (isTerminal(task.status)) return;
      final done = Completer<void>();
      void listener() {
        if (isTerminal(task.status) && !done.isCompleted) {
          done.complete();
        }
      }
      AnalysisQueueService.instance.addListener(listener);
      try {
        await done.future.timeout(const Duration(seconds: 5));
      } finally {
        AnalysisQueueService.instance.removeListener(listener);
      }
    }

    test('enqueueMultiAngleMealAnalysis caps at 3 frames and sets depth/shape', () async {
      final f1 = Uint8List.fromList([1, 2]);
      final f2 = Uint8List.fromList([3, 4]);
      final f3 = Uint8List.fromList([5, 6]);
      final f4 = Uint8List.fromList([7, 8]);
      final task = await AnalysisQueueService.instance.enqueueMultiAngleMealAnalysis(
        rawFramesBytes: [f1, f2, f3, f4],
        mealType: 'Almuerzo',
        date: DateTime(2026, 10, 4),
        dishwareDiameterCm: 24.0,
        dishDepthCm: 5.0,
        dishShape: 'bowl',
      );
      expect(task.isMultiAngle, isTrue);
      expect(task.extraFrameBytes?.length, equals(2));
      expect(task.dishDepthCm, equals(5.0));
      expect(task.dishShape, equals('bowl'));
      await awaitTaskSettled(task);
    });

    test('single-photo task evaluates DecisionGate once and forwards full context', () async {
      final task = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: Uint8List.fromList([10, 20, 30]),
        mealType: 'Almuerzo',
        date: DateTime(2026, 10, 4),
      );
      await awaitTaskSettled(task);

      expect(task.status, equals(AnalysisStatus.completed));
      expect(gate.evaluateCalls, equals(1));
      expect(vision.photoCalls, equals(1));
      expect(vision.lastPrecomputed, isNotNull);
      expect(vision.lastPrecomputed?.dishComplexity, equals('complex'));
      expect(vision.lastDiameter, equals(20.0));
      expect(vision.lastDepth, equals(6.5));
      expect(vision.lastShape, equals('bowl'));
      expect(vision.lastPantry, contains('Avena'));
      expect(vision.lastThinking, equals('AUTO'));
      expect(vision.lastMaxTokens, equals(8192));
      expect(vision.lastLanguage, equals('en'));
    });

    test('waitingConfirmation -> confirmAndAnalyze reuses precomputedDecision without second gate call', () async {
      gate.nextResult = const DecisionGateResult(
        isFood: false, imageQuality: 'low', dishComplexity: 'simple', mealCategory: 'snack',
      );
      final task = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: Uint8List.fromList([10, 20]),
        mealType: 'Snack',
        date: DateTime(2026, 10, 4),
      );
      await awaitTaskSettled(task);

      expect(task.status, equals(AnalysisStatus.waitingConfirmation));
      expect(gate.evaluateCalls, equals(1));
      expect(vision.photoCalls, equals(0));

      await AnalysisQueueService.instance.confirmAndAnalyze(task.id);
      await awaitTaskSettled(task, allowWaitingConfirmation: false);

      expect(task.status, equals(AnalysisStatus.completed));
      expect(gate.evaluateCalls, equals(1));
      expect(vision.photoCalls, equals(1));
      expect(vision.lastPrecomputed?.isFood, isFalse);
    });

    test('multi-angle task invokes analyzeVideoFramesMeal with 3 frames and keeps primary imagePath', () async {
      final task = await AnalysisQueueService.instance.enqueueMultiAngleMealAnalysis(
        rawFramesBytes: [
          Uint8List.fromList([1, 1]),
          Uint8List.fromList([2, 2]),
          Uint8List.fromList([3, 3]),
        ],
        mealType: 'Cena',
        date: DateTime(2026, 10, 4),
      );
      await awaitTaskSettled(task);

      expect(task.status, equals(AnalysisStatus.completed));
      expect(vision.videoCalls, equals(1));
      expect(vision.lastFramesCount, equals(3));
      expect(vision.lastPrecomputed, isNotNull);
      expect(vision.lastDepth, equals(6.5));
      expect(vision.lastShape, equals('bowl'));
      expect(vision.lastLanguage, equals('en'));
      expect(task.resultMeal?.imagePath, isNotEmpty);
      expect(task.extraFrameBytes, isNull);
      expect(task.extraImagePaths.length, equals(2));

      final storedMeal = await DatabaseService.instance.getMealById(task.resultMeal!.id);
      expect(storedMeal?.extraImagePaths, equals(task.extraImagePaths));
      expect(storedMeal?.allImagePaths.length, equals(3));

      final queueRows = await db.query('analysis_queue', where: 'id = ?', whereArgs: [task.id]);
      expect(queueRows.first['extra_image_paths'], isNotNull);
    });

    test('multi-angle retry after simulated restart loads extra angles from disk', () async {
      final p1 = File('${tempDir.path}/saved_1.jpg')..writeAsBytesSync([1, 2, 3]);
      final p2 = File('${tempDir.path}/saved_2.jpg')..writeAsBytesSync([4, 5, 6]);
      final p3 = File('${tempDir.path}/saved_3.jpg')..writeAsBytesSync([7, 8, 9]);
      final persisted = AnalysisTask(
        id: 'retry-multi-1',
        imagePath: p1.path,
        extraImagePaths: [p2.path, p3.path],
        mealType: 'Almuerzo',
        date: DateTime(2026, 10, 4),
        status: AnalysisStatus.failed,
      );
      await db.insert('analysis_queue', persisted.toDbMap());
      AnalysisQueueService.instance.addTaskForTesting(persisted);

      await AnalysisQueueService.instance.retryTask(persisted.id);
      await awaitTaskSettled(persisted, allowWaitingConfirmation: false);

      expect(persisted.status, equals(AnalysisStatus.completed));
      expect(persisted.stage, equals('Meal analyzed and saved'));
      expect(vision.videoCalls, equals(1));
      expect(vision.lastFramesCount, equals(3));
      expect(persisted.resultMeal?.extraImagePaths, equals([p2.path, p3.path]));
    });

    test('forwards CorrectionMemoryService context, uses 1024px for complex dishes, and persists gate fail-open metadata', () async {
      await CorrectionMemoryService.instance.recordCorrection('Arroz blanco', 120, 180);
      await CorrectionMemoryService.instance.recordCorrection('Arroz blanco', 140, 200);
      vision.nextFailOpen = true;
      vision.nextFailOpenReason = 'Timeout >5s';

      final task = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: Uint8List.fromList([9, 8, 7]),
        mealType: 'Almuerzo',
        date: DateTime(2026, 10, 4),
        userContext: 'Sin sal',
      );
      await awaitTaskSettled(task);

      expect(task.status, equals(AnalysisStatus.completed));
      expect(task.stage, equals('Meal analyzed and saved'));
      expect(task.userContext, equals('Sin sal'));
      expect(vision.lastUserContext, contains('Sin sal'));
      expect(vision.lastUserContext, contains('Arroz blanco'));
      expect(vision.lastUserContext, contains('Past user portion adjustments'));
      expect(imageProcessor.requestedDimensions, equals([768, 1024]));

      final stored = await DatabaseService.instance.getMealById(task.resultMeal!.id);
      expect(stored?.aiBreakdownJson, contains('"decision_gate_fail_open":true'));
      expect(stored?.aiBreakdownJson, contains('"decision_gate_reason":"Timeout >5s"'));
    });

    test('localizes queue stages in ES for multi-angle warning and manual fallback', () async {
      await SettingsProfileController.instance.setLocale(const Locale('es'));
      gate.nextResult = const DecisionGateResult(
        isFood: false,
        imageQuality: 'high',
        dishComplexity: 'simple',
        mealCategory: 'snack',
      );
      final stages = <String>[];
      void captureStage() {
        final active = AnalysisQueueService.instance.tasks;
        if (active.isNotEmpty) stages.add(active.first.stage);
      }
      AnalysisQueueService.instance.addListener(captureStage);
      final task = await AnalysisQueueService.instance.enqueueMultiAngleMealAnalysis(
        rawFramesBytes: [Uint8List.fromList([1]), Uint8List.fromList([2])],
        mealType: 'Snack',
        date: DateTime(2026, 10, 4),
      );
      await awaitTaskSettled(task);
      AnalysisQueueService.instance.removeListener(captureStage);

      expect(stages, contains('Optimizando 2 ángulos...'));
      expect(stages, contains('Comprimiendo imagen...'));
      expect(task.status, equals(AnalysisStatus.waitingConfirmation));
      expect(task.stage, equals('No parece comida'));
      expect(imageProcessor.requestedDimensions, equals([768, 768]));

      final manual = AnalysisQueueService.instance.createManualMealFromFailedTask(task.id);
      expect(manual?.name, equals('Comida sin clasificar'));
    });

    test('skips 1024px upgrade for simple dish when Decision Gate passes', () async {
      gate.nextResult = const DecisionGateResult(
        isFood: true,
        imageQuality: 'high',
        dishComplexity: 'simple',
        mealCategory: 'snack',
      );
      final task = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: Uint8List.fromList([5, 6, 7]),
        mealType: 'Snack',
        date: DateTime(2026, 10, 4),
      );
      await awaitTaskSettled(task);

      expect(task.status, equals(AnalysisStatus.completed));
      expect(imageProcessor.requestedDimensions, equals([768]));
    });

    test('invokes onMealCommitted exactly once on commit without double-refreshing FoodEntryController', () async {
      var hookCalls = 0, foodEntryLoadCalls = 0;
      final committed = Completer<void>();
      FoodEntryController.setMockInstance(_CountingFoodEntryController(() => foodEntryLoadCalls++));
      AnalysisQueueService.instance.onMealCommitted = () { hookCalls++; if (!committed.isCompleted) committed.complete(); };
      addTearDown(() => AnalysisQueueService.instance.onMealCommitted = null);
      final task = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: Uint8List.fromList([3, 4, 5]), mealType: 'Cena', date: DateTime(2026, 10, 4),
      );
      await committed.future.timeout(const Duration(seconds: 5));
      expect(task.status, equals(AnalysisStatus.completed));
      expect(hookCalls, equals(1));
      expect(foodEntryLoadCalls, equals(0));
    });
  });
}

class _CountingFoodEntryController extends FoodEntryController {
  final void Function() onLoad;
  _CountingFoodEntryController(this.onLoad);
  @override
  Future<void> loadMeals({DateTime? date}) async => onLoad();
}
