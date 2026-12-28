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
import 'package:food_tracker/features/dashboard/dashboard.controller.dart';
import 'package:food_tracker/features/food_entry/food_entry.controller.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.controller.dart';

class _MemStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> data = {};
  @override
  Future<String?> read({required String key, AppleOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions}) async => data[key];
  @override
  Future<void> write({required String key, required String? value, AppleOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions}) async {
    if (value != null) { data[key] = value; } else { data.remove(key); }
  }
  @override
  Future<void> delete({required String key, AppleOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions}) async => data.remove(key);
}

class _SpyImageProcessor extends Fake implements ImageProcessingService {
  final Directory dir;
  final List<int> dims = [];
  int count = 0;
  _SpyImageProcessor(this.dir);

  @override
  Future<Uint8List> compressAndResizeAsync(Uint8List rawBytes, {int targetMaxDimension = 768, int quality = 85}) async {
    dims.add(targetMaxDimension);
    return rawBytes;
  }

  @override
  Future<String> saveMealImage(Uint8List imageBytes, {String? mealType, DateTime? date, String? mealId, int? index, Directory? customDirectory}) async {
    final file = File('${dir.path}/hd_${++count}.jpg');
    await file.writeAsBytes(imageBytes);
    return file.path;
  }
}

class _SpyGate extends Fake implements DecisionGateService {
  DecisionGateResult nextResult = const DecisionGateResult(
    isFood: true, imageQuality: 'high', dishComplexity: 'complex', mealCategory: 'lunch',
  );
  @override
  Future<DecisionGateResult> evaluatePhoto({required Uint8List photoBytes, String? userNotes}) async => nextResult;
}

class _SpyVision extends Fake implements GeminiVisionService {
  bool? lastHighDetail;
  String? lastPantryContext;
  bool shouldThrow = false;
  MealAnalysisResult _sample() => MealAnalysisResult(
        dishName: 'Estofado',
        items: [FoodItem(name: 'Res', estimatedGrams: 160, calories: 280, protein: 34, carbs: 4, fat: 14)],
        totalCalories: 280, totalProtein: 34, totalCarbs: 4, totalFat: 14, rawJson: '{}',
      );

  @override
  Future<MealAnalysisResult> analyzeMealPhoto({
    required Uint8List rawImageBytes, String? userContext, String? overrideModel, String? overrideMasterPrompt,
    double? dishwareDiameterCm, double? dishDepthCm, String? dishShape, String? pantryContext,
    DecisionGateResult? precomputedDecision, bool skipDecisionGate = false, String? thinkingLevel, int? maxOutputTokens,
    String language = 'es', bool highDetail = false,
  }) async {
    lastHighDetail = highDetail;
    lastPantryContext = pantryContext;
    if (shouldThrow) throw Exception('boom');
    return _sample();
  }

  @override
  Future<MealAnalysisResult> analyzeVideoFramesMeal({
    required List<Uint8List> frameBytesList, String? userNotes, double? dishwareDiameterCm,
    double? dishDepthCm, String? dishShape, String? pantryContext, String? overrideModel,
    DecisionGateResult? precomputedDecision, bool skipDecisionGate = false, String? thinkingLevel, int? maxOutputTokens,
    String language = 'es', bool highDetail = false,
  }) async {
    lastHighDetail = highDetail;
    return _sample();
  }
}

void main() {
  group('AnalysisQueueService highDetail, rawImageBytes lifecycle & i18n', () {
    late Directory tempDir;
    late Database db;
    late _SpyImageProcessor processor;
    late _SpyGate gate;
    late _SpyVision vision;

    setUpAll(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('queue_hd_test_');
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
      processor = _SpyImageProcessor(tempDir);
      ImageProcessingService.setMockInstance(processor);
      SharedPreferences.setMockInitialValues({});
      await SettingsProfileController.instance.setLocale(const Locale('en'));

      gate = _SpyGate();
      vision = _SpyVision();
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
      await DatabaseService.instance.closeForTesting();
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    Future<void> waitFor(AnalysisTask task, {bool allowWaiting = true}) async {
      bool done(AnalysisStatus s) => s == AnalysisStatus.completed || s == AnalysisStatus.failed || (allowWaiting && s == AnalysisStatus.waitingConfirmation);
      if (done(task.status)) return;
      final c = Completer<void>();
      void l() { if (done(task.status) && !c.isCompleted) c.complete(); }
      AnalysisQueueService.instance.addListener(l);
      try { await c.future.timeout(const Duration(seconds: 5)); } finally { AnalysisQueueService.instance.removeListener(l); }
    }

    test('preserves rawImageBytes across waitingConfirmation and upgrades to 1024px + highDetail on confirm', () async {
      gate.nextResult = const DecisionGateResult(
        isFood: false, imageQuality: 'low', dishComplexity: 'complex', mealCategory: 'dinner',
      );
      final task = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: Uint8List.fromList([1, 2, 3, 4]),
        mealType: 'Cena',
        date: DateTime(2026, 10, 4),
      );
      await waitFor(task);

      expect(task.status, equals(AnalysisStatus.waitingConfirmation));
      expect(task.rawImageBytes, isNotNull);

      await AnalysisQueueService.instance.confirmAndAnalyze(task.id);
      await waitFor(task, allowWaiting: false);

      expect(task.status, equals(AnalysisStatus.completed));
      expect(processor.dims, equals([768, 1024]));
      expect(vision.lastHighDetail, isTrue);
      expect(task.rawImageBytes, isNull);
      expect(task.resultMeal?.notes, startsWith('Ingredients:'));
    });

    test('forwards highDetail: true for extreme multi-angle dishes and false for simple dishes', () async {
      gate.nextResult = const DecisionGateResult(
        isFood: true, imageQuality: 'high', dishComplexity: 'extreme', mealCategory: 'lunch',
      );
      final multi = await AnalysisQueueService.instance.enqueueMultiAngleMealAnalysis(
        rawFramesBytes: [Uint8List.fromList([1]), Uint8List.fromList([2])],
        mealType: 'Almuerzo',
        date: DateTime(2026, 10, 4),
      );
      await waitFor(multi);
      expect(vision.lastHighDetail, isTrue);
      expect(multi.rawImageBytes, isNull);

      gate.nextResult = const DecisionGateResult(
        isFood: true, imageQuality: 'high', dishComplexity: 'simple', mealCategory: 'snack',
      );
      final simple = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: Uint8List.fromList([3]),
        mealType: 'Snack',
        date: DateTime(2026, 10, 4),
      );
      await waitFor(simple);
      expect(vision.lastHighDetail, isFalse);
      expect(simple.rawImageBytes, isNull);
    });

    test('clears rawImageBytes on failure and on dismissTask', () async {
      vision.shouldThrow = true;
      final failing = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: Uint8List.fromList([9, 8, 7]),
        mealType: 'Almuerzo',
        date: DateTime(2026, 10, 4),
      );
      await waitFor(failing);
      expect(failing.status, equals(AnalysisStatus.failed));
      expect(failing.rawImageBytes, isNull);

      final waiting = AnalysisTask(
        id: 'dismiss-raw-1',
        rawImageBytes: Uint8List.fromList([4, 5, 6]),
        extraFrameBytes: [Uint8List.fromList([7, 8])],
        mealType: 'Cena',
        date: DateTime(2026, 10, 4),
        status: AnalysisStatus.waitingConfirmation,
      );
      AnalysisQueueService.instance.addTaskForTesting(waiting);
      await AnalysisQueueService.instance.dismissTask(waiting.id);
      expect(waiting.rawImageBytes, isNull);
      expect(waiting.extraFrameBytes, isNull);
    });

    test('forwards userContext to relevance-ranked pantry prompt context', () async {
      for (var i = 0; i < 40; i++) {
        await DatabaseService.instance.pantryDao.insertPantryItem(
          PantryItem(
            id: 'pv-$i',
            name: 'Item Verificado ${i.toString().padLeft(2, '0')}',
            calories: 100,
            isVerifiedByUser: true,
          ),
        );
      }
      await DatabaseService.instance.pantryDao.insertPantryItem(
        PantryItem(
          id: 'p-match',
          name: 'Proteína ON',
          brand: 'Optimum',
          calories: 120,
          protein: 24,
        ),
      );
      gate.nextResult = const DecisionGateResult(
        isFood: true, imageQuality: 'high', dishComplexity: 'simple', mealCategory: 'snack',
      );
      final task = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: Uint8List.fromList([7, 8, 9]),
        mealType: 'Snack',
        date: DateTime(2026, 10, 4),
        userContext: 'batido proteina optimum',
      );
      await waitFor(task);

      expect(task.status, equals(AnalysisStatus.completed));
      expect(vision.lastPantryContext, contains('Proteína ON'));
    });
  });
}
