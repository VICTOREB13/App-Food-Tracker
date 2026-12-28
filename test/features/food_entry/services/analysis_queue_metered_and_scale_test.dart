import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/platform/background_analysis_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/dashboard/dashboard.controller.dart';
import 'package:food_tracker/features/food_entry/food_entry.controller.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_context_helper.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/settings_profile/models/user_profile.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.controller.dart';
import '../../../support/fake_secure_storage.dart';

class _FakeBgService extends Fake implements BackgroundAnalysisService {
  bool metered = true;
  @override
  Future<bool> start({required String title, required String text}) async => true;
  @override
  Future<bool> update({required String title, required String text}) async => true;
  @override
  Future<bool> stop() async => true;
  @override
  Future<bool> isMeteredNetwork() async => metered;
  @override
  Future<bool> isOnline() async => true;
}

class _FakeImageProcessor extends Fake implements ImageProcessingService {
  final Directory dir;
  final List<int> dimensions = [];
  int count = 0;
  _FakeImageProcessor(this.dir);
  @override
  Future<Uint8List> compressAndResizeAsync(Uint8List rawBytes, {int targetMaxDimension = 768, int quality = 74}) async {
    dimensions.add(targetMaxDimension);
    return rawBytes;
  }
  @override
  Future<String> saveMealImage(Uint8List imageBytes, {String? mealType, DateTime? date, String? mealId, int? index, Directory? customDirectory}) async {
    final file = File('${dir.path}/meal_${++count}.jpg');
    await file.writeAsBytes(imageBytes);
    return file.path;
  }
}

class _CountingGate extends Fake implements DecisionGateService {
  int calls = 0;
  @override
  Future<DecisionGateResult> evaluatePhoto({required Uint8List photoBytes, String? userNotes}) async {
    calls++;
    return const DecisionGateResult(isFood: true, imageQuality: 'high', dishComplexity: 'complex', mealCategory: 'lunch');
  }
}

class _FakeVision extends Fake implements GeminiVisionService {
  String? lastUserContext;
  bool? lastSkipDecisionGate;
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
    lastUserContext = userContext;
    lastSkipDecisionGate = skipDecisionGate;
    return MealAnalysisResult(
      dishName: 'Almuerzo',
      items: [FoodItem(name: 'Pollo', estimatedGrams: 120, calories: 200, protein: 30, carbs: 0, fat: 8)],
      totalCalories: 200, totalProtein: 30, totalCarbs: 0, totalFat: 8, rawJson: '{}',
    );
  }
}

void main() {
  group('AnalysisQueue metered network & height-only scale cues', () {
    late Directory tempDir;
    late Database db;
    late _FakeBgService bg;
    late _FakeImageProcessor processor;
    late _CountingGate gate;
    late _FakeVision vision;

    setUpAll(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('queue_metered_test_');
      db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(version: 1, onCreate: (d, _) => DatabaseSchema.createAllTables(d)),
      );
      DatabaseService.instance.setDatabaseForTesting(db);
      final storage = FakeSecureStorage()
        ..data['gemini_api_key'] = 'test-key'
        ..data['gemini_selected_model'] = 'gemini-3.8-flash'
        ..data['gemini_thinking_level'] = 'AUTO'
        ..data['gemini_max_output_tokens'] = '8192';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(storage));
      SharedPreferences.setMockInitialValues({});
      await SettingsProfileController.instance.setLocale(const Locale('en'));
      FoodEntryController.resetInstance();
      DashboardController.resetInstance();
      bg = _FakeBgService();
      BackgroundAnalysisService.setMockInstance(bg);
      processor = _FakeImageProcessor(tempDir);
      ImageProcessingService.setMockInstance(processor);
      gate = _CountingGate();
      vision = _FakeVision();
      AnalysisQueueService.instance.clearAllTasksForTesting();
      AnalysisQueueService.instance.decisionGateOverride = gate;
      AnalysisQueueService.instance.visionFactoryOverride = ({required apiKey, required modelName, masterPrompt}) => vision;
    });

    tearDown(() async {
      AnalysisQueueService.instance.decisionGateOverride = null;
      AnalysisQueueService.instance.visionFactoryOverride = null;
      AnalysisQueueService.instance.clearAllTasksForTesting();
      BackgroundAnalysisService.resetInstance();
      ImageProcessingService.resetInstance();
      SecureStorageService.resetInstance();
      SettingsProfileController.resetInstance();
      FoodEntryController.resetInstance();
      DashboardController.resetInstance();
      await db.close();
      await DatabaseService.instance.closeForTesting();
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    Future<void> waitSettled(AnalysisTask task) async {
      bool done() => task.status == AnalysisStatus.completed || task.status == AnalysisStatus.failed;
      if (done()) return;
      final completer = Completer<void>();
      void listener() {
        if (done() && !completer.isCompleted) completer.complete();
      }
      AnalysisQueueService.instance.addListener(listener);
      try {
        await completer.future.timeout(const Duration(seconds: 5));
      } finally {
        AnalysisQueueService.instance.removeListener(listener);
      }
    }

    test('skips Decision Gate automatically and keeps 768px on metered network', () async {
      bg.metered = true;
      final task = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: Uint8List.fromList([1, 2, 3, 4, 5]),
        mealType: 'Almuerzo',
        date: DateTime(2026, 12, 27),
      );
      await waitSettled(task);
      expect(task.status, equals(AnalysisStatus.completed));
      expect(gate.calls, equals(0));
      expect(vision.lastSkipDecisionGate, isTrue);
      expect(processor.dimensions, equals([768]));
    });

    test('runs Decision Gate normally when network is unmetered', () async {
      bg.metered = false;
      final task = await AnalysisQueueService.instance.enqueueMealAnalysis(
        rawImageBytes: Uint8List.fromList([1, 2, 3, 4, 5]),
        mealType: 'Almuerzo',
        date: DateTime(2026, 12, 27),
      );
      await waitSettled(task);
      expect(task.status, equals(AnalysisStatus.completed));
      expect(gate.calls, equals(1));
      expect(vision.lastSkipDecisionGate, isFalse);
      expect(processor.dimensions, equals([768, 1024]));
    });

    test('appends height-only anatomical scale reference without caloric goals', () async {
      await DatabaseService.instance.saveUserProfile(UserProfile(
        id: 'primary', age: 28, gender: 'male', height: 170, weight: 65,
        bmr: 1600, tdee: 2200, targetCalories: 1573, targetProtein: 130, targetCarbs: 150, targetFat: 50,
        masterPrompt: 'Deficit 1573 kcal/day',
      ));
      final ctxEs = await AnalysisQueueContextHelper.appendCorrectionContext('Arepa', language: 'es');
      final ctxEn = await AnalysisQueueContextHelper.appendCorrectionContext(null, language: 'en');
      expect(ctxEs, contains('170 cm'));
      expect(ctxEs, contains('8.0 cm'));
      expect(ctxEs, isNot(contains('1573')));
      expect(ctxEn, contains('palm width ~8.0 cm'));
      expect(ctxEn, isNot(contains('Deficit')));
    });
  });
}
