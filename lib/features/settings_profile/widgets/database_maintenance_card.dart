import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';

class DatabaseMaintenanceCard extends StatelessWidget {
  final Map<String, dynamic> stats;
  final bool isLoading;
  final VoidCallback onOptimize;
  final VoidCallback? onClearPortionMemory;
  final bool embedded;

  const DatabaseMaintenanceCard({
    super.key,
    required this.stats,
    required this.isLoading,
    required this.onOptimize,
    this.onClearPortionMemory,
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final mealsCount = stats['meals_count'] ?? 0;
    final pantryCount = stats['pantry_count'] ?? 0;
    final fileSizeKb = stats['file_size_kb'] ?? '0.0';
    final hasWal = stats.containsKey('wal_size_kb') && stats['wal_size_kb'] != null;
    final hasQuickCheck = stats['quick_check_ok'] is bool;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
          Row(
            children: [
              const Icon(Icons.storage_outlined, size: 20, color: AppColors.carbs),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.databaseMaintenanceHeader,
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
                  label: l10n.mealsStatLabel,
                  value: '$mealsCount',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildStatTile(
                  context,
                  label: l10n.pantryStatLabel,
                  value: '$pantryCount',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildStatTile(
                  context,
                  label: l10n.dbSizeLabel,
                  value: '$fileSizeKb KB',
                ),
              ),
            ],
          ),
          if (hasWal || hasQuickCheck) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (hasWal)
                  Container(
                    key: const Key('db_wal_pill'),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border(context)),
                    ),
                    child: Text(
                      '${l10n.dbWalLabel}: ${stats['wal_size_kb']} KB',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                  ),
                if (hasQuickCheck) _buildIntegrityPill(context, l10n, stats['quick_check_ok'] as bool),
              ],
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: isLoading ? null : onOptimize,
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppColors.border(context)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              icon: isLoading
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cleaning_services_outlined, size: 16),
              label: Text(
                isLoading ? l10n.optimizingDatabase : l10n.optimizeAndCompactAction,
                style: AppTypography.body(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          if (onClearPortionMemory != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                key: const Key('clear_portion_memory_button'),
                onPressed: isLoading ? null : onClearPortionMemory,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textSecondary(context),
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: AppColors.border(context)),
                  ),
                ),
                icon: const Icon(Icons.history_toggle_off_outlined, size: 16),
                label: Text(
                  l10n.clearPortionMemoryAction,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  style: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ],
      );
    return embedded ? Padding(padding: const EdgeInsets.all(16), child: content) : VeCard(child: content);
  }

  Widget _buildIntegrityPill(BuildContext context, AppLocalizations l10n, bool isHealthy) {
    final isDark = AppColors.isDark(context);
    final baseColor = isHealthy ? AppColors.success : AppColors.caloriesFlame;
    final fgColor = isHealthy
        ? (isDark ? AppColors.success : const Color(0xFF166534))
        : (isDark ? AppColors.caloriesFlame : const Color(0xFF9A3412));
    return Container(
      key: const Key('db_integrity_pill'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: baseColor.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: baseColor.withValues(alpha: isDark ? 0.35 : 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isHealthy ? Icons.verified_outlined : Icons.warning_amber_rounded,
            size: 14,
            color: fgColor,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              isHealthy ? l10n.dbHealthOkLabel : l10n.dbHealthWarningLabel,
              style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w600, color: fgColor),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatTile(BuildContext context, {required String label, required String value}) {
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.body(
              fontSize: 11,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            textAlign: TextAlign.center,
            style: AppTypography.display(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary(context),
            ),
          ),
        ],
      ),
    );
  }
}
