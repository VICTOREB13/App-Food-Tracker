import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:uuid/uuid.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/models/models.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/core/interfaces/nutritional_recommendation_service_interface.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/features/dashboard/services/nutritional_recommendation_service.dart';
import 'package:food_tracker/features/dashboard/services/recommendations/recommendation_dish_catalog.dart';
import 'package:food_tracker/features/dashboard/services/recommendations/recommendation_filter_engine.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_ai_insight_card.dart';
import 'package:food_tracker/core/ui/components/ve_bottom_sheet_scaffold.dart';
import 'ai_diet_pattern_sheet.dart';
import 'category_selector_bar.dart';
import 'recommendation_budget_summary.dart';
import 'recommendation_dish_card.dart';

/// Interactive modal sheet displaying "¿Qué debería comer hoy?" with category filters and dynamic refresh.
class WhatToEatSheet extends StatefulWidget {
  final DateTime? date;
  final TodayRecommendationPlan? initialPlan;
  final INutritionalRecommendationService? service;

  const WhatToEatSheet({
    super.key,
    this.date,
    this.initialPlan,
    this.service,
  });

  @override
  State<WhatToEatSheet> createState() => _WhatToEatSheetState();
}

class _WhatToEatSheetState extends State<WhatToEatSheet> {
  TodayRecommendationPlan? _plan;
  bool _isLoading = true;
  bool _isRefreshing = false;
  String? _addingDishId;
  String _selectedCategory = 'Todos';

  @override
  void initState() {
    super.initState();
    if (widget.initialPlan != null) {
      _plan = widget.initialPlan;
      _selectedCategory = widget.initialPlan!.selectedCategory;
      _isLoading = false;
    } else {
      _loadPlan();
    }
  }

  Future<void> _loadPlan({String? category, bool shuffle = false}) async {
    final targetCategory = RecommendationFilterEngine.normalizeCategory(category ?? _selectedCategory);
    if (_plan == null) {
      setState(() {
        _selectedCategory = targetCategory;
        _isLoading = true;
      });
    } else {
      setState(() {
        _selectedCategory = targetCategory;
        _isRefreshing = true;
      });
    }

    try {
      final s = widget.service ??
          resolveService<INutritionalRecommendationService>(() => NutritionalRecommendationService.instance);
      final plan = await s.getWhatShouldIEatToday(
        date: widget.date,
        category: targetCategory,
        shuffle: shuffle,
      );
      if (mounted) {
        setState(() {
          _plan = plan;
          _selectedCategory = targetCategory;
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    } catch (_) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        final currentPlan = _plan;
        final remCal = currentPlan?.remainingCalories ?? 1600.0;
        final remProt = currentPlan?.remainingProtein ?? 120.0;
        final fallbackDishes = RecommendationFilterEngine.filterAndScore(
          catalog: RecommendationDishCatalog.dishes,
          remainingCal: remCal,
          remainingProt: remProt,
          category: targetCategory,
          shuffle: shuffle,
        );
        setState(() {
          _plan = (currentPlan ??
                  TodayRecommendationPlan(
                    remainingCalories: 1600.0, remainingProtein: 120.0, remainingCarbs: 180.0, remainingFat: 50.0,
                    nextMealType: l10n.lunch, generalAdvice: l10n.whatToEatFallbackAdvice, recommendedOptions: const [],
                  )).copyWith(recommendedOptions: fallbackDishes, selectedCategory: targetCategory);
          _selectedCategory = targetCategory;
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    }
  }

  Future<void> _addDishToToday(RecommendedDish dish) async {
    setState(() => _addingDishId = dish.id);
    try {
      final targetDate = widget.date ?? DateTime.now();
      final meal = Meal(
        id: const Uuid().v4(),
        name: dish.name,
        mealType: dish.mealType,
        date: targetDate,
        calories: dish.calories,
        protein: dish.protein,
        carbs: dish.carbs,
        fat: dish.fat,
        items: dish.ingredients
            .map((ing) => FoodItem(name: ing, calories: 0, protein: 0, carbs: 0, fat: 0))
            .toList(),
      );
      await resolveService<DatabaseService>(() => DatabaseService.instance).insertMeal(meal);
      await resolveService<FoodEntryController>(() => FoodEntryController.instance).loadMeals();
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.dishRegisteredSuccess(dish.name))),
        );
      }
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        setState(() => _addingDishId = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.errorRegisteringMeal(e.toString())),
            backgroundColor: AppColors.primaryFill,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final maxHeight = MediaQuery.of(context).size.height * 0.88;
    final nextMeal = _plan?.nextMealType;

    return VeBottomSheetScaffold(
      title: l10n.whatToEatTitle,
      subtitle: nextMeal != null ? l10n.nextMealSuggestions(nextMeal.toLocalizedMealType(context)) : null,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.protein.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(Icons.restaurant_menu_rounded, color: AppColors.textForAccent(context, AppColors.protein), size: 22),
      ),
      trailing: IconButton(
        key: const Key('what_to_eat_close_button'),
        icon: const Icon(Icons.close),
        tooltip: l10n.closeButton,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        onPressed: () => Navigator.of(context).pop(),
      ),
      constraints: BoxConstraints(maxHeight: maxHeight),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(height: 1),
          if (_isLoading)
            const Expanded(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                ),
              ),
            )
          else if (_plan == null)
            Expanded(
              child: Center(
                child: Text(
                  l10n.unableToCalculateRecommendations,
                  style: AppTypography.body(),
                ),
              ),
            )
          else
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 12, bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RecommendationBudgetSummary(
                      plan: _plan!,
                      selectedCategory: _selectedCategory,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _plan!.generalAdvice,
                      style: AppTypography.body(
                        fontSize: 12,
                        color: AppColors.textSecondary(context),
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    const SizedBox(height: 10),
                    VeAiInsightCard(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      borderRadius: 12,
                      leadingIcon: Icons.auto_awesome,
                      title: l10n.aiHabitsDiagnosisTitle,
                      trailing: Icon(Icons.arrow_forward_ios, size: 12, color: AppColors.aiText(context)),
                      onTap: () => AiDietPatternSheet.show(context, service: widget.service),
                    ),
                    const SizedBox(height: 12),
                    CategorySelectorBar(
                      selectedCategory: _selectedCategory,
                      isRefreshing: _isRefreshing,
                      onSelected: (cat) => _loadPlan(category: cat),
                      onRefresh: () => _loadPlan(shuffle: true),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l10n.tailoredRecommendedDishes,
                      style: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    if (_plan!.recommendedOptions.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(
                            l10n.insufficientDataForPeriod,
                            style: AppTypography.body(color: AppColors.textSecondary(context)),
                          ),
                        ),
                      )
                    else
                      ..._plan!.recommendedOptions.map(
                        (dish) => RecommendationDishCard(
                          dish: dish,
                          isAdding: _addingDishId == dish.id,
                          onAdd: () => _addDishToToday(dish),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
