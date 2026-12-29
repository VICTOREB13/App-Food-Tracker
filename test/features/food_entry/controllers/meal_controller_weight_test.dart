import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/features/biometrics_weight/biometrics_weight.controller.dart';
import 'package:food_tracker/features/biometrics_weight/models/weight_log.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/features/biometrics_weight/services/metabolic_calculator.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

class _FakeSecureStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> _data = {};
  @override
  Future<String?> read({required String key, AppleOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions}) async => _data[key];
  @override
  Future<void> write({required String key, required String? value, AppleOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions}) async {
    if (value != null) { _data[key] = value; } else { _data.remove(key); }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE meals (
              id TEXT PRIMARY KEY,
              name TEXT NOT NULL,
              meal_type TEXT NOT NULL,
              date TEXT NOT NULL,
              image_path TEXT,
              calories REAL NOT NULL,
              protein REAL NOT NULL,
              carbs REAL NOT NULL,
              fat REAL NOT NULL,
              notes TEXT,
              ai_breakdown_json TEXT
            )
          ''');

          await db.execute('''
            CREATE TABLE pantry_items (
              id TEXT PRIMARY KEY,
              name TEXT NOT NULL,
              brand TEXT,
              category TEXT,
              calories REAL NOT NULL,
              protein REAL NOT NULL,
              carbs REAL NOT NULL,
              fat REAL NOT NULL,
              is_favorite INTEGER NOT NULL DEFAULT 0
            )
          ''');

          await db.execute('''
            CREATE TABLE weight_logs (
              id TEXT PRIMARY KEY,
              date TEXT NOT NULL,
              weight REAL NOT NULL,
              notes TEXT
            )
          ''');

          await db.execute('''
            CREATE TABLE user_profile (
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

          await db.execute('CREATE INDEX IF NOT EXISTS idx_weight_logs_date ON weight_logs(date);');
        },
      ),
    );

    SecureStorageService.setMockInstance(SecureStorageService.withStorage(_FakeSecureStorage()));
    DatabaseService.instance.setDatabaseForTesting(db);
  });

  tearDown(() async {
    await db.close();
    await DatabaseService.instance.closeForTesting();
    SecureStorageService.resetInstance();
  });

  group('MealController Weight Tracking State & Reactivity Tests', () {
    test('Estado inicial de weightLogs está vacío y selectedWeightDays es 30 por defecto', () async {
      final controller = MealController.instance;
      await controller.loadWeightLogs();

      expect(controller.weightLogs, isEmpty);
      expect(controller.latestWeightLog, isNull);
      expect(controller.currentWeight, isNull);
      expect(controller.selectedWeightDays, equals(30));
    });

    test('recordWeight persiste registro, actualiza latestWeightLog y notifica a listeners', () async {
      final controller = MealController.instance;
      int notificationCount = 0;
      controller.addListener(() {
        notificationCount++;
      });

      await controller.recordWeight(78.5, notes: 'Ayuno matutino');

      expect(controller.weightLogs.length, equals(1));
      expect(controller.latestWeightLog, isNotNull);
      expect(controller.latestWeightLog!.weight, equals(78.5));
      expect(controller.latestWeightLog!.notes, equals('Ayuno matutino'));
      expect(controller.currentWeight, equals(78.5));
      expect(notificationCount, greaterThan(0));

      // Check record persisted in SQLite
      final inDb = await DatabaseService.instance.getLatestWeightLog();
      expect(inDb, isNotNull);
      expect(inDb!.weight, equals(78.5));
    });

    test('deleteWeight elimina registro por ID y actualiza el estado', () async {
      final controller = MealController.instance;

      await controller.recordWeight(80.0, notes: 'Log 1');
      final firstLogId = controller.latestWeightLog!.id;

      await controller.recordWeight(79.5, notes: 'Log 2');
      expect(controller.weightLogs.length, equals(2));

      await controller.deleteWeight(firstLogId);

      expect(controller.weightLogs.length, equals(1));
      expect(controller.weightLogs.any((l) => l.id == firstLogId), isFalse);
    });

    test('Encapsulación: weightLogs retorna una lista inmutable (UnmodifiableListView)', () {
      final controller = MealController.instance;
      expect(
        () => controller.weightLogs.add(WeightLog(weight: 70.0)),
        throwsA(isA<UnsupportedError>()),
      );
    });

    test('loadWeightLogs con parámetro days actualiza selectedWeightDays y filtra rango', () async {
      final controller = MealController.instance;
      final now = DateTime.now();

      // Insert directly into SQLite: 1 log today, 1 log 15 days ago, 1 log 45 days ago
      final service = DatabaseService.instance;
      await service.insertWeightLog(WeightLog(id: 'd-today', date: now, weight: 75.0));
      await service.insertWeightLog(WeightLog(id: 'd-15', date: now.subtract(const Duration(days: 15)), weight: 75.8));
      await service.insertWeightLog(WeightLog(id: 'd-45', date: now.subtract(const Duration(days: 45)), weight: 76.5));

      // 1. Load last 7 days (should return only 1 log)
      await controller.loadWeightLogs(days: 7);
      expect(controller.selectedWeightDays, equals(7));
      expect(controller.weightLogs.length, equals(1));
      expect(controller.weightLogs.first.id, equals('d-today'));

      // 2. Load last 30 days (should return 2 logs)
      await controller.loadWeightLogs(days: 30);
      expect(controller.selectedWeightDays, equals(30));
      expect(controller.weightLogs.length, equals(2));

      // 3. Load last 90 days (should return all 3 logs)
      await controller.loadWeightLogs(days: 90);
      expect(controller.selectedWeightDays, equals(90));
      expect(controller.weightLogs.length, equals(3));

      // 4. Load days <= 0 (historical all records via getAllWeightLogs)
      await controller.loadWeightLogs(days: 0);
      expect(controller.selectedWeightDays, equals(0));
      expect(controller.weightLogs.length, equals(3));
    });

    test('loadWeightLogs maneja errores de BD preservando estado previo y exponiendo errorMessage', () async {
      final controller = MealController.instance;
      final previousIds = controller.weightLogs.map((l) => l.id).toList();
      final previousLatestId = controller.latestWeightLog?.id;

      // Close the underlying database to induce an exception
      await db.close();

      // Should not throw and should preserve visible state while recording error
      await controller.loadWeightLogs();
      expect(controller.weightLogs.map((l) => l.id).toList(), equals(previousIds));
      expect(controller.latestWeightLog?.id, equals(previousLatestId));
      expect(BiometricsWeightController.instance.errorMessage, isNotNull);
    });

    test('recordWeight y addWeightLog sincronizan automáticamente UserProfile y recalculan BMR/TDEE', () async {
      final controller = MealController.instance;

      // Seed initial UserProfile in SQLite
      final initialProfile = MetabolicCalculator.calculateProfile(
        name: 'Test Comensal',
        age: 30,
        gender: 'male',
        height: 180.0,
        weight: 85.0,
        activityLevel: 'moderate',
        bodyGoal: 'maintenance',
      );
      await DatabaseService.instance.saveUserProfile(initialProfile);

      // Record a new weight via addWeightLog alias
      await controller.addWeightLog(82.0, notes: 'Progreso de pesaje');

      // Verify UserProfile in SQLite was automatically updated with new weight and recalculated BMR/TDEE
      final updatedProfile = await DatabaseService.instance.getUserProfile();
      expect(updatedProfile, isNotNull);
      expect(updatedProfile!.weight, equals(82.0));
      expect(updatedProfile.bmr, equals(MetabolicCalculator.calculateBmr(
        gender: 'male',
        weightKg: 82.0,
        heightCm: 180.0,
        age: 30,
      )));
      expect(updatedProfile.masterPrompt, contains('82.0 kg'));
    });

    test('recordWeight con peso decimal (74.85 kg) preserva metas personalizadas (1597 kcal) sin deriva', () async {
      final controller = MealController.instance;

      // Seed initial UserProfile with custom daily goals in SQLite
      final initialProfile = MetabolicCalculator.calculateProfile(
        name: 'Carlos Custom',
        age: 28,
        gender: 'male',
        height: 175.0,
        weight: 76.0,
        activityLevel: 'moderate',
        bodyGoal: 'fat_loss',
      ).copyWith(
        targetCalories: 1597.0,
        targetProtein: 145.0,
        targetCarbs: 160.0,
        targetFat: 42.0,
      );
      await DatabaseService.instance.saveUserProfile(initialProfile);

      // Record decimal weight
      await controller.recordWeight(74.85, notes: 'Pesaje matutino preciso');

      // Verify UserProfile in SQLite preserves custom goals exactly and updates weight without float drift
      final updatedProfile = await DatabaseService.instance.getUserProfile();
      expect(updatedProfile, isNotNull);
      expect(updatedProfile!.weight, equals(74.85));
      expect(updatedProfile.targetCalories, equals(1597.0));
      expect(updatedProfile.targetProtein, equals(145.0));
      expect(updatedProfile.targetCarbs, equals(160.0));
      expect(updatedProfile.targetFat, equals(42.0));
      expect(updatedProfile.masterPrompt, contains('74.85 kg'));
      expect(updatedProfile.masterPrompt, contains('1597 kcal'));
    });

    test('recordWeight recalcula metas automáticamente si el perfil usa metas automáticas (H-03)', () async {
      final controller = MealController.instance;

      final initialProfile = MetabolicCalculator.calculateProfile(
        name: 'Ana Auto',
        age: 30,
        gender: 'female',
        height: 165.0,
        weight: 80.0,
        activityLevel: 'moderate',
        bodyGoal: 'fat_loss',
      );
      await DatabaseService.instance.saveUserProfile(initialProfile);

      await controller.recordWeight(75.0, notes: 'Progreso -5kg');

      final updatedProfile = await DatabaseService.instance.getUserProfile();
      expect(updatedProfile, isNotNull);
      expect(updatedProfile!.weight, equals(75.0));

      final expectedBmr = MetabolicCalculator.calculateBmr(gender: 'female', weightKg: 75.0, heightCm: 165.0, age: 30);
      final expectedTdee = MetabolicCalculator.calculateTdee(bmr: expectedBmr, activityLevel: 'moderate');
      final expectedCals = MetabolicCalculator.calculateCaloricGoal(tdee: expectedTdee, bmr: expectedBmr, bodyGoal: 'fat_loss');
      final expectedMacros = MetabolicCalculator.calculateMacros(targetCalories: expectedCals, weightKg: 75.0, bodyGoal: 'fat_loss', heightCm: 165.0, gender: 'female');

      expect(updatedProfile.targetCalories, equals(expectedCals));
      expect(updatedProfile.targetProtein, equals(expectedMacros.protein));
      expect(controller.dailyGoals.calories, equals(expectedCals));
    });

    test('recordWeight preserva macros personalizadas aun cuando las calorias coinciden con auto (H-03)', () async {
      final controller = MealController.instance;

      final autoProfile = MetabolicCalculator.calculateProfile(
        name: 'David Custom Macros',
        age: 26,
        gender: 'male',
        height: 178.0,
        weight: 80.0,
        activityLevel: 'moderate',
        bodyGoal: 'maintenance',
      );
      // Keep auto calories but customize macros (e.g., high protein / low carb)
      final customProfile = autoProfile.copyWith(
        targetProtein: autoProfile.targetProtein + 40.0,
        targetCarbs: autoProfile.targetCarbs - 40.0,
      );
      await DatabaseService.instance.saveUserProfile(customProfile);

      await controller.recordWeight(79.0, notes: 'Leve bajada');

      final updated = await DatabaseService.instance.getUserProfile();
      expect(updated, isNotNull);
      expect(updated!.weight, equals(79.0));
      expect(updated.targetProtein, equals(customProfile.targetProtein));
      expect(updated.targetCarbs, equals(customProfile.targetCarbs));
      expect(controller.dailyGoals.protein, equals(customProfile.targetProtein));
    });
  });
}
