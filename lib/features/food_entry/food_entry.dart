import 'food_entry.view.dart';
import 'meal_detail.view.dart';

export 'food_entry.model.dart';
export 'food_entry.controller.dart';
export 'food_entry.view.dart';
export 'meal_detail.view.dart';
export 'dishware_settings.view.dart';
export 'meal_controller.dart';
export 'services/analysis_provider_helper.dart';
export 'services/analysis_queue_service.dart';
export 'services/correction_memory_service.dart';
export 'services/food_search_coordinator.dart';
export 'services/quick_log_suggestions_service.dart';
export 'widgets/duplicate_meal_dialog.dart';
export 'widgets/meal_analysis_pacing.dart';
export 'widgets/meal_image_picker.dart';

/// Backward-compatible aliases
typedef MealDetailScreen = MealDetailView;
typedef FoodEntryScreen = FoodEntryView;
