import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'package:food_tracker/core/errors/failures.dart';
import 'package:food_tracker/core/errors/result.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/core/models/daily_macro_aggregate.dart';
import 'package:food_tracker/core/domain/meal.dart';
import 'package:food_tracker/core/domain/pantry_item.dart';
import 'package:food_tracker/core/domain/user_profile.dart';
import 'package:food_tracker/core/domain/weight_log.dart';
import 'package:food_tracker/core/database/daos/ai_cache_dao.dart';
import 'package:food_tracker/core/database/daos/barcode_cache_dao.dart';
import 'package:food_tracker/core/database/daos/correction_memory_dao.dart';
import 'package:food_tracker/core/database/daos/database_connection_factory.dart';
import 'package:food_tracker/core/database/daos/database_maintenance_helper.dart';
import 'package:food_tracker/core/database/daos/dishware_dao.dart';
import 'package:food_tracker/core/database/daos/fasting_dao.dart';
import 'package:food_tracker/core/database/daos/meal_dao.dart';
import 'package:food_tracker/core/database/daos/meal_template_dao.dart';
import 'package:food_tracker/core/database/daos/pantry_dao.dart';
import 'package:food_tracker/core/database/daos/user_profile_dao.dart';
import 'package:food_tracker/core/database/database_service_secondary_daos_mixin.dart';
import 'package:food_tracker/core/database/daos/weight_log_dao.dart';

/// Central database orchestrator managing SQLite lifecycle, WAL configuration, and DAOs.
class DatabaseService with DatabaseServiceSecondaryDaosMixin implements IDatabaseService {
  static DatabaseService? _instance;
  static Database? _database;
  static Future<Database>? _initFuture;

  late final IMealDao _mealDao;
  late final IWeightLogDao _weightLogDao;
  late final IUserProfileDao _userProfileDao;
  late final IPantryDao _pantryDao;
  late final IDishwareDao _dishwareDao;
  late final IMealTemplateDao _mealTemplateDao;
  late final IFastingDao _fastingDao;
  late final BarcodeCacheDao _barcodeCacheDao;
  late final AiCacheDao _aiCacheDao;
  late final CorrectionMemoryDao _correctionMemoryDao;

  DatabaseService._() {
    _mealDao = MealDao(() => database);
    _weightLogDao = WeightLogDao(() => database);
    _userProfileDao = UserProfileDao(() => database);
    _pantryDao = PantryDao(() => database);
    _dishwareDao = DishwareDao(() => database);
    _mealTemplateDao = MealTemplateDao(() => database);
    _fastingDao = FastingDao(() => database);
    _barcodeCacheDao = BarcodeCacheDao(() => database);
    _aiCacheDao = AiCacheDao(() => database);
    _correctionMemoryDao = CorrectionMemoryDao(() => database);
  }

  /// Optional constructor allowing dependency injection of custom DAOs.
  DatabaseService({
    IMealDao? mealDao,
    IWeightLogDao? weightLogDao,
    IUserProfileDao? userProfileDao,
    IPantryDao? pantryDao,
    IDishwareDao? dishwareDao,
    IMealTemplateDao? mealTemplateDao,
    IFastingDao? fastingDao,
    BarcodeCacheDao? barcodeCacheDao,
    AiCacheDao? aiCacheDao,
    CorrectionMemoryDao? correctionMemoryDao,
  }) {
    _mealDao = mealDao ?? MealDao(() => database);
    _weightLogDao = weightLogDao ?? WeightLogDao(() => database);
    _userProfileDao = userProfileDao ?? UserProfileDao(() => database);
    _pantryDao = pantryDao ?? PantryDao(() => database);
    _dishwareDao = dishwareDao ?? DishwareDao(() => database);
    _mealTemplateDao = mealTemplateDao ?? MealTemplateDao(() => database);
    _fastingDao = fastingDao ?? FastingDao(() => database);
    _barcodeCacheDao = barcodeCacheDao ?? BarcodeCacheDao(() => database);
    _aiCacheDao = aiCacheDao ?? AiCacheDao(() => database);
    _correctionMemoryDao = correctionMemoryDao ?? CorrectionMemoryDao(() => database);
  }

  /// Global accessor maintaining backwards compatibility while allowing DI overrides.
  static DatabaseService get instance {
    _instance ??= DatabaseService._();
    return _instance!;
  }

  @visibleForTesting
  static void setMockInstance(DatabaseService mock) => _instance = mock;

  @visibleForTesting
  static void resetInstance() => _instance = null;

  @override
  IMealDao get mealDao => _mealDao;
  @override
  IWeightLogDao get weightLogDao => _weightLogDao;
  @override
  IUserProfileDao get userProfileDao => _userProfileDao;
  @override
  IPantryDao get pantryDao => _pantryDao;
  @override
  IDishwareDao get dishwareDao => _dishwareDao;
  @override
  IMealTemplateDao get mealTemplateDao => _mealTemplateDao;
  @override
  IFastingDao get fastingDao => _fastingDao;

  BarcodeCacheDao get barcodeCacheDao => _barcodeCacheDao;
  @override
  AiCacheDao get aiCacheDao => _aiCacheDao;
  CorrectionMemoryDao get correctionMemoryDao => _correctionMemoryDao;

  @visibleForTesting
  void setDatabaseForTesting(Database db) {
    _database = db;
    _initFuture = Future.value(db);
  }

  @visibleForTesting
  Future<void> closeForTesting() async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
    }
    _database = null;
    _initFuture = null;
  }

  @override
  Future<Database> get database async {
    if (_database != null && _database!.isOpen) return _database!;
    if (_initFuture != null) return await _initFuture!;

    _initFuture = DatabaseConnectionFactory.openFoodTrackerDatabase();
    try {
      _database = await _initFuture!;
      DatabaseMaintenanceHelper.schedulePruneExpiredCaches(_database!, _aiCacheDao, _barcodeCacheDao);
      return _database!;
    } catch (e) {
      _initFuture = null;
      rethrow;
    }
  }

  @override
  Future<void> init() async => DatabaseMaintenanceHelper.schedulePruneExpiredCaches(
      await database, _aiCacheDao, _barcodeCacheDao);

  // Delegations to specialized DAOs
  @override
  Future<int> insertMeal(Meal meal) => _mealDao.insertMeal(meal);
  @override
  Future<int> upsertMeal(Meal meal) => _mealDao.upsertMeal(meal);
  @override
  Future<int> updateMeal(Meal meal) => _mealDao.updateMeal(meal);
  @override
  Future<int> deleteMeal(String id) => _mealDao.deleteMeal(id);
  @override
  Future<Meal?> getMealById(String id) => _mealDao.getMealById(id);
  @override
  Future<List<Meal>> getMealsForDay(DateTime day) => _mealDao.getMealsForDay(day);
  @override
  Future<List<Meal>> getAllMeals() => _mealDao.getAllMeals();
  @override
  Future<List<Meal>> getMealsByRange(DateTime s, DateTime e) => _mealDao.getMealsByRange(s, e);
  Future<List<Meal>> getMealsForExport(DateTime s, DateTime e, {bool includeImages = false}) {
    final dao = _mealDao;
    if (dao is MealDao) return dao.getMealsForExport(s, e, includeImages: includeImages);
    return _mealDao.getMealsByRange(s, e);
  }
  Future<Set<String>> getReferencedImagePaths() {
    final dao = _mealDao;
    if (dao is MealDao) return dao.getReferencedImagePaths();
    throw UnsupportedError('Configured IMealDao does not support image-path-only queries.');
  }
  @override
  Future<Meal?> getMealByImagePath(String p) => _mealDao.getMealByImagePath(p);
  @override
  Future<List<String>> getDistinctMealDates() => _mealDao.getDistinctMealDates();
  @override
  Future<int> clearMealImagePath(String mealId) => _mealDao.clearMealImagePath(mealId);
  @override
  Future<List<Meal>> getMealsOlderThanWithImages(DateTime c) =>
      _mealDao.getMealsOlderThanWithImages(c);
  @override
  Future<List<DailyMacroAggregate>> getDailyMacroAggregates(DateTime start, DateTime end) {
    final dao = _mealDao;
    if (dao is MealDao) return dao.getDailyMacroAggregates(start, end);
    throw UnsupportedError('Configured IMealDao does not support SQL daily aggregates.');
  }
  Future<({Meal meal, int distance})?> findSimilarMealByDhash(
    String dhash, {int maxHamming = 6, int limit = 60, Duration maxAge = const Duration(days: 30)}
  ) async {
    final dao = _mealDao;
    return dao is MealDao ? dao.findSimilarMealByDhash(dhash, maxHamming: maxHamming, limit: limit, maxAge: maxAge) : null;
  }

  @override
  Future<int> insertPantryItem(PantryItem item) => _pantryDao.insertPantryItem(item);
  @override
  Future<int> updatePantryItem(PantryItem item) => _pantryDao.updatePantryItem(item);
  @override
  Future<int> deletePantryItem(String id) => _pantryDao.deletePantryItem(id);
  @override
  Future<List<PantryItem>> getPantryItems({String? query, String? category, bool? onlyFavorites}) =>
      _pantryDao.getPantryItems(query: query, category: category, onlyFavorites: onlyFavorites);
  @override
  Future<String> getPantryPromptContext() => _pantryDao.getPantryPromptContext();
  Future<String> getRelevantPantryPromptContext({String? contextHint}) {
    final dao = _pantryDao;
    if (dao is PantryDao) return dao.getRelevantPantryPromptContext(contextHint: contextHint);
    return _pantryDao.getPantryPromptContext();
  }

  @override
  Future<int> insertWeightLog(WeightLog log) => _weightLogDao.insertWeightLog(log);
  @override
  Future<int> updateWeightLog(WeightLog log) => _weightLogDao.updateWeightLog(log);
  @override
  Future<int> deleteWeightLog(String id) => _weightLogDao.deleteWeightLog(id);
  @override
  Future<WeightLog?> getWeightLogById(String id) => _weightLogDao.getWeightLogById(id);
  @override
  Future<List<WeightLog>> getAllWeightLogs() => _weightLogDao.getAllWeightLogs();
  @override
  Future<WeightLog?> getLatestWeightLog() => _weightLogDao.getLatestWeightLog();
  @override
  Future<List<WeightLog>> getWeightLogsByRange(DateTime s, DateTime e) =>
      _weightLogDao.getWeightLogsByRange(s, e);
  @override
  Future<List<WeightLog>> getWeightLogsLastDays(int days) =>
      _weightLogDao.getWeightLogsLastDays(days);
  @override
  Future<void> batchUpsertWeightLogs(List<WeightLog> logs) =>
      _weightLogDao.batchUpsertWeightLogs(logs);

  @override
  Future<int> saveUserProfile(UserProfile profile) => _userProfileDao.saveUserProfile(profile);
  @override
  Future<UserProfile?> getUserProfile() => _userProfileDao.getUserProfile();
  @override
  Future<int> deleteUserProfile({String id = 'primary'}) =>
      _userProfileDao.deleteUserProfile(id: id);

  @override
  Future<Result<int, DatabaseFailure>> upsertMealResult(Meal meal) =>
      _mealDao.upsertMealResult(meal);
  @override
  Future<Result<Meal?, DatabaseFailure>> getMealByIdResult(String id) =>
      _mealDao.getMealByIdResult(id);
  @override
  Future<Result<List<Meal>, DatabaseFailure>> getMealsForDayResult(DateTime day) =>
      _mealDao.getMealsForDayResult(day);
  @override
  Future<Result<List<Meal>, DatabaseFailure>> getMealsByRangeResult(DateTime s, DateTime e) =>
      _mealDao.getMealsByRangeResult(s, e);

  @override
  Future<Result<int, DatabaseFailure>> insertWeightLogResult(WeightLog log) =>
      _weightLogDao.insertWeightLogResult(log);
  @override
  Future<Result<WeightLog?, DatabaseFailure>> getLatestWeightLogResult() =>
      _weightLogDao.getLatestWeightLogResult();
  @override
  Future<Result<List<WeightLog>, DatabaseFailure>> getWeightLogsByRangeResult(
    DateTime s,
    DateTime e,
  ) =>
      _weightLogDao.getWeightLogsByRangeResult(s, e);

  @override
  Future<Result<int, DatabaseFailure>> saveUserProfileResult(UserProfile profile) =>
      _userProfileDao.saveUserProfileResult(profile);
  @override
  Future<Result<UserProfile?, DatabaseFailure>> getUserProfileResult() =>
      _userProfileDao.getUserProfileResult();

  @override
  Future<Result<int, DatabaseFailure>> insertPantryItemResult(PantryItem item) =>
      _pantryDao.insertPantryItemResult(item);
  @override
  Future<Result<List<PantryItem>, DatabaseFailure>> getPantryItemsResult({
    String? query,
    String? category,
    bool? onlyFavorites,
  }) =>
      _pantryDao.getPantryItemsResult(query: query, category: category, onlyFavorites: onlyFavorites);

  @override
  Future<void> executeVacuum() async =>
      DatabaseMaintenanceHelper.executeVacuum(await database);

  Future<bool> runQuickCheck() async =>
      DatabaseMaintenanceHelper.runQuickCheck(await database);

  @override
  Future<Map<String, dynamic>> getDatabaseStats() async =>
      DatabaseMaintenanceHelper.getDatabaseStats(await database);
}
