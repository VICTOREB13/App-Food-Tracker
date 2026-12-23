import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_loading_ring.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_service.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_analysis_pacing.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'analysis_banner_actions.dart';

/// Animated Dynamic Island LED status pill for a single meal analysis task.
class DynamicIslandBanner extends StatefulWidget {
  final AnalysisTask task;
  final String stageMessage;
  final VoidCallback onRetry;
  final VoidCallback onManualEdit;
  final VoidCallback onOpenMeal;
  final VoidCallback onDismiss;
  final VoidCallback onConfirmAnalyze;

  const DynamicIslandBanner({
    super.key,
    required this.task,
    required this.stageMessage,
    required this.onRetry,
    required this.onManualEdit,
    required this.onOpenMeal,
    required this.onDismiss,
    required this.onConfirmAnalyze,
  });

  @override
  State<DynamicIslandBanner> createState() => _DynamicIslandBannerState();
}

class _DynamicIslandBannerState extends State<DynamicIslandBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ledController;
  late final Animation<double> _ledOpacity;
  bool _disableAnimations = false;

  @override
  void initState() {
    super.initState();
    _ledController = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
    _ledOpacity = Tween<double>(begin: 0.4, end: 1.0).animate(CurvedAnimation(parent: _ledController, curve: Curves.easeInOut));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.disableAnimationsOf(context);
    _syncLed();
  }

  @override
  void didUpdateWidget(covariant DynamicIslandBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.task.status != widget.task.status) _syncLed();
  }

  void _syncLed() {
    if (widget.task.isPending && !_disableAnimations) {
      if (!_ledController.isAnimating) _ledController.repeat(reverse: true);
    } else {
      if (_ledController.isAnimating) _ledController.stop();
      _ledController.value = 1.0;
    }
  }

  @override
  void dispose() {
    _ledController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final task = widget.task;
    final isDark = AppColors.isDark(context);
    final isPending = task.isPending;
    final isCompleted = task.status == AnalysisStatus.completed;
    final isFailed = task.status == AnalysisStatus.failed;
    final bgColor = isCompleted
        ? AppColors.success.withValues(alpha: 0.12)
        : isFailed ? AppColors.primary.withValues(alpha: 0.10) : AppColors.aiSurface(context);
    final borderColor = isCompleted
        ? AppColors.success.withValues(alpha: 0.40)
        : isFailed ? AppColors.primary.withValues(alpha: 0.35) : AppColors.aiBorder(context);
    final ledColor = isCompleted ? AppColors.success : isFailed ? AppColors.primary : AppColors.aiAccent;
    final titleColor = isCompleted
        ? AppColors.textForAccent(context, AppColors.success)
        : isFailed ? AppColors.textForAccent(context, AppColors.primary) : AppColors.textPrimary(context);
    final titleText = isCompleted
        ? (task.resultMeal?.name ?? l10n.mealAnalyzedSuccess)
        : isFailed ? l10n.couldNotAnalyzePhoto : l10n.analyzingInBackground;
    final subtitleText = isCompleted
        ? '${task.resultMeal?.calories.toInt() ?? 0} kcal · ${task.resultMeal?.items.length ?? 0} ${l10n.ingredients}'
        : isFailed ? (task.error ?? l10n.mealAnalysisAiError) : widget.stageMessage;

    return Container(
      key: ValueKey(task.id),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppColors.pillRadius),
        border: Border.all(color: borderColor, width: 1.5),
        boxShadow: isDark ? null : const [BoxShadow(color: Color(0x0D000000), blurRadius: 10, offset: Offset(0, 2))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildThumbnail(context, task, isPending, isCompleted, isFailed),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        RepaintBoundary(child: FadeTransition(opacity: _ledOpacity, child: Container(width: 8, height: 8, decoration: BoxDecoration(color: ledColor, shape: BoxShape.circle)))),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            titleText,
                            style: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w700, color: titleColor),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isPending) ...[
                          const SizedBox(width: 6),
                          Text('${(task.progress * 100).toInt()}%', style: AppTypography.numeric(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.aiText(context))),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(subtitleText, style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context)), maxLines: 2, overflow: TextOverflow.ellipsis),
                        if (isCompleted && (task.isPartial || (task.resultMeal?.isPartial ?? false))) const MealAnalysisPartialWarningChip(),
                      ],
                    ),
                    if (isPending && task.status != AnalysisStatus.waitingConfirmation) ...[
                      const SizedBox(height: 6),
                      ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: task.progress, minHeight: 4, backgroundColor: AppColors.aiBorder(context), color: AppColors.aiAccent)),
                    ],
                  ],
                ),
              ),
              AnalysisBannerRightAction(canOpenMeal: isCompleted && task.resultMeal != null, onOpenMeal: widget.onOpenMeal, onDismiss: widget.onDismiss),
            ],
          ),
          if (task.status == AnalysisStatus.waitingConfirmation)
            DecisionGateWarningBanner(isFood: task.decisionResult?.isFood ?? false, imageQuality: task.decisionResult?.imageQuality ?? 'low', onRetakePhoto: widget.onDismiss, onAnalyzeAnyway: widget.onConfirmAnalyze),
          if (isFailed) AnalysisBannerActions(onManualEdit: widget.onManualEdit, onRetry: widget.onRetry),
        ],
      ),
    );
  }

  Widget _buildThumbnail(BuildContext context, AnalysisTask task, bool isPending, bool isCompleted, bool isFailed) {
    final hasPath = task.imagePath.isNotEmpty;
    final hasBytes = task.rawImageBytes != null && task.rawImageBytes!.isNotEmpty;
    if (!hasPath && !hasBytes) {
      if (isPending) return VeLoadingRing(size: 34, strokeWidth: 3.5, color: AppColors.aiAccent, progress: task.progress);
      return Icon(isCompleted ? Icons.check_circle_outline : Icons.error_outline_rounded, color: isCompleted ? AppColors.success : AppColors.primary, size: 32);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (hasPath)
            Image.file(File(task.imagePath), width: 44, height: 44, cacheWidth: 132, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _buildFallbackBox(context, isCompleted, isFailed))
          else
            Image.memory(task.rawImageBytes!, width: 44, height: 44, cacheWidth: 132, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _buildFallbackBox(context, isCompleted, isFailed)),
          if (isPending)
            Container(width: 44, height: 44, color: Colors.black.withValues(alpha: 0.45), alignment: Alignment.center, child: VeLoadingRing(size: 26, strokeWidth: 2.8, color: Colors.white, progress: task.progress))
          else if (isFailed)
            Container(width: 44, height: 44, color: Colors.black.withValues(alpha: 0.40), alignment: Alignment.center, child: const Icon(Icons.error_outline_rounded, color: AppColors.primary, size: 22)),
        ],
      ),
    );
  }

  Widget _buildFallbackBox(BuildContext context, bool isCompleted, bool isFailed) {
    final color = isCompleted ? AppColors.success : isFailed ? AppColors.primary : AppColors.aiText(context);
    final icon = isCompleted ? Icons.check_circle_outline : isFailed ? Icons.error_outline_rounded : Icons.auto_awesome;
    return Container(width: 44, height: 44, color: isCompleted ? AppColors.success.withValues(alpha: 0.14) : isFailed ? AppColors.primary.withValues(alpha: 0.12) : AppColors.aiSurface(context), alignment: Alignment.center, child: Icon(icon, size: 20, color: color));
  }
}
