import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/features/biometrics_weight/models/weight_log.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'weight_line_chart_painter.dart';


class WeightTrendBentoCard extends StatefulWidget {
  final List<WeightLog> logs;
  final VoidCallback? onAddWeight;

  const WeightTrendBentoCard({
    super.key,
    required this.logs,
    this.onAddWeight,
  });

  @override
  State<WeightTrendBentoCard> createState() => _WeightTrendBentoCardState();
}

class _WeightTrendBentoCardState extends State<WeightTrendBentoCard> {
  late List<WeightLog> _sortedLogs;

  @override
  void initState() {
    super.initState();
    _sortedLogs = _sortAscending(widget.logs);
  }

  @override
  void didUpdateWidget(covariant WeightTrendBentoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.logs, widget.logs)) {
      _sortedLogs = _sortAscending(widget.logs);
    }
  }

  static List<WeightLog> _sortAscending(List<WeightLog> source) {
    if (source.length <= 1) return source;
    for (var i = 1; i < source.length; i++) {
      if (source[i].date.isBefore(source[i - 1].date)) {
        return List<WeightLog>.from(source)..sort((a, b) => a.date.compareTo(b.date));
      }
    }
    return source;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sorted = _sortedLogs;
    final hasData = sorted.isNotEmpty;

    final currentWeight = hasData ? sorted.last.weight : null;
    final startWeight = hasData ? sorted.first.weight : null;
    final double? delta = (currentWeight != null && startWeight != null && sorted.length >= 2)
        ? currentWeight - startWeight
        : null;

    final IconData trendIcon;
    final Color trendColor;
    if (delta == null) {
      trendIcon = Icons.trending_flat;
      trendColor = AppColors.textSecondary(context);
    } else if (delta < -0.05) {
      trendIcon = Icons.trending_down;
      trendColor = AppColors.protein;
    } else if (delta > 0.05) {
      trendIcon = Icons.trending_up;
      trendColor = AppColors.carbs;
    } else {
      trendIcon = Icons.trending_flat;
      trendColor = AppColors.textSecondary(context);
    }

    final trendTextColor = delta == null
        ? AppColors.textSecondary(context)
        : AppColors.textForAccent(context, trendColor);

    return VeCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.show_chart,
                  color: AppColors.textForAccent(context, AppColors.primary),
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  l10n.weightTrendHeader,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    color: AppColors.textSecondary(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Primary Stats (wraps cleanly at 320 dp)
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.currentWeightHeader,
                    style: AppTypography.body(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        currentWeight != null
                            ? currentWeight.toStringAsFixed(1)
                            : '--',
                        style: AppTypography.numeric(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary(context),
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'kg',
                        style: AppTypography.body(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (startWeight != null && sorted.length >= 2)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.startWeightHeader,
                      style: AppTypography.body(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${startWeight.toStringAsFixed(1)} kg',
                      style: AppTypography.numeric(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                  ],
                ),
              if (delta != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: trendColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(trendIcon, size: 16, color: trendTextColor),
                      const SizedBox(width: 4),
                      Text(
                        '${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(1)} kg',
                        style: AppTypography.numeric(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: trendTextColor,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // CustomPainter Chart Container
          Semantics(
            label: _buildChartSemanticsLabel(l10n, currentWeight, startWeight, delta),
            child: RepaintBoundary(
              child: SizedBox(
                height: 170,
                width: double.infinity,
                child: CustomPaint(
                  painter: WeightLineChartPainter(
                    logs: sorted,
                    isSorted: true,
                    lineColor: AppColors.primary,
                    gradientColor: AppColors.primary,
                    gridColor: AppColors.border(context),
                    labelStyle: AppTypography.numeric(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary(context),
                    ),
                    emptyPlaceholderText: l10n.noWeightLogsInRange,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _buildChartSemanticsLabel(
    AppLocalizations l10n,
    double? currentWeight,
    double? startWeight,
    double? delta,
  ) {
    if (currentWeight == null) {
      return '${l10n.weightTrendHeader}: ${l10n.noWeightLogsInRange}';
    }
    if (startWeight != null && delta != null) {
      final sign = delta >= 0 ? '+' : '';
      return '${l10n.weightTrendHeader}: ${currentWeight.toStringAsFixed(1)} kg, ${l10n.startWeightHeader} ${startWeight.toStringAsFixed(1)} kg ($sign${delta.toStringAsFixed(1)} kg)';
    }
    return '${l10n.weightTrendHeader}: ${currentWeight.toStringAsFixed(1)} kg';
  }
}
