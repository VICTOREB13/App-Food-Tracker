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
import 'package:food_tracker/core/interfaces/decision_gate_service_interface.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/services/ai/decision_gate_reason.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/dashboard/dashboard.controller.dart';
import 'package:food_tracker/features/food_entry/food_entry.controller.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_persistence_helper.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_service.dart';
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

class _PassGate extends Fake implements DecisionGateService {
  @override
  Future<DecisionGateResult> evaluatePhoto({required Uint8List photoBytes, String? userNotes}) async =>
      const DecisionGateResult(isFood: true, imageQuality: 'high', dishComplexity: 'simple', mealCategory: 'lunch');
}

class _RecordingVision extends Fake implements IVisionModelProvider {
  int photoCalls = 0;
  Object? errorToThrow;

  @override
  Future<MealAnalysisResult> analyzeMealPhoto({
    required Uint8List rawImageBytes, String? userContext, String? overrideModel,
    String? overrideMasterPrompt, double? dishwareDiameterCm, double? dishDepthCm,
    String? dishShape, String? pantryContext, DecisionGateResult? precomputedDecision,
    String? thinkingLevel, int? maxOutputTokens, String language = 'es', bool highDetail = false,
  }) async {
    photoCalls++;
    if (errorToThrow != null) throw errorToThrow!;
    return MealAnalysisResult(
      dishName: 'Pollo',
      items: [FoodItem(name: 'Pollo', estimatedGrams: 150, calories: 250, protein: 40, carbs: 0, fat: 6)],
      totalCalories: 250, totalProtein: 40, totalCarbs: 0, totalFat: 6, rawJson: '{}',
    );
  }
}

void main() {
  group('AnalysisTask v7 serialization & AnalysisQueueService recovery', () {
    late Directory tempDir;
    late Database db;
    late _RecordingVision vision;

    setUpAll(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
    });

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('queue_recovery_test_');
      db = await databaseFactoryFfiNoIsolate.openDatabase(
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
      SharedPreferences.setMockInitialValues({});
      await SettingsProfileController.instance.setLocale(const Locale('en'));

      vision = _RecordingVision();
      AnalysisQueueService.instance.clearAllTasksForTesting();
      AnalysisQueueService.instance.decisionGateOverride = _PassGate();
      AnalysisQueueService.instance.visionFactoryOverride =
          ({required apiKey, required modelName, masterPrompt}) => vision;
    });

    tearDown(() async {
      AnalysisQueueService.instance.decisionGateOverride = null;
      AnalysisQueueService.instance.visionFactoryOverride = null;
      AnalysisQueueService.instance.clearAllTasksForTesting();
      SecureStorageService.resetInstance();
      SettingsProfileController.resetInstance();
      FoodEntryController.resetInstance();
      DashboardController.resetInstance();
      await DatabaseService.instance.closeForTesting();
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    Future<void> waitForTask(AnalysisTask task, AnalysisStatus expected) async {
      if (task.status == expected) return;
      final done = Completer<void>();
      void listener() {
        if (task.status == expected && !done.isCompleted) done.complete();
      }
      AnalysisQueueService.instance.addListener(listener);
      try {
        await done.future.timeout(const Duration(seconds: 5));
      } finally {
        AnalysisQueueService.instance.removeListener(listener);
      }
    }

    test('AnalysisTask round-trips all v7 metadata fields via toDbMap/fromDbMap', () {
      final created = DateTime(2026, 12, 27, 10, 0);
      final updated = DateTime(2026, 12, 27, 10, 5);
      final task = AnalysisTask(
        id: 'v7-task-1',
        imagePath: '/tmp/a.jpg',
        extraImagePaths: const ['/tmp/b.jpg'],
        mealType: 'Almuerzo',
        date: DateTime(2026, 12, 27),
        userContext: 'Sin aceite',
        dishwareDiameterCm: 24.5,
        dishDepthCm: 4.0,
        dishShape: 'bowl',
        status: AnalysisStatus.failed,
        progress: 0.45,
        stage: 'Failed',
        error: 'Timeout',
        errorCode: DecisionGateReason.timeout,
        retryCount: 1,
        forceAnalyze: true,
        isPartial: true,
        decisionResult: const DecisionGateResult(
          isFood: false, imageQuality: 'low', dishComplexity: 'complex',
          mealCategory: 'lunch', failOpen: true, reason: 'timeout', confidence: 0.42,
        ),
        createdAt: created,
        updatedAt: updated,
      );

      final restored = AnalysisTask.fromDbMap(task.toDbMap());
      expect(restored.userContext, equals('Sin aceite'));
      expect(restored.dishwareDiameterCm, equals(24.5));
      expect(restored.dishDepthCm, equals(4.0));
      expect(restored.dishShape, equals('bowl'));
      expect(restored.forceAnalyze, isTrue);
      expect(restored.isPartial, isTrue);
      expect(restored.retryCount, equals(1));
      expect(restored.errorCode, equals(DecisionGateReason.timeout));
      expect(restored.updatedAt, equals(updated));
      expect(restored.decisionResult?.isFood, isFalse);
      expect(restored.decisionResult?.failOpen, isTrue);
      expect(restored.decisionResult?.reason, equals('timeout'));
      expect(restored.decisionResult?.confidence, closeTo(0.42, 0.001));
    });

    test('init preserves waitingConfirmation and pre-existing in-memory tasks, persists missing-file failure', () async {
      final liveTask = AnalysisTask(
        id: 'enqueued-after-init-start',
        imagePath: '/tmp/live.jpg',
        mealType: 'Cena',
        date: DateTime(2026, 12, 27),
        status: AnalysisStatus.waitingConfirmation,
      );
      AnalysisQueueService.instance.addTaskForTesting(liveTask);

      await db.insert('analysis_queue', {
        'id': 'db-waiting-1',
        'image_path': '/tmp/missing_wait.jpg',
        'meal_type': 'Snack',
        'date': DateTime(2026, 12, 27).toIso8601String(),
        'status': AnalysisStatus.waitingConfirmation.name,
        'progress': 0.4,
        'stage': 'Low quality',
        'created_at': DateTime(2026, 12, 27, 9, 0).toIso8601String(),
      });
      await db.insert('analysis_queue', {
        'id': 'db-stuck-missing',
        'image_path': '${tempDir.path}/does_not_exist.jpg',
        'meal_type': 'Almuerzo',
        'date': DateTime(2026, 12, 27).toIso8601String(),
        'status': AnalysisStatus.processing.name,
        'progress': 0.5,
        'stage': 'Analyzing',
        'created_at': DateTime(2026, 12, 27, 8, 0).toIso8601String(),
      });

      await AnalysisQueueService.instance.init();

      final byId = {for (final t in AnalysisQueueService.instance.tasks) t.id: t};
      expect(byId.containsKey('enqueued-after-init-start'), isTrue);
      expect(byId['db-waiting-1']?.status, equals(AnalysisStatus.waitingConfirmation));
      expect(byId['db-stuck-missing']?.status, equals(AnalysisStatus.failed));

      final rows = await db.query('analysis_queue', where: 'id = ?', whereArgs: ['db-stuck-missing']);
      expect(rows.single['status'], equals(AnalysisStatus.failed.name));
      expect(rows.single['error'], isNotEmpty);
    });

    test('retryTask ignores non-failed tasks to prevent concurrent duplicate runs', () async {
      final photo = File('${tempDir.path}/guard.jpg')..writeAsBytesSync([1, 2, 3, 4, 5]);
      final processing = AnalysisTask(
        id: 'guard-proc',
        imagePath: photo.path,
        mealType: 'Cena',
        date: DateTime(2026, 12, 27),
        status: AnalysisStatus.processing,
      );
      final waiting = AnalysisTask(
        id: 'guard-wait',
        imagePath: photo.path,
        mealType: 'Cena',
        date: DateTime(2026, 12, 27),
        status: AnalysisStatus.waitingConfirmation,
      );
      AnalysisQueueService.instance.addTaskForTesting(processing);
      AnalysisQueueService.instance.addTaskForTesting(waiting);

      await AnalysisQueueService.instance.retryTask('guard-proc');
      await AnalysisQueueService.instance.retryTask('guard-wait');

      expect(processing.status, equals(AnalysisStatus.processing));
      expect(waiting.status, equals(AnalysisStatus.waitingConfirmation));
      expect(vision.photoCalls, equals(0));
    });

    test('onAppResumed auto-retries at most 2 transient tasks and enforces retryCount < 2', () async {
      final f1 = File('${tempDir.path}/r1.jpg')..writeAsBytesSync([1, 2, 3, 4, 5]);
      final f2 = File('${tempDir.path}/r2.jpg')..writeAsBytesSync([1, 2, 3, 4, 5]);
      final f3 = File('${tempDir.path}/r3.jpg')..writeAsBytesSync([1, 2, 3, 4, 5]);
      final f4 = File('${tempDir.path}/r4.jpg')..writeAsBytesSync([1, 2, 3, 4, 5]);

      final net1 = AnalysisTask(id: 'net-1', imagePath: f1.path, mealType: 'Snack', date: DateTime(2026, 12, 27), status: AnalysisStatus.failed, errorCode: DecisionGateReason.networkError, retryCount: 0);
      final net2 = AnalysisTask(id: 'net-2', imagePath: f2.path, mealType: 'Snack', date: DateTime(2026, 12, 27), status: AnalysisStatus.failed, errorCode: DecisionGateReason.timeout, retryCount: 1);
      final net3 = AnalysisTask(id: 'net-3', imagePath: f3.path, mealType: 'Snack', date: DateTime(2026, 12, 27), status: AnalysisStatus.failed, errorCode: DecisionGateReason.networkError, retryCount: 0);
      final capped = AnalysisTask(id: 'capped', imagePath: f4.path, mealType: 'Snack', date: DateTime(2026, 12, 27), status: AnalysisStatus.failed, errorCode: DecisionGateReason.networkError, retryCount: 2);
      final auth = AnalysisTask(id: 'auth', imagePath: f4.path, mealType: 'Snack', date: DateTime(2026, 12, 27), status: AnalysisStatus.failed, errorCode: DecisionGateReason.authError, retryCount: 0);

      for (final t in [net1, net2, net3, capped, auth]) {
        AnalysisQueueService.instance.addTaskForTesting(t);
      }

      await AnalysisQueueService.instance.onAppResumed();
      await waitForTask(net1, AnalysisStatus.completed);
      await waitForTask(net2, AnalysisStatus.completed);

      expect(net1.retryCount, equals(1));
      expect(net2.retryCount, equals(2));
      expect(net3.status, equals(AnalysisStatus.failed));
      expect(net3.retryCount, equals(0));
      expect(capped.status, equals(AnalysisStatus.failed));
      expect(auth.status, equals(AnalysisStatus.failed));
      expect(vision.photoCalls, equals(2));
    });

    test('dismissTask deletes orphan image file but preserves file referenced by saved meal', () async {
      final orphan = File('${tempDir.path}/orphan.jpg')..writeAsBytesSync([1, 2, 3]);
      final shared = File('${tempDir.path}/shared.jpg')..writeAsBytesSync([4, 5, 6]);
      await DatabaseService.instance.upsertMeal(
        Meal(id: 'saved-1', name: 'Avena', mealType: 'Desayuno', date: DateTime(2026, 12, 27), imagePath: shared.path),
      );

      final t1 = AnalysisTask(id: 'd-orphan', imagePath: orphan.path, mealType: 'Snack', date: DateTime(2026, 12, 27), status: AnalysisStatus.failed);
      final t2 = AnalysisTask(id: 'd-shared', imagePath: shared.path, mealType: 'Desayuno', date: DateTime(2026, 12, 27), status: AnalysisStatus.completed);
      AnalysisQueueService.instance.addTaskForTesting(t1);
      AnalysisQueueService.instance.addTaskForTesting(t2);

      await AnalysisQueueService.instance.dismissTask('d-orphan');
      await AnalysisQueueService.instance.dismissTask('d-shared');

      expect(await orphan.exists(), isFalse);
      expect(await shared.exists(), isTrue);
    });

    test('persistTask filters v7 keys cleanly against pre-v7 table schema', () async {
      final task = AnalysisTask(
        id: 'pre-v7-task',
        imagePath: '/tmp/pre.jpg',
        mealType: 'Cena',
        date: DateTime(2026, 12, 27),
        userContext: 'Extra metadata',
        retryCount: 1,
        errorCode: DecisionGateReason.timeout,
      );
      await AnalysisQueuePersistenceHelper.persistTask(task);
      final rows = await db.query('analysis_queue', where: 'id = ?', whereArgs: ['pre-v7-task']);
      expect(rows, hasLength(1));
      expect(rows.single['image_path'], equals('/tmp/pre.jpg'));
    });
  });
}
