import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/interfaces/decision_gate_service_interface.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/food_entry.controller.dart';
import 'package:food_tracker/features/food_entry/models/calibrated_dishware.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_detail_actions.dart';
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
  }) async {}
  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {}
}

class _FakeVision extends Fake implements IVisionModelProvider {
  double? diameter, depth;
  String? shape, pantry, language, thinking;
  int? maxTokens;
  bool? lastHighDetail;
  bool? lastSkipDecisionGate;
  int videoCalls = 0;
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
    bool skipDecisionGate = false,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
    bool highDetail = false,
  }) async {
    diameter = dishwareDiameterCm;
    depth = dishDepthCm;
    shape = dishShape;
    pantry = pantryContext;
    thinking = thinkingLevel;
    maxTokens = maxOutputTokens;
    this.language = language;
    lastHighDetail = highDetail;
    lastSkipDecisionGate = skipDecisionGate;
    return MealAnalysisResult(
      dishName: 'Sopa',
      items: [FoodItem(name: 'Caldo', estimatedGrams: 300, calories: 120, protein: 8, carbs: 12, fat: 4)],
      totalCalories: 120,
      totalProtein: 8,
      totalCarbs: 12,
      totalFat: 4,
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
    bool skipDecisionGate = false,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
    bool highDetail = false,
  }) async {
    videoCalls++;
    lastFramesCount = frameBytesList.length;
    this.language = language;
    lastSkipDecisionGate = skipDecisionGate;
    return MealAnalysisResult(
      dishName: 'Sopa 3D',
      items: [FoodItem(name: 'Caldo', estimatedGrams: 300, calories: 120, protein: 8, carbs: 12, fat: 4)],
      totalCalories: 120,
      totalProtein: 8,
      totalCarbs: 12,
      totalFat: 4,
      rawJson: '{}',
    );
  }
}

class _ThrowingMealController extends Fake implements FoodEntryController {
  @override
  Future<void> upsertMeal(Meal meal) async => throw StateError('sqlite locked');
}

class _CapturingMealController extends Fake implements FoodEntryController {
  Meal? lastMeal;
  @override
  Future<void> upsertMeal(Meal meal) async => lastMeal = meal;
}

class _RenameSpyImageService extends Fake implements ImageProcessingService {
  @override
  Future<String> renameMealImage({
    required String currentPath,
    required String newMealType,
    DateTime? date,
  }) async {
    final file = File(currentPath);
    final renamedPath = '${file.parent.path}/renamed_${file.uri.pathSegments.last}';
    file.renameSync(renamedPath);
    return renamedPath;
  }

  @override
  Future<void> deleteMealImage(String? filePath) async {}
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  group('meal_detail_actions reanalyzeMealWithAi Context Tests', () {
    late Directory tempDir;
    late File imgFile;
    late Database db;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('reanalyze_test_');
      imgFile = File('${tempDir.path}/dish.jpg')..writeAsBytesSync([1, 2, 3, 4]);
      db = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(version: 1, onCreate: (d, _) => DatabaseSchema.createAllTables(d)),
      );
      DatabaseService.instance.setDatabaseForTesting(db);
      final storage = _FakeStorage();
      storage.data['gemini_api_key'] = 'test-key';
      storage.data['gemini_thinking_level'] = 'HIGH';
      storage.data['gemini_max_output_tokens'] = '4096';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(storage));
      SharedPreferences.setMockInitialValues({});
      await SettingsProfileController.instance.setLocale(const Locale('en'));

      await DatabaseService.instance.dishwareDao.insertDishware(
        CalibratedDishware(id: 'd1', name: 'Deep Bowl', diameterCm: 18.0, depthCm: 7.0, shape: 'bowl', isDefault: true),
      );
      await db.insert('pantry_items', {
        'id': 'p1', 'name': 'Pan Integral', 'calories': 250, 'protein': 9, 'carbs': 45, 'fat': 3,
      });
    });

    tearDown(() async {
      FoodEntryController.resetInstance();
      ImageProcessingService.resetInstance();
      SecureStorageService.resetInstance();
      SettingsProfileController.resetInstance();
      await db.close();
      await DatabaseService.instance.closeForTesting();
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    testWidgets('passes dishwareDiameterCm, dishDepthCm, dishShape, pantryContext, and language', (tester) async {
      final vision = _FakeVision();
      MealAnalysisResult? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await reanalyzeMealWithAi(
                    context: context,
                    imagePath: imgFile.path,
                    currentDishName: 'Sopa',
                    currentNotes: 'Con pan',
                    currentItems: const [],
                    visionServiceOverride: vision,
                    fileBytesReader: (_) async => Uint8List.fromList([1, 2, 3, 4]),
                  );
                },
                child: const Text('Reanalyze'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Reanalyze'));
      await tester.pumpAndSettle();

      expect(result?.dishName, equals('Sopa'));
      expect(vision.diameter, equals(18.0));
      expect(vision.depth, equals(7.0));
      expect(vision.shape, equals('bowl'));
      expect(vision.pantry, contains('Pan Integral'));
      expect(vision.thinking, equals('HIGH'));
      expect(vision.maxTokens, equals(4096));
      expect(vision.language, equals('en'));
      expect(vision.lastHighDetail, isFalse);
      expect(vision.lastSkipDecisionGate, isTrue);
    });

    testWidgets('forwards highDetail: true when requested', (tester) async {
      final vision = _FakeVision();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  await reanalyzeMealWithAi(
                    context: context,
                    imagePath: imgFile.path,
                    currentDishName: 'Sopa',
                    currentNotes: '',
                    currentItems: const [],
                    highDetail: true,
                    visionServiceOverride: vision,
                    fileBytesReader: (_) async => Uint8List.fromList([1, 2, 3, 4]),
                  );
                },
                child: const Text('Reanalyze HD'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Reanalyze HD'));
      await tester.pumpAndSettle();
      expect(vision.lastHighDetail, isTrue);
    });

    testWidgets('supports non-Gemini provider key and forwards extraImagePaths', (tester) async {
      final storage = _FakeStorage()
        ..data['ai_inference_provider'] = AiInferenceProvider.openRouter.storageValue
        ..data['openrouter_api_key'] = 'or-key';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(storage));
      final extraFile = File('${tempDir.path}/angle2.jpg')..writeAsBytesSync([5, 6, 7]);
      final vision = _FakeVision();
      MealAnalysisResult? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await reanalyzeMealWithAi(
                    context: context,
                    imagePath: imgFile.path,
                    extraImagePaths: [extraFile.path],
                    currentDishName: 'Sopa',
                    currentNotes: '',
                    currentItems: const [],
                    visionServiceOverride: vision,
                    fileBytesReader: (_) async => Uint8List.fromList([1, 2, 3]),
                  );
                },
                child: const Text('Reanalyze OR'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Reanalyze OR'));
      await tester.pumpAndSettle();

      expect(result?.dishName, equals('Sopa 3D'));
      expect(vision.videoCalls, equals(1));
      expect(vision.lastFramesCount, equals(2));
      expect(vision.lastSkipDecisionGate, isTrue);
    });

    testWidgets('shows active non-Gemini provider name when API key is missing', (tester) async {
      final storage = _FakeStorage()
        ..data['ai_inference_provider'] = AiInferenceProvider.openRouter.storageValue;
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(storage));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  await reanalyzeMealWithAi(
                    context: context,
                    imagePath: imgFile.path,
                    currentDishName: 'Sopa',
                    currentNotes: '',
                    currentItems: const [],
                  );
                },
                child: const Text('Check Key'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Check Key'));
      await tester.pumpAndSettle();
      expect(find.textContaining('OpenRouter'), findsOneWidget);
    });

    testWidgets('saveMealEntry zeros micros when items cleared and rolls back rename on upsert error', (tester) async {
      final initial = Meal(
        id: 'm-micro',
        name: 'Avena',
        mealType: 'Desayuno',
        date: DateTime(2026, 12, 27),
        fiber: 8.0,
        sodium: 200.0,
        sugar: 12.0,
        imagePath: imgFile.path,
      );
      final captureCtrl = _CapturingMealController();
      FoodEntryController.setMockInstance(captureCtrl);
      bool saved = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  saved = await saveMealEntry(
                    context: context,
                    initialMeal: initial,
                    name: 'Avena',
                    mealType: 'Desayuno',
                    date: DateTime(2026, 12, 27),
                    imagePath: imgFile.path,
                    calories: 0,
                    protein: 0,
                    carbs: 0,
                    fat: 0,
                    fiber: 0,
                    sodium: 0,
                    sugar: 0,
                    notes: null,
                    items: const [],
                  );
                },
                child: const Text('Save Cleared'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Save Cleared'));
      await tester.pumpAndSettle();
      expect(saved, isTrue);
      expect(captureCtrl.lastMeal?.fiber, equals(0.0));
      expect(captureCtrl.lastMeal?.sodium, equals(0.0));
      expect(captureCtrl.lastMeal?.sugar, equals(0.0));

      FoodEntryController.setMockInstance(_ThrowingMealController());
      ImageProcessingService.setMockInstance(_RenameSpyImageService());
      late BuildContext capturedContext;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                capturedContext = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      await tester.runAsync(() async {
        saved = await saveMealEntry(
          context: capturedContext,
          initialMeal: initial,
          name: 'Avena',
          mealType: 'Cena',
          date: DateTime(2026, 12, 27),
          imagePath: imgFile.path,
          calories: 0,
          protein: 0,
          carbs: 0,
          fat: 0,
          notes: null,
          items: const [],
        );
      });
      await tester.pump();
      expect(saved, isFalse);
      expect(imgFile.existsSync(), isTrue);
    });
  });
}
