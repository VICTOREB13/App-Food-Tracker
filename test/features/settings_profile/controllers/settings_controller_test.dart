import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/ai/gemini_model_service.dart';
import 'package:food_tracker/core/services/platform/home_widget_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../support/fake_secure_storage.dart';

const String _mockApiResponse = '''
{
  "models": [
    {
      "name": "models/gemini-3.8-flash",
      "displayName": "Gemini 3.8 Flash",
      "description": "Ultra fast vision model",
      "supportedGenerationMethods": ["generateContent"],
      "inputModalities": ["TEXT", "IMAGE"]
    },
    {
      "name": "models/gemini-3.1-pro",
      "displayName": "Gemini 3.1 Pro",
      "description": "Deep reasoning model",
      "supportedGenerationMethods": ["generateContent"],
      "inputModalities": ["TEXT", "IMAGE"]
    },
    {
      "name": "models/gemini-3.5-flash-lite",
      "displayName": "Gemini 3.5 Flash Lite",
      "description": "Lightweight model",
      "supportedGenerationMethods": ["generateContent"],
      "inputModalities": ["TEXT", "IMAGE"]
    }
  ]
}
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('SettingsProfileController Unit Tests', () {
    late Database db;
    late FakeSecureStorage fakeStorage;
    late SettingsProfileController controller;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      fakeStorage = FakeSecureStorage();
      SecureStorageService.setMockInstance(SecureStorageService.withStorage(fakeStorage));

      db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE meals (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                meal_type TEXT NOT NULL,
                date TEXT NOT NULL,
                calories REAL NOT NULL,
                protein REAL NOT NULL,
                carbs REAL NOT NULL,
                fat REAL NOT NULL
              )
            ''');
            await db.execute('''
              CREATE TABLE pantry_items (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                category TEXT,
                calories REAL NOT NULL,
                protein REAL NOT NULL,
                carbs REAL NOT NULL,
                fat REAL NOT NULL,
                is_favorite INTEGER NOT NULL DEFAULT 0
              )
            ''');
            await DatabaseSchema.createUserProfileTable(db);
          },
        ),
      );
      DatabaseService.instance.setDatabaseForTesting(db);

      SettingsProfileController.resetInstance();
      controller = SettingsProfileController.instance;
    });

    tearDown(() async {
      await DatabaseService.instance.closeForTesting();
      SecureStorageService.resetInstance();
      SettingsProfileController.resetInstance();
    });

    test('Initial state before init has default values', () {
      expect(controller.geminiApiKey, isNull);
      expect(controller.hasApiKey, isFalse);
      expect(controller.selectedGeminiModel, isNull);
      expect(controller.usdaApiKey, isNull);
      expect(controller.hasUsdaApiKey, isFalse);
      expect(controller.availableGeminiModels, isEmpty);
      expect(controller.isLoadingModels, isFalse);
      expect(controller.isOnlineModels, isFalse);
      expect(controller.isLoading, isFalse);
    });

    test('init() without Gemini API key loads fallbacks and default model', () async {
      await controller.init();

      expect(controller.geminiApiKey, isNull);
      expect(controller.hasApiKey, isFalse);
      expect(controller.availableGeminiModels, isNotEmpty);
      expect(controller.availableGeminiModels.length, equals(GeminiModelService.fallbackModels.length));
      expect(controller.isOnlineModels, isFalse);
      expect(controller.selectedGeminiModel, equals(GeminiModelService.fallbackModels.first.name));
    });

    test('init() with stored Gemini API key queries online models via GeminiModelService', () async {
      await fakeStorage.write(key: 'gemini_api_key', value: 'AIzaSyTest123');
      await fakeStorage.write(key: 'gemini_selected_model', value: 'gemini-3.8-flash');
      await fakeStorage.write(key: 'usda_api_key', value: 'USDA_KEY_456');

      final mockClient = MockClient((request) async {
        return http.Response(_mockApiResponse, 200);
      });
      controller.setGeminiModelServiceForTesting(GeminiModelService(client: mockClient));

      await controller.init();

      expect(controller.geminiApiKey, equals('AIzaSyTest123'));
      expect(controller.hasApiKey, isTrue);
      expect(controller.usdaApiKey, equals('USDA_KEY_456'));
      expect(controller.hasUsdaApiKey, isTrue);
      expect(controller.selectedGeminiModel, equals('gemini-3.8-flash'));
      expect(controller.isOnlineModels, isTrue);
      expect(controller.availableGeminiModels.length, equals(3));
      expect(controller.availableGeminiModels[0].name, equals('gemini-3.8-flash'));
    });

    test('saveApiKey() saves key to SecureStorage and refreshes models', () async {
      final mockClient = MockClient((request) async {
        return http.Response(_mockApiResponse, 200);
      });
      controller.setGeminiModelServiceForTesting(GeminiModelService(client: mockClient));

      bool notified = false;
      controller.addListener(() => notified = true);

      await controller.saveApiKey('AIzaSyNewKey');

      expect(controller.geminiApiKey, equals('AIzaSyNewKey'));
      expect(controller.hasApiKey, isTrue);
      expect(await SecureStorageService.instance.getGeminiApiKey(), equals('AIzaSyNewKey'));
      expect(controller.isOnlineModels, isTrue);
      expect(controller.availableGeminiModels.length, equals(3));
      expect(notified, isTrue);
    });

    test('saveApiKey("") deletes key and resets to fallback offline models', () async {
      await controller.saveApiKey('AIzaSyOldKey');
      expect(controller.hasApiKey, isTrue);

      await controller.saveApiKey('');

      expect(controller.geminiApiKey, isNull);
      expect(controller.hasApiKey, isFalse);
      expect(await SecureStorageService.instance.getGeminiApiKey(), isNull);
      expect(controller.isOnlineModels, isFalse);
      expect(controller.availableGeminiModels.length, equals(GeminiModelService.fallbackModels.length));
    });

    test('saveSelectedGeminiModel() updates model and persists to SecureStorage', () async {
      bool notified = false;
      controller.addListener(() => notified = true);

      await controller.saveSelectedGeminiModel('gemini-3.1-pro');

      expect(controller.selectedGeminiModel, equals('gemini-3.1-pro'));
      expect(await SecureStorageService.instance.getSelectedGeminiModel(), equals('gemini-3.1-pro'));
      expect(notified, isTrue);

      // Deleting selection
      await controller.saveSelectedGeminiModel('');
      expect(controller.selectedGeminiModel, isNull);
      expect(await SecureStorageService.instance.getSelectedGeminiModel(), isNull);
    });

    test('saveUsdaApiKey() updates key and persists to SecureStorage', () async {
      bool notified = false;
      controller.addListener(() => notified = true);

      await controller.saveUsdaApiKey('DEMO_USDA_API_KEY');

      expect(controller.usdaApiKey, equals('DEMO_USDA_API_KEY'));
      expect(controller.hasUsdaApiKey, isTrue);
      expect(await SecureStorageService.instance.getUsdaApiKey(), equals('DEMO_USDA_API_KEY'));
      expect(notified, isTrue);

      // Deleting key
      await controller.saveUsdaApiKey('');
      expect(controller.usdaApiKey, isNull);
      expect(controller.hasUsdaApiKey, isFalse);
      expect(await SecureStorageService.instance.getUsdaApiKey(), isNull);
    });

    test('loadAvailableGeminiModels() catches errors and falls back gracefully', () async {
      await fakeStorage.write(key: 'gemini_api_key', value: 'error-prone-key');
      await controller.init();

      final mockClient = MockClient((request) async {
        return http.Response('{"error": "Quota exceeded"}', 429);
      });
      controller.setGeminiModelServiceForTesting(GeminiModelService(client: mockClient));

      await controller.loadAvailableGeminiModels(forceRefresh: true);

      // Gracefully falls back without throwing unhandled exception
      expect(controller.isOnlineModels, isFalse);
      expect(controller.availableGeminiModels.length, equals(GeminiModelService.fallbackModels.length));
      expect(controller.selectedGeminiModel, isNotNull);
    });

    test('saveDailyGoals() updates goals in storage and refreshes MealController', () async {
      const newGoals = DailyGoals(
        calories: 2500,
        protein: 160,
        carbs: 260,
        fat: 75,
      );

      await controller.saveDailyGoals(newGoals);

      expect(controller.dailyGoals.calories, equals(2500));
      expect(controller.dailyGoals.protein, equals(160));
      final storedGoals = await SecureStorageService.instance.getDailyGoals();
      expect(storedGoals.calories, equals(2500));
    });

    test('saveDailyGoals() synchronizes UserProfile in SQLite and updates Master Prompt when profile exists', () async {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS user_profile (
          id TEXT PRIMARY KEY,
          name TEXT,
          age INTEGER NOT NULL,
          gender TEXT NOT NULL,
          height REAL NOT NULL,
          weight REAL NOT NULL,
          activity_level TEXT NOT NULL,
          body_goal TEXT NOT NULL,
          estimated_steps INTEGER NOT NULL DEFAULT 8000,
          bmr REAL NOT NULL,
          tdee REAL NOT NULL,
          target_calories REAL NOT NULL,
          target_protein REAL NOT NULL,
          target_carbs REAL NOT NULL,
          target_fat REAL NOT NULL,
          master_prompt TEXT,
          updated_at TEXT NOT NULL
        )
      ''');

      final initialProfile = UserProfile(
        name: 'Victor Test',
        age: 29,
        gender: 'male',
        height: 177.0,
        weight: 75.0,
        activityLevel: 'moderate',
        bodyGoal: 'fat_loss',
        bmr: 1700.0,
        tdee: 2500.0,
        targetCalories: 2000.0,
        targetProtein: 150.0,
        targetCarbs: 200.0,
        targetFat: 60.0,
      );
      await DatabaseService.instance.saveUserProfile(initialProfile);

      const modifiedGoals = DailyGoals(
        calories: 2200,
        protein: 165,
        carbs: 230,
        fat: 65,
      );

      await controller.saveDailyGoals(modifiedGoals);

      // Verify UserProfile was updated in SQLite
      final updatedProfile = await DatabaseService.instance.getUserProfile();
      expect(updatedProfile, isNotNull);
      expect(updatedProfile!.targetCalories, equals(2200.0));
      expect(updatedProfile.targetProtein, equals(165.0));
      expect(updatedProfile.targetCarbs, equals(230.0));
      expect(updatedProfile.targetFat, equals(65.0));
      expect(updatedProfile.masterPrompt, contains('2200 kcal/día'));

      // Verify Master Prompt was updated in SecureStorage
      final storedPrompt = await SecureStorageService.instance.getMasterPrompt();
      expect(storedPrompt, contains('2200 kcal/día'));
    });

    test('setLocale persists app_locale_code and synchronizes HomeWidgetService', () async {
      SharedPreferences.setMockInitialValues({});
      expect(controller.currentLocale, isNull);

      await controller.setLocale(const Locale('en'));
      expect(controller.currentLocale, equals(const Locale('en')));
      expect(HomeWidgetService.instance.currentLocale, equals(const Locale('en')));

      await controller.setLocale(const Locale('es'));
      expect(controller.currentLocale, equals(const Locale('es')));
      expect(HomeWidgetService.instance.currentLocale, equals(const Locale('es')));
    });

    test('loadLocale loads stored locale, notifies listeners, and synchronizes HomeWidgetService', () async {
      SharedPreferences.setMockInitialValues({'app_locale_code': 'en'});
      expect(controller.currentLocale, isNull);
      var notifyCount = 0;
      controller.addListener(() => notifyCount++);

      await controller.loadLocale();
      expect(controller.currentLocale, equals(const Locale('en')));
      expect(HomeWidgetService.instance.currentLocale, equals(const Locale('en')));
      expect(notifyCount, equals(1));
    });

    test('loadLocale with no stored locale does not notify and defaults HomeWidgetService to es', () async {
      SharedPreferences.setMockInitialValues({});
      expect(controller.currentLocale, isNull);
      var notifyCount = 0;
      controller.addListener(() => notifyCount++);

      await controller.loadLocale();
      expect(controller.currentLocale, isNull);
      expect(HomeWidgetService.instance.currentLocale, equals(const Locale('es')));
      expect(notifyCount, equals(0));
    });
  });

  group('SettingsProfileController File Backup Integration Tests', () {
    late Database db;
    late SettingsProfileController controller;
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('settings_controller_test_');

      db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (db, version) async {
            await DatabaseSchema.createAllTables(db);
          },
        ),
      );
      DatabaseService.instance.setDatabaseForTesting(db);
      SettingsProfileController.resetInstance();
      controller = SettingsProfileController.instance;
    });

    tearDown(() async {
      await DatabaseService.instance.closeForTesting();
      SettingsProfileController.resetInstance();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('exportBackupToFile and importBackupFromFile execute end-to-end', () async {
      await DatabaseService.instance.insertMeal(
        Meal(id: 'm_ctrl', name: 'Meal Test File', calories: 400),
      );

      final file = await controller.exportBackupToFile(customDirectoryPath: tempDir.path);
      expect(await file.exists(), isTrue);
      expect(file.path.endsWith('.json'), isTrue);

      final backups = await controller.listBackups(customDirectoryPath: tempDir.path);
      expect(backups.any((f) => f.path == file.path), isTrue);

      final importRes = await controller.importBackupFromFile(file);
      expect(importRes['imported_meals'], equals(1));
    });
  });
}
