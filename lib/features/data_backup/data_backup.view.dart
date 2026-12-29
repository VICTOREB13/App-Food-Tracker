import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:path/path.dart' as p;
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/core/ui/components/ve_dialog_header.dart';
import 'widgets/json_file_picker_dialog.dart';
import 'data_backup.controller.dart';

/// Card providing real JSON file export and import functionality.
/// Refactored under Vertical Slice Architecture / Micro-MVC (< 300 LoC budget).
class DataBackupView extends StatelessWidget {
  final Future<String> Function()? onExport;
  final Future<Map<String, int>> Function(String)? onImport;
  final Future<File> Function()? onExportFile;
  final Future<Map<String, int>> Function(File)? onImportFile;
  final DataBackupController? controller;
  final bool embedded;

  const DataBackupView({
    super.key,
    this.onExport,
    this.onImport,
    this.onExportFile,
    this.onImportFile,
    this.controller,
    this.embedded = false,
  });

  DataBackupController get _controller =>
      controller ?? resolveService<DataBackupController>(() => DataBackupController.instance);

  Future<void> _handleExport(BuildContext context) async {
    try {
      final File file;
      if (onExportFile != null) {
        file = await onExportFile!();
      } else if (onExport != null) {
        final json = await onExport!();
        final dir = await _controller.resolveBackupDirectory();
        final dateStamp = DateTime.now().millisecondsSinceEpoch;
        file = File(p.join(dir.path, 'backup_$dateStamp.json'));
        await file.writeAsString(json, flush: true);
      } else {
        file = await _controller.exportBackup();
      }

      final length = await file.length();
      final fileSizeKb = (length / 1024).toStringAsFixed(1);
      final fileName = p.basename(file.path);

      if (!context.mounted) return;
      final l10n = AppLocalizations.of(context);

      await showDialog<void>(
        context: context,
        builder: (dialogCtx) {
          var copied = false;
          return StatefulBuilder(
            builder: (ctx, setDialogState) => VeDialogSurface(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    VeDialogHeader(
                      title: l10n.jsonFileCreatedTitle,
                      icon: Icons.check_circle_outline,
                      iconColor: AppColors.success,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n.backupGeneratedPathDesc,
                      style: AppTypography.body(fontSize: 12, color: AppColors.textSecondary(ctx), height: 1.4),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.protein.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.protein.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fileName,
                            style: AppTypography.body(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textForAccent(ctx, AppColors.protein),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.fileSizeLabel(fileSizeKb),
                            style: AppTypography.numeric(fontSize: 11, color: AppColors.textSecondary(ctx)),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            file.path,
                            style: AppTypography.body(fontSize: 11, color: AppColors.textMuted(ctx)),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (copied) ...[
                      const SizedBox(height: 8),
                      Row(children: [
                        Icon(Icons.check, size: 16, color: AppColors.textForAccent(ctx, AppColors.success)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            l10n.filePathCopiedSnackBar,
                            style: AppTypography.body(fontSize: 12, color: AppColors.textForAccent(ctx, AppColors.success)),
                          ),
                        ),
                      ]),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: file.path));
                            setDialogState(() => copied = true);
                          },
                          child: Text(
                            l10n.copyPathAction,
                            style: AppTypography.body(
                              fontWeight: FontWeight.w600,
                              color: AppColors.textForAccent(ctx, AppColors.protein),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.successFill,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            minimumSize: const Size(0, 48),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(l10n.acceptAction, style: AppTypography.body(fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    } catch (e) {
      if (!context.mounted) return;
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.backupGenerationError(e.toString())),
          backgroundColor: AppColors.primary,
        ),
      );
    }
  }

  Future<void> _handleImport(BuildContext context) async {
    final result = await showDialog<Map<String, int>>(
      context: context,
      builder: (dialogCtx) => JsonFilePickerDialog(
        onRestoreFile: (file) async {
          if (onImportFile != null) {
            return await onImportFile!(file);
          }
          if (onImport != null) {
            final content = await file.readAsString();
            return await onImport!(content);
          }
          return await _controller.restoreBackup(file: file);
        },
      ),
    );

    if (result != null && context.mounted) {
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l10n.backupRestoreSuccess(
              (result['imported_meals'] ?? 0).toString(),
              (result['imported_pantry'] ?? 0).toString(),
            ),
          ),
          backgroundColor: AppColors.successFill,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
          Row(
            children: [
              Icon(Icons.sync_alt_outlined, size: 20, color: AppColors.textForAccent(context, AppColors.protein)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.backupAndMigrationHeader,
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
          const SizedBox(height: 8),
          Text(
            l10n.backupAndMigrationDesc,
            style: AppTypography.body(
              fontSize: 12,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _handleExport(context),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    side: BorderSide(color: AppColors.border(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.file_upload_outlined, size: 16),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(l10n.exportJsonAction, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _handleImport(context),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    side: BorderSide(color: AppColors.border(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.file_download_outlined, size: 16),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(l10n.importJsonAction, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    return embedded ? Padding(padding: const EdgeInsets.all(16), child: content) : VeCard(child: content);
  }
}
