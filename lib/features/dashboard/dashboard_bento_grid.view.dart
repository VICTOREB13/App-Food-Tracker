import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/domain/meal.dart';
import 'package:food_tracker/features/dashboard/widgets/analysis_progress_banner.dart';
import 'package:food_tracker/features/dashboard/widgets/daily_calorie_summary_card.dart';
import 'package:food_tracker/features/dashboard/widgets/date_selector_bar.dart';
import 'package:food_tracker/features/dashboard/widgets/fasting_window_bento_card.dart';
import 'package:food_tracker/features/dashboard/widgets/meal_section_card.dart';
import 'package:food_tracker/features/dashboard/widgets/week_calendar_strip.dart';
import 'dashboard.model.dart';

/// Bento Grid layout presenting the daily timeline, nutritional progress,
/// fasting window, and categorized meal sections using lazy sliver rendering.
class DashboardBentoGridView extends StatelessWidget {
  final DashboardState state;
  final ValueChanged<DateTime> onDateSelected;
  final VoidCallback onPreviousDay;
  final VoidCallback onNextDay;
  final VoidCallback onToday;
  final ValueChanged<Meal> onMealTap;
  final ValueChanged<String> onAddMeal;
  final ValueChanged<Meal> onOpenMeal;
  final EdgeInsetsGeometry padding;

  const DashboardBentoGridView({
    super.key,
    required this.state,
    required this.onDateSelected,
    required this.onPreviousDay,
    required this.onNextDay,
    required this.onToday,
    required this.onMealTap,
    required this.onAddMeal,
    required this.onOpenMeal,
    this.padding = EdgeInsets.zero,
  });

  static const int _headerItemCount = 5;

  Widget _buildItem(BuildContext context, int index, Map<String, List<Meal>> mealsMap) {
    switch (index) {
      case 0:
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: DateSelectorBar(
            selectedDate: state.selectedDate,
            onPreviousDay: onPreviousDay,
            onNextDay: onNextDay,
            onToday: onToday,
            onDateSelected: onDateSelected,
          ),
        );
      case 1:
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: WeekCalendarStrip(
            selectedDate: state.selectedDate,
            onDateSelected: onDateSelected,
          ),
        );
      case 2:
        return AnalysisProgressBanner(
          onOpenMeal: onOpenMeal,
        );
      case 3:
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DailyCalorieSummaryCard(
            currentCalories: state.budget.consumedCalories,
            currentProtein: state.macros.protein,
            currentCarbs: state.macros.carbs,
            currentFat: state.macros.fat,
            goals: state.goals,
          ),
        );
      case 4:
        return const Padding(
          padding: EdgeInsets.only(bottom: 14),
          child: FastingWindowBentoCard(),
        );
      default:
        final type = Meal.validMealTypes[index - _headerItemCount];
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: MealSectionCard(
            mealType: type,
            meals: mealsMap[type] ?? const [],
            onMealTap: onMealTap,
            onAddMeal: () => onAddMeal(type),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final mealsMap = state.mealsByType;
    final totalItems = _headerItemCount + Meal.validMealTypes.length;

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: padding,
          sliver: SliverList.builder(
            itemCount: totalItems,
            itemBuilder: (ctx, index) => _buildItem(ctx, index, mealsMap),
          ),
        ),
      ],
    );
  }
}
