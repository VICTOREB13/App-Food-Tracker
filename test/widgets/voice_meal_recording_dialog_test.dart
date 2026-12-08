import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/dashboard/widgets/voice_meal_recording_dialog.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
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
  String? capturedPantry, capturedThinking, capturedLanguage;
  int? capturedMaxTokens;

  @override
  Future<MealAnalysisResult> analyzeMealText({
    required String textPrompt,
    String? overrideModel,
    String? pantryContext,
    String? thinkingLevel,
    int? maxOutputTokens,
    String language = 'es',
  }) async {
    capturedPantry = pantryContext;
    capturedThinking = thinkingLevel;
    capturedMaxTokens = maxOutputTokens;
    capturedLanguage = language;
    return MealAnalysisResult(
      dishName: 'Omelette',
      items: [FoodItem(name: 'Huevo', estimatedGrams: 120, calories: 180, protein: 14, carbs: 1, fat: 13)],
      totalCalories: 180,
      totalProtein: 14,
      totalCarbs: 1,
      totalFat: 13,
      rawJson: '{}',
    );
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('showVoiceMealRecordingDialog renders recording dialog and allows text entry', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showVoiceMealRecordingDialog(context),
              child: const Text('Open Voice Dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Voice Dialog'));
    await tester.pumpAndSettle();

    expect(find.text('Dictado por Voz'), findsOneWidget);
    expect(find.byIcon(Icons.mic_none), findsWidgets);
    expect(find.text('Analizar con IA'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Omelette con queso y espinaca');
    expect(find.text('Omelette con queso y espinaca'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(find.text('Dictado por Voz'), findsNothing);
  });

  group('VoiceMealRecordingDialog Saved Config Tests', () {
    late Database db;

    setUp(() async {
      db = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(version: 1, onCreate: (d, _) => DatabaseSchema.createAllTables(d)),
      );
      DatabaseService.instance.setDatabaseForTesting(db);
      FoodEntryController.resetInstance();
      MealController.resetInstance();

      final storage = _FakeStorage();
      storage.data['gemini_api_key'] = 'test-key';
      storage.data['gemini_selected_model'] = 'gemini-3.6-flash';
      storage.data['user_master_prompt'] = 'Low sodium';
      storage.data['gemini_thinking_level'] = 'HIGH';
      storage.data['gemini_max_output_tokens'] = '4096';
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(storage));
      SharedPreferences.setMockInitialValues({});
      await SettingsProfileController.instance.setLocale(const Locale('en'));
      await db.insert('pantry_items', {
        'id': 'p1', 'name': 'Queso Blanco', 'calories': 260, 'protein': 18, 'carbs': 2, 'fat': 20,
      });
    });

    tearDown(() async {
      SecureStorageService.resetInstance();
      SettingsProfileController.resetInstance();
      FoodEntryController.resetInstance();
      MealController.resetInstance();
      await db.close();
      await DatabaseService.instance.closeForTesting();
    });

    testWidgets('voice dialog loads saved model, masterPrompt, pantryContext, thinkingLevel, and language', (tester) async {
      final fakeVision = _FakeVision();
      String? capturedModel, capturedPrompt;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showVoiceMealRecordingDialog(
                  context,
                  visionFactory: ({required apiKey, required modelName, masterPrompt}) {
                    capturedModel = modelName;
                    capturedPrompt = masterPrompt;
                    return fakeVision;
                  },
                ),
                child: const Text('Open Voice'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Voice'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Two eggs with cheese');
      await tester.tap(find.text('Analizar con IA'));
      await tester.pumpAndSettle();

      expect(capturedModel, equals('gemini-3.6-flash'));
      expect(capturedPrompt, equals('Low sodium'));
      expect(fakeVision.capturedPantry, contains('Queso Blanco'));
      expect(fakeVision.capturedThinking, equals('HIGH'));
      expect(fakeVision.capturedMaxTokens, equals(4096));
      expect(fakeVision.capturedLanguage, equals('en'));
    });
  });
}
