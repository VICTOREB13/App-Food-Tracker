import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:intl/intl.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/features/biometrics_weight/models/weight_log.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';

/// Bento card displaying the recent weight log history with dates, values, and notes.
class WeightHistoryBentoCard extends StatefulWidget {
  final List<WeightLog> logs;

  const WeightHistoryBentoCard({
    super.key,
    required this.logs,
  });

  @override
  State<WeightHistoryBentoCard> createState() => _WeightHistoryBentoCardState();
}

class _WeightHistoryBentoCardState extends State<WeightHistoryBentoCard> {
  bool _expanded = false;
  late List<WeightLog> _sortedLogs;

  @override
  void initState() {
    super.initState();
    _sortedLogs = _sortDescending(widget.logs);
  }

  @override
  void didUpdateWidget(covariant WeightHistoryBentoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.logs, widget.logs)) {
      _sortedLogs = _sortDescending(widget.logs);
    }
  }

  static List<WeightLog> _sortDescending(List<WeightLog> source) {
    if (source.length <= 1) return source;
    return List<WeightLog>.from(source)..sort((a, b) => b.date.compareTo(a.date));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sortedLogs = _sortedLogs;
    final primaryFg = AppColors.textForAccent(context, AppColors.primary);

    final displayLogs = _expanded ? sortedLogs : sortedLogs.take(4).toList();

    return VeCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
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
                      Icons.history_rounded,
                      color: primaryFg,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    l10n.weightHistoryHeader,
                    style: AppTypography.body(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                ],
              ),
              Text(
                '${sortedLogs.length} ${sortedLogs.length == 1 ? l10n.singleRecord : l10n.multipleRecords}',
                style: AppTypography.numeric(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textMuted(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (sortedLogs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  l10n.noWeightRecordsInPeriod,
                  style: AppTypography.body(
                    fontSize: 12,
                    color: AppColors.textMuted(context),
                  ),
                ),
              ),
            )
          else ...[
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: displayLogs.length,
              separatorBuilder: (_, __) => Divider(
                color: AppColors.border(context),
                height: 16,
              ),
              itemBuilder: (context, index) {
                final log = displayLogs[index];
                final localeCode = Localizations.localeOf(context).languageCode;
                final dateStr = DateFormat('EEE, d MMM yyyy', localeCode).format(log.date);
                final hasNotes = log.notes != null && log.notes!.trim().isNotEmpty;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          dateStr,
                          style: AppTypography.body(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary(context),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              log.weight.toStringAsFixed(1),
                              style: AppTypography.numeric(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary(context),
                              ),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'kg',
                              style: AppTypography.body(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary(context),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (hasNotes) ...[
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.notes_rounded,
                            size: 13,
                            color: AppColors.textMuted(context),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              log.notes!.trim(),
                              style: AppTypography.body(
                                fontSize: 11,
                                fontStyle: FontStyle.italic,
                                color: AppColors.textSecondary(context),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),

            if (sortedLogs.length > 4) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  icon: Icon(
                    _expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                    size: 16,
                    color: primaryFg,
                  ),
                  label: Text(
                    _expanded ? l10n.viewLess : l10n.viewAllCount('${sortedLogs.length}'),
                    style: AppTypography.body(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: primaryFg,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
