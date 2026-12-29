import 'package:food_tracker/core/di/service_registry.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/platform/local_telemetry_service.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Compact local diagnostics card displaying bounded AI/DB telemetry metrics.
class DiagnosticsTelemetryCard extends StatefulWidget {
  final bool embedded;
  final LocalTelemetryService? service;

  const DiagnosticsTelemetryCard({
    super.key,
    this.embedded = false,
    this.service,
  });

  @override
  State<DiagnosticsTelemetryCard> createState() => _DiagnosticsTelemetryCardState();
}

class _DiagnosticsTelemetryCardState extends State<DiagnosticsTelemetryCard> {
  LocalTelemetryService get _service =>
      widget.service ?? resolveService<LocalTelemetryService>(() => LocalTelemetryService.instance);

  Future<void> _copyLog() async {
    final l10n = AppLocalizations.of(context);
    final payload = _service.exportSanitizedJson();
    await Clipboard.setData(ClipboardData(text: payload));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.diagnosticsLogCopiedMessage)),
    );
  }

  Future<void> _clearLog() async {
    final l10n = AppLocalizations.of(context);
    await _service.clear();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.diagnosticsLogClearedMessage)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final summary = _service.summarize();
    final isDark = AppColors.isDark(context);
    final errorAccent = summary.errors > 0
        ? AppColors.textForAccent(context, AppColors.caloriesFlame)
        : AppColors.textSecondary(context);
    final cacheAccent = AppColors.textForAccent(context, AppColors.success);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.insights_outlined,
              size: 20,
              color: AppColors.textForAccent(context, AppColors.aiAccent),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.diagnosticsTelemetryHeader,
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
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildStatTile(
                context,
                label: l10n.diagnosticsHitRateLabel,
                value: '${summary.hitRatePercent.toStringAsFixed(0)}%',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildStatTile(
                context,
                label: l10n.diagnosticsAvgLatencyLabel,
                value: '${summary.avgLatencyMs.toStringAsFixed(0)} ms',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildStatTile(
                context,
                label: l10n.diagnosticsEventsLabel,
                value: '${summary.totalEvents}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _buildCountPill(
              context,
              key: const Key('diagnostics_cache_pill'),
              label: '${l10n.diagnosticsCacheLabel}: ${summary.cacheHits}',
              fgColor: summary.cacheHits > 0 ? cacheAccent : AppColors.textSecondary(context),
              bgColor: summary.cacheHits > 0
                  ? AppColors.success.withValues(alpha: isDark ? 0.14 : 0.08)
                  : AppColors.surfaceSubtle(context),
              borderColor: summary.cacheHits > 0
                  ? AppColors.success.withValues(alpha: isDark ? 0.35 : 0.25)
                  : AppColors.border(context),
            ),
            _buildCountPill(
              context,
              key: const Key('diagnostics_offline_pill'),
              label: '${l10n.diagnosticsOfflineLabel}: ${summary.localOfflineHits}',
              fgColor: AppColors.textSecondary(context),
            ),
            _buildCountPill(
              context,
              key: const Key('diagnostics_api_pill'),
              label: '${l10n.diagnosticsApiLabel}: ${summary.remoteCalls}',
              fgColor: AppColors.textSecondary(context),
            ),
            _buildCountPill(
              context,
              key: const Key('diagnostics_errors_pill'),
              label: '${l10n.diagnosticsErrorsLabel}: ${summary.errors}',
              fgColor: errorAccent,
              bgColor: summary.errors > 0
                  ? AppColors.caloriesFlame.withValues(alpha: isDark ? 0.14 : 0.08)
                  : AppColors.surfaceSubtle(context),
              borderColor: summary.errors > 0
                  ? AppColors.caloriesFlame.withValues(alpha: isDark ? 0.35 : 0.25)
                  : AppColors.border(context),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('diagnostics_copy_log_button'),
              onPressed: _copyLog,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                side: BorderSide(color: AppColors.border(context)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.copy_outlined, size: 16),
              label: Text(
                l10n.diagnosticsCopyLogAction,
                style: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            TextButton.icon(
              key: const Key('diagnostics_clear_button'),
              onPressed: _clearLog,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textSecondary(context),
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: AppColors.border(context)),
                ),
              ),
              icon: const Icon(Icons.delete_outline, size: 16),
              label: Text(
                l10n.diagnosticsClearAction,
                style: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ],
    );

    return widget.embedded ? Padding(padding: const EdgeInsets.all(16), child: content) : VeCard(child: content);
  }

  Widget _buildStatTile(
    BuildContext context, {
    required String label,
    required String value,
  }) {
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppTypography.body(
              fontSize: 11,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppTypography.numeric(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCountPill(
    BuildContext context, {
    required Key key,
    required String label,
    required Color fgColor,
    Color? bgColor,
    Color? borderColor,
  }) {
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor ?? AppColors.surfaceSubtle(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor ?? AppColors.border(context)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.numeric(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fgColor,
        ),
      ),
    );
  }
}
