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
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/models/calibrated_dishware.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_analysis_result.dart';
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

class _FakeVision extends Fake implements GeminiVisionService {
  double? diameter, depth;
  String? shape, pantry, language, thinking;
  int? maxTokens;
  bool? lastHighDetail;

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
  });
}
