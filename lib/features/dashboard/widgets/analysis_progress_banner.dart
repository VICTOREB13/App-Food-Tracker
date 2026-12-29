import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'analysis/dynamic_island_banner.dart';

/// Displays active, completed, and failed background meal analysis tasks.
class AnalysisProgressBanner extends StatelessWidget {
  final void Function(Meal meal) onOpenMeal;
  final AnalysisQueueService? queueService;

  const AnalysisProgressBanner({
    super.key,
    required this.onOpenMeal,
    this.queueService,
  });

  AnalysisQueueService get _queue =>
      queueService ?? resolveService<AnalysisQueueService>(() => AnalysisQueueService.instance);

  void _handleManualEdit(BuildContext context, AnalysisTask task) {
    final l10n = AppLocalizations.of(context);
    final meal = _queue.createManualMealFromFailedTask(task.id) ??
        Meal(
          id: task.id,
          name: l10n.unclassifiedMeal,
          mealType: task.mealType,
          date: task.date,
          imagePath: task.imagePath.isNotEmpty ? task.imagePath : null,
          calories: 0.0,
          protein: 0.0,
          carbs: 0.0,
          fat: 0.0,
          notes: task.userContext,
        );
    _queue.dismissTask(task.id);
    onOpenMeal(meal);
  }

  String _resolveStageMessage(BuildContext context, AnalysisTask task) {
    if (task.status == AnalysisStatus.processing) {
      final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
      if (l10n != null) {
        return MealAnalysisPacing.getStageMessage(task.progress, l10n);
      }
    }
    return task.stage;
  }

  @override
  Widget build(BuildContext context) {
    final queue = _queue;
    return AnimatedBuilder(
      animation: queue,
      builder: (context, _) {
        final tasks = queue.visibleTasks;
        if (tasks.isEmpty) return const SizedBox.shrink();

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: tasks.map((task) {
            return DynamicIslandBanner(
              task: task,
              stageMessage: _resolveStageMessage(context, task),
              onRetry: () => queue.retryTask(task.id),
              onManualEdit: () => _handleManualEdit(context, task),
              onOpenMeal: () {
                final meal = task.resultMeal;
                if (meal == null) return;
                queue.dismissTask(task.id);
                onOpenMeal(meal);
              },
              onDismiss: () => queue.dismissTask(task.id),
              onConfirmAnalyze: () => queue.confirmAndAnalyze(task.id),
            );
          }).toList(),
        );
      },
    );
  }
}
