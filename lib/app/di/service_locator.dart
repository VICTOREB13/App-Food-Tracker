import 'package:food_tracker/core/adapters/encrypted_storage_adapter.dart';
import 'package:food_tracker/core/adapters/gemini_ai_vision_adapter.dart';
import 'package:food_tracker/core/adapters/home_widget_sync_adapter.dart';
import 'package:food_tracker/core/adapters/nutrition_catalog_adapter.dart';
import 'package:food_tracker/core/adapters/sqflite_database_adapter.dart';
import 'package:food_tracker/core/database/daos/dishware_dao.dart';
import 'package:food_tracker/core/database/daos/fasting_dao.dart';
import 'package:food_tracker/core/database/daos/meal_template_dao.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/app_installer_service_interface.dart';
import 'package:food_tracker/core/interfaces/app_update_service_interface.dart';
import 'package:food_tracker/core/interfaces/clinical_excel_export_service_interface.dart';
import 'package:food_tracker/core/interfaces/clinical_pdf_export_service_interface.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/core/interfaces/diet_advisor_service_interface.dart';
import 'package:food_tracker/core/interfaces/image_processing_service_interface.dart';
import 'package:food_tracker/core/interfaces/notification_service_interface.dart';
import 'package:food_tracker/core/interfaces/nutrition_label_scanner_service_interface.dart';
import 'package:food_tracker/core/interfaces/nutritional_recommendation_service_interface.dart';
import 'package:food_tracker/core/interfaces/offline_food_estimator_service_interface.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/ports/ai_vision_port.dart';
import 'package:food_tracker/core/ports/app_widget_sync_port.dart';
import 'package:food_tracker/core/ports/database_port.dart';
import 'package:food_tracker/core/ports/nutrition_catalog_port.dart';
import 'package:food_tracker/core/ports/secure_storage_port.dart';
import 'package:food_tracker/core/services/ai/ai_cache_telemetry.dart';
import 'package:food_tracker/core/services/ai/ai_response_cache.dart';
import 'package:food_tracker/core/services/ai/ai_vision_provider_factory.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/core/services/ai/diet_advisor_service.dart';
import 'package:food_tracker/core/services/ai/gemini_cache_service.dart';
import 'package:food_tracker/core/services/ai/gemini_model_service.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/gemini_vision_service.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_model_service.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_rest_client.dart';
import 'package:food_tracker/core/services/export/clinical_excel_export_service.dart';
import 'package:food_tracker/core/services/export/clinical_pdf_export_service.dart';
import 'package:food_tracker/core/services/export/clinical_share_service.dart';
import 'package:food_tracker/core/services/media/image_processing_service.dart';
import 'package:food_tracker/core/services/nutrition/barcode_lookup_service.dart';
import 'package:food_tracker/core/services/nutrition/nutrition_label_scanner_service.dart';
import 'package:food_tracker/core/services/nutrition/open_food_facts_service.dart';
import 'package:food_tracker/core/services/nutrition/usda_food_data_service.dart';
import 'package:food_tracker/core/services/platform/app_installer_service.dart';
import 'package:food_tracker/core/services/platform/app_update_service.dart';
import 'package:food_tracker/core/services/platform/background_analysis_service.dart';
import 'package:food_tracker/core/services/platform/home_widget_service.dart';
import 'package:food_tracker/core/services/platform/local_telemetry_service.dart';
import 'package:food_tracker/core/services/platform/notification_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/features/biometrics_weight/biometrics_weight.dart';
import 'package:food_tracker/features/dashboard/dashboard.dart';
import 'package:food_tracker/features/dashboard/services/nutritional_recommendation_service.dart';
import 'package:food_tracker/features/data_backup/data_backup.controller.dart';
import 'package:food_tracker/features/data_backup/services/backup_service.dart';
import 'package:food_tracker/features/fasting_tracker/fasting_tracker.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_service.dart';
import 'package:food_tracker/features/food_entry/services/correction_memory_service.dart';
import 'package:food_tracker/features/food_entry/services/food_search_coordinator.dart';
import 'package:food_tracker/features/food_entry/services/offline_food_estimator_service.dart';
import 'package:food_tracker/features/food_entry/services/quick_log_suggestions_service.dart';
import 'package:food_tracker/features/pantry_inventory/pantry_inventory.controller.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';

export 'package:food_tracker/core/di/service_registry.dart';

/// Configures and registers all application dependencies, DAOs, ports, and controllers.
void setupServiceLocator({bool isTesting = false}) {
  if (getIt.isRegistered<IDatabaseService>()) {
    return;
  }

  // Database & DAOs
  final dbService = DatabaseService.instance;
  getIt.registerLazySingleton<IDatabaseService>(() => dbService);
  getIt.registerLazySingleton<DatabaseService>(() => dbService);
  getIt.registerLazySingleton<IMealDao>(() => dbService.mealDao);
  getIt.registerLazySingleton<IWeightLogDao>(() => dbService.weightLogDao);
  getIt.registerLazySingleton<IUserProfileDao>(() => dbService.userProfileDao);
  getIt.registerLazySingleton<IPantryDao>(() => dbService.pantryDao);
  getIt.registerLazySingleton<IDishwareDao>(() => dbService.dishwareDao);
  getIt.registerLazySingleton<DishwareDao>(() => dbService.dishwareDao as DishwareDao);
  getIt.registerLazySingleton<IMealTemplateDao>(() => dbService.mealTemplateDao);
  getIt.registerLazySingleton<MealTemplateDao>(() => dbService.mealTemplateDao as MealTemplateDao);
  getIt.registerLazySingleton<IFastingDao>(() => dbService.fastingDao);
  getIt.registerLazySingleton<FastingDao>(() => dbService.fastingDao as FastingDao);

  // Media & Image Processing
  final imageService = ImageProcessingService.instance;
  getIt.registerLazySingleton<IImageProcessingService>(() => imageService);
  getIt.registerLazySingleton<ImageProcessingService>(() => imageService);

  // Security, Storage & Theming
  getIt.registerLazySingleton<SecureStorageService>(() => SecureStorageService.instance);
  getIt.registerLazySingleton<ThemeManager>(() => ThemeManager.instance);

  // Wire core locale callbacks without coupling lib/core/ to feature controllers.
  DietAdvisorService.configureLocaleProvider(() => SettingsProfileController.instance.currentLocale);
  NotificationService.configureLocaleProvider(() => SettingsProfileController.instance.currentLocale);

  // Network & AI Services
  final restClient = GeminiRestClient.instance;
  getIt.registerLazySingleton<GeminiRestClient>(() => restClient);
  getIt.registerLazySingleton<OpenAiCompatibleRestClient>(() => OpenAiCompatibleRestClient.instance);
  getIt.registerLazySingleton<OpenAiCompatibleModelService>(() => OpenAiCompatibleModelService.instance);
  getIt.registerLazySingleton<AiVisionProviderFactory>(() => AiVisionProviderFactory.instance);
  getIt.registerLazySingleton<IDecisionGateService>(() => DecisionGateService.instance);
  getIt.registerLazySingleton<AiCacheTelemetry>(() => AiCacheTelemetry.instance);
  getIt.registerLazySingleton<AiResponseCache>(() => AiResponseCache.instance);
  getIt.registerLazySingleton<GeminiCacheService>(() => GeminiCacheService.instance);
  getIt.registerLazySingleton<IDietAdvisorService>(() => DietAdvisorService.instance);
  getIt.registerLazySingleton<GeminiModelService>(() => GeminiModelService.instance);
  getIt.registerLazySingleton<UsdaFoodDataService>(() => UsdaFoodDataService.instance);
  getIt.registerLazySingleton<BarcodeLookupService>(() => BarcodeLookupService.instance);
  getIt.registerLazySingleton<OpenFoodFactsService>(() => OpenFoodFactsService.instance);
  getIt.registerLazySingleton<IOfflineFoodEstimatorService>(() => OfflineFoodEstimatorService.instance);
  getIt.registerLazySingleton<INutritionLabelScannerService>(() => NutritionLabelScannerService.instance);
  getIt.registerFactoryParam<IVisionModelProvider, String, String?>(
    (apiKey, modelName) => getIt<AiVisionProviderFactory>().createProvider(
      provider: AiInferenceProvider.gemini,
      apiKey: apiKey,
      modelName: modelName,
    ),
  );
  getIt.registerFactoryParam<GeminiVisionService, String, String?>(
    (apiKey, modelName) => getIt<AiVisionProviderFactory>().createProvider(
      provider: AiInferenceProvider.gemini,
      apiKey: apiKey,
      modelName: modelName,
    ) as GeminiVisionService,
  );

  // Background Workers, Telemetry & System Tasks
  getIt.registerLazySingleton<AnalysisQueueService>(() => AnalysisQueueService.instance);
  getIt.registerLazySingleton<BackgroundAnalysisService>(() => BackgroundAnalysisService.instance);
  getIt.registerLazySingleton<CorrectionMemoryService>(() => CorrectionMemoryService.instance);
  getIt.registerLazySingleton<LocalTelemetryService>(() => LocalTelemetryService.instance);
  getIt.registerLazySingleton<FoodSearchCoordinator>(() => FoodSearchCoordinator.instance);
  getIt.registerLazySingleton<QuickLogSuggestionsService>(() => QuickLogSuggestionsService.instance);
  getIt.registerLazySingleton<BackupService>(() => BackupService.instance);
  getIt.registerLazySingleton<HomeWidgetService>(() => HomeWidgetService.instance);
  getIt.registerLazySingleton<ClinicalShareService>(() => ClinicalShareService.instance);
  getIt.registerLazySingleton<IClinicalExcelExportService>(() => ClinicalExcelExportService.instance);
  getIt.registerLazySingleton<IClinicalPdfExportService>(() => ClinicalPdfExportService.instance);
  getIt.registerLazySingleton<INutritionalRecommendationService>(() => NutritionalRecommendationService.instance);

  // App Update, Installation & Notification Services
  getIt.registerLazySingleton<IAppUpdateService>(() => AppUpdateService.instance);
  getIt.registerLazySingleton<IAppInstallerService>(() => AppInstallerService.instance);
  getIt.registerLazySingleton<INotificationService>(() => NotificationService.instance);
  getIt.registerLazySingleton<NotificationService>(() => NotificationService.instance);

  // State Management Controllers
  getIt.registerLazySingleton<SettingsProfileController>(() => SettingsProfileController.instance);
  getIt.registerLazySingleton<MealController>(() => MealController.instance);
  getIt.registerLazySingleton<FoodEntryController>(() => FoodEntryController.instance);
  getIt.registerLazySingleton<FastingTrackerController>(() => FastingTrackerController.instance);
  getIt.registerLazySingleton<BiometricsWeightController>(() => BiometricsWeightController.instance);
  getIt.registerLazySingleton<DashboardController>(() => DashboardController.instance);
  getIt.registerLazySingleton<PantryInventoryController>(() => PantryInventoryController.instance);
  getIt.registerLazySingleton<DataBackupController>(() => DataBackupController.instance);

  // Hexagonal Architecture Ports & Adapters
  getIt.registerLazySingleton<IDatabasePort>(() => SqfliteDatabaseAdapter(databaseService: getIt<DatabaseService>()));
  getIt.registerLazySingleton<ISecureStoragePort>(() => EncryptedStorageAdapter(service: getIt<SecureStorageService>()));
  getIt.registerLazySingleton<IAiVisionPort>(() => GeminiAiVisionAdapter(providerFactory: getIt<AiVisionProviderFactory>()));
  getIt.registerLazySingleton<INutritionCatalogPort>(() => NutritionCatalogAdapter(
        barcodeLookupService: getIt<BarcodeLookupService>(),
        usdaService: getIt<UsdaFoodDataService>(),
        offService: getIt<OpenFoodFactsService>(),
      ));
  getIt.registerLazySingleton<IAppWidgetSyncPort>(() => HomeWidgetSyncAdapter(service: getIt<HomeWidgetService>()));
}

/// Resets the service locator and clears wired callbacks, primarily used during test teardown.
Future<void> resetServiceLocator() async {
  DietAdvisorService.configureLocaleProvider(null);
  NotificationService.configureLocaleProvider(null);
  await getIt.reset();
}
