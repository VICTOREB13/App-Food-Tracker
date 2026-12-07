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
import 'package:food_tracker/features/dashboard/dashboard.controller.dart';
import 'package:food_tracker/features/food_entry/food_entry.controller.dart';
import 'package:food_tracker/features/food_entry/models/calibrated_dishware.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_analysis_pacing.dart';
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
  int count = 0;
  _FakeImageProcessor(this.dir);

  @override
  Future<Uint8List> compressAndResizeAsync(Uint8List rawBytes, {int targetMaxDimension = 768, int quality = 85}) async => rawBytes;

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
  Future<DecisionGateResult> evaluatePhoto({required Uint8List photoBytes, String? userNotes}) async {
    evaluateCalls++;
    return nextResult;
  }
}

class _FakeVisionService extends Fake implements GeminiVisionService {
  int photoCalls = 0;
  int videoCalls = 0;
  DecisionGateResult? lastPrecomputed;
  double? lastDiameter, lastDepth;
  String? lastShape, lastPantry, lastThinking, lastLanguage;
  int? lastMaxTokens;
  int lastFramesCount = 0;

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
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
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
    return const MealAnalysisResult(
      dishName: 'Pollo con arroz',
      items: [FoodItem(name: 'Pollo', estimatedGrams: 150, calories: 240, protein: 45, carbs: 0, fat: 5)],
      totalCalories: 240,
      totalProtein: 45,
      totalCarbs: 0,
      totalFat: 5,
      rawJson: '{}',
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
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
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
    return const MealAnalysisResult(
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
  group('AnalysisTask & AnalysisQueueService Tests', () {
    setUp(() {
      AnalysisQueueService.instance.clearAllTasksForTesting();
    });

    tearDown(() {
      AnalysisQueueService.instance.clearAllTasksForTesting();
    });

    test('AnalysisTask initializes with correct defaults and isPending flag', () {
      final task = AnalysisTask(
        imagePath: '/tmp/fake_meal.jpg',
        mealType: 'Almuerzo',
        date: DateTime(2026, 9, 12),
      );

      expect(task.id, isNotEmpty);
      expect(task.status, equals(AnalysisStatus.queued));
      expect(task.progress, equals(0.05));
      expect(task.isPending, isTrue);
      expect(task.error, isNull);
      expect(task.resultMeal, isNull);
      expect(task.imagePath, equals('/tmp/fake_meal.jpg'));
    });

    test('AnalysisTask transitions through states correctly', () {
      final task = AnalysisTask(
        imagePath: '/tmp/fake_meal.jpg',
        mealType: 'Cena',
        date: DateTime(2026, 9, 12),
      );

      // Processing
      task.status = AnalysisStatus.processing;
      task.progress = 0.50;
      task.stage = 'Desglosando ingredientes...';
      expect(task.isPending, isTrue);

      // Completed
      task.status = AnalysisStatus.completed;
      task.progress = 1.0;
      task.stage = '¡Completado!';
      task.resultMeal = Meal(name: 'Ensalada César', mealType: 'Cena');
      expect(task.isPending, isFalse);
      expect(task.resultMeal?.name, equals('Ensalada César'));

      // Failed
      task.status = AnalysisStatus.failed;
      task.error = 'Error de conexión';
      expect(task.isPending, isFalse);
      expect(task.error, equals('Error de conexión'));
    });

    test('AnalysisQueueService dismissTask and clearCompleted update in-memory tasks', () async {
      final service = AnalysisQueueService.instance;
      final task1 = AnalysisTask(
        id: 'test-task-1',
        imagePath: '/tmp/test1.jpg',
        mealType: 'Desayuno',
        date: DateTime.now(),
        status: AnalysisStatus.completed,
      );
      final task2 = AnalysisTask(
        id: 'test-task-2',
        imagePath: '/tmp/test2.jpg',
        mealType: 'Almuerzo',
        date: DateTime.now(),
        status: AnalysisStatus.queued,
      );

      service.addTaskForTesting(task1);
      service.addTaskForTesting(task2);

      expect(service.tasks.length, equals(2));
      expect(service.activeTasks.length, equals(1));
      expect(service.currentActiveTask?.id, equals('test-task-2'));

      await service.dismissTask('test-task-2');
      expect(service.tasks.any((t) => t.id == 'test-task-2'), isFalse);

      await service.clearCompleted();
      expect(service.tasks.any((t) => t.id == 'test-task-1'), isFalse);
    });

    test('retryTask marks failed task with missing image as failed with error (H-06)', () async {
      final service = AnalysisQueueService.instance;
      final task = AnalysisTask(
        id: 'missing-img-task',
        imagePath: '/non/existent/path/meal.jpg',
        mealType: 'Cena',
        date: DateTime.now(),
        status: AnalysisStatus.failed,
        error: 'Network failure',
      );
      service.addTaskForTesting(task);

      await service.retryTask('missing-img-task');

      expect(task.status, equals(AnalysisStatus.failed));
      expect(task.error, contains('No se encontró el archivo'));
    });

    test('enqueueMealAnalysis places task immediately in step 0 with progress 0.05', () async {
      final service = AnalysisQueueService.instance;
      final dummyBytes = Uint8List.fromList([1, 2, 3, 4]);

      final task = await service.enqueueMealAnalysis(
        rawImageBytes: dummyBytes,
        mealType: 'Desayuno',
        date: DateTime(2026, 10, 4),
        dishwareDiameterCm: 25.0,
      );

      expect(service.tasks.isNotEmpty, isTrue);
      expect(service.tasks.first.id, equals(task.id));
      expect(task.dishwareDiameterCm, equals(25.0));
      expect(task.isPending, isTrue);
    });

    test('createManualMealFromFailedTask creates draft Meal preserving imagePath', () {
      final service = AnalysisQueueService.instance;
      final task = AnalysisTask(
        id: 'failed-task-1',
        imagePath: '/fake/path/photo.jpg',
        mealType: 'Almuerzo',
        date: DateTime(2026, 10, 4),
        status: AnalysisStatus.failed,
        error: 'Timeout',
        userContext: 'Sin sal',
      );
      service.addTaskForTesting(task);

      final draft = service.createManualMealFromFailedTask('failed-task-1');
      expect(draft, isNotNull);
      expect(draft!.id, equals('failed-task-1'));
      expect(draft.imagePath, equals('/fake/path/photo.jpg'));
      expect(draft.mealType, equals('Almuerzo'));
      expect(draft.notes, equals('Sin sal'));
    });

    test('visibleTasks preserves failed task when a new active task is added concurrently', () {
      final service = AnalysisQueueService.instance;
      final failedTask = AnalysisTask(
        id: 'failed-task-prev',
        imagePath: '/photos/meal_prev.jpg',
        mealType: 'Almuerzo',
        date: DateTime.now(),
        status: AnalysisStatus.failed,
        error: 'Network failure',
      );
      final activeTask = AnalysisTask(
        id: 'active-task-new',
        imagePath: '/photos/meal_new.jpg',
        mealType: 'Cena',
        date: DateTime.now(),
        status: AnalysisStatus.processing,
        progress: 0.35,
      );

      service.addTaskForTesting(failedTask);
      service.addTaskForTesting(activeTask);

      expect(service.visibleTasks.length, equals(2));
      expect(service.failedTasks.length, equals(1));
      expect(service.activeTasks.length, equals(1));
      expect(service.tasks.any((t) => t.id == 'failed-task-prev'), isTrue);
      expect(service.tasks.any((t) => t.id == 'active-task-new'), isTrue);
    });

    test('visibleTasks preserves multiple failed tasks independently when uploading subsequent meals', () async {
      final service = AnalysisQueueService.instance;
      final failedTask1 = AnalysisTask(
        id: 'failed-1',
        imagePath: '/photos/meal1.jpg',
        mealType: 'Desayuno',
        date: DateTime.now(),
        status: AnalysisStatus.failed,
        error: 'Timeout en primera comida',
      );
      final failedTask2 = AnalysisTask(
        id: 'failed-2',
        imagePath: '/photos/meal2.jpg',
        mealType: 'Almuerzo',
        date: DateTime.now(),
        status: AnalysisStatus.failed,
        error: 'API rate limit en segunda comida',
      );
      final queuedTask3 = AnalysisTask(
        id: 'queued-3',
        imagePath: '/photos/meal3.jpg',
        mealType: 'Cena',
        date: DateTime.now(),
        status: AnalysisStatus.queued,
        progress: 0.05,
      );

      service.addTaskForTesting(failedTask1);
      service.addTaskForTesting(failedTask2);
      service.addTaskForTesting(queuedTask3);

      expect(service.visibleTasks.length, equals(3));
      expect(service.failedTasks.length, equals(2));
      expect(service.activeTasks.length, equals(1));

      // Dismissing failedTask1 keeps failedTask2 and queuedTask3 intact
      await service.dismissTask('failed-1');
      expect(service.visibleTasks.length, equals(2));
      expect(service.tasks.any((t) => t.id == 'failed-1'), isFalse);
      expect(service.tasks.any((t) => t.id == 'failed-2'), isTrue);
      expect(service.tasks.any((t) => t.id == 'queued-3'), isTrue);
    });

    test('MealAnalysisPacing advances progress smoothly between 0.45 and 0.90 without jumping', () {
      double progress = 0.45;
      int iterations = 0;
      while (progress < 0.90 && iterations < 200) {
        final next = MealAnalysisPacing.nextProgress(progress);
        expect(next, greaterThan(progress));
        expect(next - progress, lessThan(0.01)); // Smooth increments < 1%
        progress = next;
        iterations++;
      }
      expect(progress, greaterThanOrEqualTo(0.90));
    });
  });

  group('AnalysisQueueService Context & Multi-Angle Wiring Tests', () {
    late Directory tempDir;
    late Database db;
    late _FakeStorage storage;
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
      DashboardController.resetInstance();
      storage = _FakeStorage();
      storage.data['gemini_api_key'] = 'test-key';
      storage.data['gemini_selected_model'] = 'gemini-3.8-flash';
      storage.data['gemini_thinking_level'] = 'AUTO';
      storage.data['gemini_max_output_tokens'] = '8192';
      storage.data['user_master_prompt'] = 'Meta proteica';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(storage));
      ImageProcessingService.setMockInstance(_FakeImageProcessor(tempDir));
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
      DashboardController.resetInstance();
      await db.close();
      await DatabaseService.instance.closeForTesting();
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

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
    });

    test('single-photo task evaluates DecisionGate once and forwards full context', () async {
      final task = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: Uint8List.fromList([10, 20, 30]),
        mealType: 'Almuerzo',
        date: DateTime(2026, 10, 4),
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));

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
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(task.status, equals(AnalysisStatus.waitingConfirmation));
      expect(gate.evaluateCalls, equals(1));
      expect(vision.photoCalls, equals(0));

      await AnalysisQueueService.instance.confirmAndAnalyze(task.id);
      await Future<void>.delayed(const Duration(milliseconds: 100));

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
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(task.status, equals(AnalysisStatus.completed));
      expect(vision.videoCalls, equals(1));
      expect(vision.lastFramesCount, equals(3));
      expect(vision.lastPrecomputed, isNotNull);
      expect(vision.lastDepth, equals(6.5));
      expect(vision.lastShape, equals('bowl'));
      expect(vision.lastLanguage, equals('en'));
      expect(task.resultMeal?.imagePath, isNotEmpty);
      expect(task.extraFrameBytes, isNull);
    });
  });
}
