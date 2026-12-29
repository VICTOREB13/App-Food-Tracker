import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:path/path.dart' as p;
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/features/data_backup/services/backup_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_dialog_header.dart';

/// Modal dialog allowing the user to select a JSON backup file via the native system file picker.
class JsonFilePickerDialog extends StatefulWidget {
  final Future<Map<String, int>> Function(File file) onRestoreFile;
  final BackupService? backupService;

  const JsonFilePickerDialog({
    super.key,
    required this.onRestoreFile,
    this.backupService,
  });

  @override
  State<JsonFilePickerDialog> createState() => _JsonFilePickerDialogState();
}

class _JsonFilePickerDialogState extends State<JsonFilePickerDialog> {
  File? _selectedFile;
  Map<String, dynamic>? _previewMetadata;
  bool _isPicking = false;
  bool _isRestoring = false;
  String? _errorMessage;

  Future<void> _pickFileWithNativePicker() async {
    setState(() {
      _isPicking = true;
      _errorMessage = null;
    });

    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );

      if (picked != null && picked.path != null && picked.path!.isNotEmpty) {
        final file = File(picked.path!);
        if (await file.exists()) {
          await _selectFile(file);
        } else {
          if (!mounted) return;
          final l10n = AppLocalizations.of(context);
          setState(() => _errorMessage = l10n.invalidOrCorruptFileError(picked.path!));
        }
      }
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        setState(() => _errorMessage = l10n.filePickerOpenError(e.toString()));
      }
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  Future<void> _selectFile(File file) async {
    setState(() {
      _selectedFile = file;
      _errorMessage = null;
    });

    try {
      final service = widget.backupService ?? resolveService<BackupService>(() => BackupService.instance);
      final meta = await service.inspectBackupFile(file);
      if (mounted) setState(() => _previewMetadata = meta);
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        setState(() {
          _previewMetadata = null;
          _errorMessage = l10n.invalidOrCorruptFileError(e.toString());
        });
      }
    }
  }

  Future<void> _confirmRestore() async {
    if (_selectedFile == null) return;
    setState(() => _isRestoring = true);

    try {
      final result = await widget.onRestoreFile(_selectedFile!);
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        setState(() {
          _isRestoring = false;
          _errorMessage = l10n.restoreProcessError(e.toString());
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final successText = AppColors.textForAccent(context, AppColors.success);
    return VeDialogSurface(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VeDialogHeader(
              title: l10n.importBackupJsonTitle,
              icon: Icons.file_download_outlined,
              iconColor: AppColors.success,
            ),
            const SizedBox(height: 12),
            Text(
              l10n.importBackupJsonInstruction,
              style: AppTypography.body(fontSize: 12, color: AppColors.textSecondary(context), height: 1.4),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              key: const Key('native_file_picker_button'),
              onPressed: (_isPicking || _isRestoring) ? null : _pickFileWithNativePicker,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.successFill,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: _isPicking
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.folder_open_rounded, size: 20),
              label: Text(
                _isPicking ? l10n.loadingLabel : l10n.selectJsonFileAction,
                style: AppTypography.body(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
            if (_selectedFile != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.protein.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: successText),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.check_circle, size: 16, color: successText),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            p.basename(_selectedFile!.path),
                            style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.bold),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _selectedFile!.path,
                      style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context)),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
            if (_previewMetadata != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle(context),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.restoreContentLabel, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.bold, color: successText)),
                    const SizedBox(height: 4),
                    Text(
                      '${l10n.previewMealsCount((_previewMetadata!['meals_count'] ?? 0).toString())}\n'
                      '${l10n.previewPantryCount((_previewMetadata!['pantry_count'] ?? 0).toString())}\n'
                      '${l10n.previewWeightCount((_previewMetadata!['weight_logs_count'] ?? 0).toString())}',
                      style: AppTypography.numeric(fontSize: 11, color: AppColors.textPrimary(context), height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
            if (_errorMessage != null) ...[
              const SizedBox(height: 8),
              Text(_errorMessage!, style: AppTypography.body(fontSize: 11, color: AppColors.textForAccent(context, AppColors.primary))),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.cancel, style: AppTypography.body(color: AppColors.textSecondary(context))),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  key: const Key('confirm_restore_button'),
                  onPressed: (_selectedFile != null && !_isRestoring) ? _confirmRestore : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.successFill,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: _isRestoring
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(l10n.restoreDataAction, style: AppTypography.body(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
