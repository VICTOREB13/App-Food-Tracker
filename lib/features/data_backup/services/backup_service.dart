import 'dart:io';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/features/data_backup/data_backup.controller.dart';

/// Legacy service facade delegating to DataBackupController.
/// Maintained for backwards compatibility across existing controllers and dialogs (< 300 LoC).
class BackupService {
  static final BackupService instance = BackupService._();
  final DataBackupController? _controllerOverride;

  BackupService({DataBackupController? controller}) : _controllerOverride = controller;
  BackupService._() : _controllerOverride = null;

  DataBackupController get _controller =>
      _controllerOverride ?? resolveService<DataBackupController>(() => DataBackupController.instance);

  /// Resolves the dedicated local directory for JSON backups.
  Future<Directory> getBackupDirectory() => _controller.resolveBackupDirectory();

  /// Exports full database snapshot to an indented JSON string.
  Future<String> exportToJsonString() => _controller.exportToJsonString();

  /// Exports full database snapshot directly into a physical `.json` file.
  Future<File> exportToJsonFile({String? customDirectoryPath}) =>
      _controller.exportBackup(customDirectoryPath: customDirectoryPath);

  /// Lists all `.json` backup files discovered in the default backup locations, sorted newest first.
  Future<List<File>> listAvailableBackups({String? customDirectoryPath}) =>
      _controller.listAvailableBackups(customDirectoryPath: customDirectoryPath);

  /// Backwards compatibility alias for listAvailableBackups.
  Future<List<File>> listBackups({String? customDirectoryPath}) =>
      listAvailableBackups(customDirectoryPath: customDirectoryPath);

  /// Inspects a backup file and returns metadata preview map.
  Future<Map<String, dynamic>> inspectBackupFile(File file) async {
    final meta = await _controller.inspectBackupFile(file);
    return meta.toMap();
  }

  /// Restores database content directly from a physical `.json` file.
  Future<Map<String, int>> importFromFile(File file) =>
      _controller.restoreBackup(file: file);

  /// Backwards compatibility alias for importFromFile.
  Future<Map<String, int>> importBackupFromFile(File file) =>
      importFromFile(file);

  /// Restores database content from raw JSON string with SQLite transaction guarantees.
  Future<Map<String, int>> importFromJsonString(String jsonContent) =>
      _controller.restoreBackup(jsonContent: jsonContent);
}
