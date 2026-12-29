import 'dart:io';
import 'dart:ui' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/app/di/service_locator.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/core/interfaces/image_processing_service_interface.dart';
import 'package:food_tracker/core/interfaces/notification_service_interface.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/ports/app_widget_sync_port.dart';
import 'package:food_tracker/core/ports/secure_storage_port.dart';
import 'package:food_tracker/core/services/export/clinical_share_service.dart';
import 'package:food_tracker/core/services/platform/background_analysis_service.dart';
import 'package:food_tracker/core/services/platform/home_widget_service.dart';
import 'package:food_tracker/core/services/platform/local_telemetry_service.dart';
import 'package:food_tracker/core/services/platform/notification_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/features/biometrics_weight/biometrics_weight.dart';
import 'package:food_tracker/features/dashboard/dashboard.controller.dart';
import 'package:food_tracker/features/data_backup/data_backup.controller.dart';
import 'package:food_tracker/features/data_backup/services/backup_service.dart';
import 'package:food_tracker/features/fasting_tracker/fasting_tracker.dart';
import 'package:food_tracker/features/food_entry/food_entry.controller.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_service.dart';
import 'package:food_tracker/features/food_entry/services/correction_memory_service.dart';
import 'package:food_tracker/features/food_entry/services/food_search_coordinator.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/features/food_entry/services/quick_log_suggestions_service.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_detail_image_helper.dart';
import 'package:food_tracker/features/pantry_inventory/pantry_inventory.controller.dart';
import 'package:food_tracker/features/settings_profile/models/user_profile.dart';

class _FakeMealDao extends Fake implements IMealDao {
  final List<String> deletedIds = [];
  @override
  Future<int> deleteMeal(String id) async {
    deletedIds.add(id);
    return 1;
  }

  @override
  Future<List<Meal>> getMealsForDay(DateTime day) async => const [];

  @override
  Future<List<String>> getDistinctMealDates() async => const [];
}

class _FakeDishwareDao extends Fake implements IDishwareDao {}

class _FakeTemplateDao extends Fake implements IMealTemplateDao {}

class _FakeWeightLogDao extends Fake implements IWeightLogDao {
  final List<WeightLog> inserted = [];
  @override
  Future<int> insertWeightLog(WeightLog log) async {
    inserted.add(log);
    return 1;
  }

  @override
  Future<List<WeightLog>> getWeightLogsLastDays(int days) async => List.of(inserted);

  @override
  Future<WeightLog?> getLatestWeightLog() async => inserted.isEmpty ? null : inserted.last;
}

class _FakeUserProfileDao extends Fake implements IUserProfileDao {
  UserProfile? saved;
  _FakeUserProfileDao([this.saved]);
  @override
  Future<UserProfile?> getUserProfile({String id = 'primary'}) async => saved;

  @override
  Future<int> saveUserProfile(UserProfile profile) async {
    saved = profile;
    return 1;
  }
}

class _FakeFastingDao extends Fake implements IFastingDao {
  FastingLog? active;
  int inserts = 0;
  int updates = 0;
  @override
  Future<FastingLog?> getActiveFastingLog() async => active;

  @override
  Future<int> insertFastingLog(FastingLog log) async {
    inserts++;
    active = log;
    return 1;
  }

  @override
  Future<int> updateFastingLog(FastingLog log) async {
    updates++;
    active = log.isActive ? log : null;
    return 1;
  }
}

class _FakeImageService extends Fake implements IImageProcessingService {
  final List<String?> deletedPaths = [];
  @override
  Future<void> deleteMealImage(String? filePath) async {
    deletedPaths.add(filePath);
  }
}

class _FakeSecureStorage extends Fake implements ISecureStoragePort {
  String? masterPrompt;
  DailyGoals goals = const DailyGoals();
  @override
  Future<DailyGoals> getDailyGoals() async => goals;

  @override
  Future<void> setDailyGoals(DailyGoals value) async {
    goals = value;
  }

  @override
  Future<void> setMasterPrompt(String prompt) async {
    masterPrompt = prompt;
  }
}

class _FakeNotificationService extends Fake implements INotificationService {
  int scheduledCount = 0;
  int cancelledCount = 0;
  @override
  Future<void> scheduleFastingCompleted({
    required DateTime scheduledTime,
    required double targetHours,
    String? title,
    String? body,
  }) async {
    scheduledCount++;
  }

  @override
  Future<void> cancelFastingReminder() async {
    cancelledCount++;
  }
}

class _FakeHomeWidgetService extends Fake implements HomeWidgetService {
  int fastingUpdates = 0;
  int summaryUpdates = 0;
  @override
  Future<void> updateFastingData({
    required bool isActive,
    required String timeFormatted,
    required int targetHours,
  }) async {
    fastingUpdates++;
  }

  @override
  Future<void> updateFromDailyTotals({
    required double consumedCalories,
    required double targetCalories,
    required double consumedProtein,
    required double targetProtein,
    required double consumedCarbs,
    required double targetCarbs,
    required double consumedFat,
    required double targetFat,
    int streakCount = 0,
  }) async {
    summaryUpdates++;
  }
}

class _FakeWidgetSyncPort extends Fake implements IAppWidgetSyncPort {
  int updates = 0;
  @override
  Future<void> saveLocaleStrings([Locale? locale]) async {}

  @override
  Future<void> saveSummaryData({
    required int caloriesConsumed,
    required int caloriesTarget,
    required int caloriesLeft,
    required int proteinConsumed,
    required int proteinLeft,
    required int carbsConsumed,
    required int carbsLeft,
    required int fatConsumed,
    required int fatLeft,
    int streakCount = 0,
  }) async {}

  @override
  Future<void> updateWidgets() async {
    updates++;
  }
}

class _FakeDatabaseService extends Fake implements IDatabaseService {
  final List<String> deletedMealIds = [];
  @override
  Future<int> deleteMeal(String id) async {
    deletedMealIds.add(id);
    return 1;
  }

  @override
  Future<List<Meal>> getMealsForDay(DateTime day) async => const [];

  @override
  Future<List<String>> getDistinctMealDates() async => const [];
}

class _FakeDataBackupController extends Fake implements DataBackupController {
  @override
  Future<String> exportToJsonString() async => '{"source":"fake_controller"}';

  @override
  Future<Directory> resolveBackupDirectory({String? customDirectoryPath}) async =>
      Directory(customDirectoryPath ?? '.');
}

class _FakeTelemetryService extends Fake implements LocalTelemetryService {}

void main() {
  setUp(() async {
    await resetServiceLocator();
  });

  tearDown(() async {
    await resetServiceLocator();
  });

  group('ServiceLocator pure DI registrations (Issue #68)', () {
    test('registers and resolves all required services and controllers in testing mode', () {
      setupServiceLocator(isTesting: true);

      expect(getIt<AnalysisQueueService>(), same(AnalysisQueueService.instance));
      expect(getIt<ImageProcessingService>(), same(ImageProcessingService.instance));
      expect(getIt<IImageProcessingService>(), same(ImageProcessingService.instance));
      expect(getIt<SecureStorageService>(), same(SecureStorageService.instance));
      expect(getIt<BackgroundAnalysisService>(), same(BackgroundAnalysisService.instance));
      expect(getIt<CorrectionMemoryService>(), same(CorrectionMemoryService.instance));
      expect(getIt<LocalTelemetryService>(), same(LocalTelemetryService.instance));
      expect(getIt<DatabaseService>(), same(DatabaseService.instance));
      expect(getIt<IDatabaseService>(), same(DatabaseService.instance));
      expect(getIt<NotificationService>(), same(NotificationService.instance));
      expect(getIt<INotificationService>(), same(NotificationService.instance));
      expect(getIt<ClinicalShareService>(), same(ClinicalShareService.instance));
      expect(getIt<FoodSearchCoordinator>(), same(FoodSearchCoordinator.instance));
      expect(getIt<QuickLogSuggestionsService>(), same(QuickLogSuggestionsService.instance));
      expect(getIt<PantryInventoryController>(), same(PantryInventoryController.instance));
      expect(getIt<DataBackupController>(), same(DataBackupController.instance));
      expect(AnalysisQueueService.instance.onMealCommitted, isNotNull);
    });

    test('resetServiceLocator clears AnalysisQueueService.onMealCommitted hook', () async {
      setupServiceLocator(isTesting: true);
      expect(AnalysisQueueService.instance.onMealCommitted, isNotNull);

      await resetServiceLocator();
      expect(AnalysisQueueService.instance.onMealCommitted, isNull);
    });

    test('setupServiceLocator is idempotent and resetServiceLocator clears new entries', () async {
      setupServiceLocator(isTesting: true);
      setupServiceLocator(isTesting: true);
      expect(getIt.isRegistered<BackgroundAnalysisService>(), isTrue);
      expect(getIt.isRegistered<CorrectionMemoryService>(), isTrue);
      expect(getIt.isRegistered<LocalTelemetryService>(), isTrue);
      expect(getIt.isRegistered<FoodSearchCoordinator>(), isTrue);
      expect(getIt.isRegistered<QuickLogSuggestionsService>(), isTrue);
      expect(getIt.isRegistered<PantryInventoryController>(), isTrue);
      expect(getIt.isRegistered<DataBackupController>(), isTrue);
      expect(getIt.isRegistered<ClinicalShareService>(), isTrue);

      await resetServiceLocator();
      expect(getIt.isRegistered<BackgroundAnalysisService>(), isFalse);
      expect(getIt.isRegistered<CorrectionMemoryService>(), isFalse);
      expect(getIt.isRegistered<LocalTelemetryService>(), isFalse);
      expect(getIt.isRegistered<FoodSearchCoordinator>(), isFalse);
      expect(getIt.isRegistered<QuickLogSuggestionsService>(), isFalse);
      expect(getIt.isRegistered<PantryInventoryController>(), isFalse);
      expect(getIt.isRegistered<DataBackupController>(), isFalse);
      expect(getIt.isRegistered<ClinicalShareService>(), isFalse);
    });

    test('resolveService uses fallback when unregistered and skips it when registered', () {
      var fallbackCalls = 0;
      final fallbackInstance = _FakeTelemetryService();
      final resolvedFallback = resolveService<LocalTelemetryService>(() {
        fallbackCalls++;
        return fallbackInstance;
      });
      expect(resolvedFallback, same(fallbackInstance));
      expect(fallbackCalls, equals(1));

      final registeredFake = _FakeTelemetryService();
      getIt.registerSingleton<LocalTelemetryService>(registeredFake);
      final resolvedFromGetIt = resolveService<LocalTelemetryService>(() {
        fallbackCalls++;
        return fallbackInstance;
      });
      expect(resolvedFromGetIt, same(registeredFake));
      expect(fallbackCalls, equals(1));
    });
  });

  group('Constructor and helper DI overrides bypass global singletons', () {
    test('FoodEntryController uses injected DAOs, image service, storage, and widget service', () async {
      final mealDao = _FakeMealDao();
      final imageService = _FakeImageService();
      final storage = _FakeSecureStorage();
      final widget = _FakeHomeWidgetService();
      final controller = FoodEntryController(
        mealDao: mealDao,
        dishwareDao: _FakeDishwareDao(),
        mealTemplateDao: _FakeTemplateDao(),
        imageProcessingService: imageService,
        secureStoragePort: storage,
        homeWidgetService: widget,
      );
      final meal = Meal(
        id: 'm1',
        name: 'Avena',
        date: DateTime(2026, 12, 29),
        calories: 320,
        protein: 14,
        carbs: 48,
        fat: 8,
        imagePath: '/tmp/oat.jpg',
      );

      await controller.deleteMeal(meal);

      expect(mealDao.deletedIds, equals(['m1']));
      expect(imageService.deletedPaths, equals(['/tmp/oat.jpg']));
      expect(widget.summaryUpdates, equals(1));
    });

    test('DashboardController delegates deleteMeal to injected database and image service', () async {
      final db = _FakeDatabaseService();
      final imageService = _FakeImageService();
      final widgetSync = _FakeWidgetSyncPort();
      final biometrics = BiometricsWeightController(
        weightLogDao: _FakeWeightLogDao(),
        userProfileDao: _FakeUserProfileDao(),
      );
      final fasting = FastingTrackerController(
        fastingDao: _FakeFastingDao(),
        notificationService: _FakeNotificationService(),
        homeWidgetService: _FakeHomeWidgetService(),
      );
      final controller = DashboardController(
        databaseService: db,
        secureStoragePort: _FakeSecureStorage(),
        appWidgetSyncPort: widgetSync,
        imageProcessingService: imageService,
        biometricsController: biometrics,
        fastingController: fasting,
      );
      final meal = Meal(
        id: 'm2',
        name: 'Huevos',
        date: DateTime(2026, 12, 29),
        calories: 250,
        protein: 20,
        carbs: 2,
        fat: 18,
        imagePath: '/tmp/eggs.jpg',
      );

      await controller.deleteMeal(meal);

      expect(db.deletedMealIds, equals(['m2']));
      expect(imageService.deletedPaths, equals(['/tmp/eggs.jpg']));
      expect(widgetSync.updates, equals(1));
      fasting.dispose();
    });

    test('BiometricsWeightController syncs profile goals to injected ISecureStoragePort', () async {
      final weightDao = _FakeWeightLogDao();
      final profileDao = _FakeUserProfileDao(
        UserProfile(
          id: 'primary',
          age: 30,
          gender: 'male',
          height: 178,
          weight: 80,
          activityLevel: 'moderate',
          bodyGoal: 'maintenance',
          bmr: 1765,
          tdee: 2736,
          targetCalories: 2736,
          targetProtein: 144,
          targetCarbs: 370,
          targetFat: 76,
          updatedAt: DateTime(2026, 12, 28),
        ),
      );
      final storage = _FakeSecureStorage();
      final controller = BiometricsWeightController(
        weightLogDao: weightDao,
        userProfileDao: profileDao,
        secureStoragePort: storage,
      );

      await controller.recordWeight(78.5, date: DateTime(2026, 12, 29));

      expect(weightDao.inserted.length, equals(1));
      expect(profileDao.saved?.weight, equals(78.5));
      expect(storage.masterPrompt, isNotNull);
      expect(storage.goals.calories, greaterThan(0));
    });

    test('FastingTrackerController uses injected notification and home widget services', () async {
      final fastingDao = _FakeFastingDao();
      final notifications = _FakeNotificationService();
      final widget = _FakeHomeWidgetService();
      final controller = FastingTrackerController(
        fastingDao: fastingDao,
        notificationService: notifications,
        homeWidgetService: widget,
      );

      await controller.startFast(targetHours: 16);
      await controller.stopActiveFast();

      expect(fastingDao.inserts, equals(1));
      expect(fastingDao.updates, equals(1));
      expect(notifications.scheduledCount, equals(1));
      expect(notifications.cancelledCount, equals(1));
      expect(widget.fastingUpdates, equals(2));
      controller.dispose();
    });

    test('BackupService and MealDetailImageHelper honor injected overrides', () async {
      final backupService = BackupService(controller: _FakeDataBackupController());
      final exported = await backupService.exportToJsonString();
      expect(exported, equals('{"source":"fake_controller"}'));

      final imageService = _FakeImageService();
      await MealDetailImageHelper.deleteReplacedImages(
        initialMeal: Meal(
          id: 'm3',
          name: 'Pollo',
          date: DateTime(2026, 12, 29),
          calories: 300,
          protein: 45,
          carbs: 0,
          fat: 12,
          imagePath: '/tmp/old.jpg',
        ),
        activePaths: const {'/tmp/new.jpg'},
        renamedPairs: const [],
        imageService: imageService,
      );
      expect(imageService.deletedPaths, equals(['/tmp/old.jpg']));
    });
  });
}
