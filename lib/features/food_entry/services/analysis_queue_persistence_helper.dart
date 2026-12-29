import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/database_service_interface.dart';
import 'package:food_tracker/core/models/analysis_task.dart';
import 'package:food_tracker/core/services/ai/decision_gate_reason.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_context_helper.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Tuple of compressed primary and extra JPEG bytes kept in memory to skip disk re-reads.
typedef CompressedTaskFrames = ({Uint8List primary, List<Uint8List> extras});

/// Persistence, crash-recovery, and image lifecycle helpers for [AnalysisTask].
class AnalysisQueuePersistenceHelper {
  AnalysisQueuePersistenceHelper._();

  static const String imageMissingCode = 'image_missing';

  /// Pre-saves compressed photos to disk before the worker runs so a crash
  /// cannot orphan an in-memory-only task. Keeps original raw bytes intact
  /// for later high-detail recompression and returns compressed bytes for reuse.
  static Future<CompressedTaskFrames?> presaveImagesIfNeeded(
    AnalysisTask task, {
    Uint8List? precompressedPrimary,
    ImageProcessingService? imageService,
  }) async {
    final hasPrecompressed =
        precompressedPrimary != null && precompressedPrimary.isNotEmpty;
    final raw = task.rawImageBytes;
    if (task.imagePath.isNotEmpty ||
        (!hasPrecompressed && (raw == null || raw.lengthInBytes <= 4))) {
      return null;
    }
    final images = imageService ??
        resolveService<ImageProcessingService>(() => ImageProcessingService.instance);
    try {
      final rawExtras = (task.extraFrameBytes ?? const <Uint8List>[]).take(2).toList();
      final primaryFuture = hasPrecompressed
          ? Future<Uint8List>.value(precompressedPrimary)
          : images.compressAndResizeAsync(raw!);
      final allCompressed = await Future.wait([
        primaryFuture,
        for (final frame in rawExtras) images.compressAndResizeAsync(frame),
      ]);
      final compressed = allCompressed.first;
      final compressedExtras = allCompressed.sublist(1);
      final primaryPath = await images.saveMealImage(
        compressed,
        mealType: task.mealType,
        date: task.date,
      );
      final savedExtras = <String>[];
      for (final extra in compressedExtras) {
        savedExtras.add(
          await images.saveMealImage(
            extra,
            mealType: task.mealType,
            date: task.date,
          ),
        );
      }
      task.imagePath = primaryPath;
      if (savedExtras.isNotEmpty) {
        task.extraImagePaths = savedExtras;
        if (savedExtras.length == rawExtras.length) task.extraFrameBytes = null;
      }
      return (primary: compressed, extras: compressedExtras);
    } catch (e) {
      debugPrint('AnalysisQueueService: pre-save failed, worker will retry ($e)');
      return null;
    }
  }

  /// Compresses and saves raw frames during normal worker processing.
  static Future<CompressedTaskFrames?> compressAndSaveForProcessing(
    AnalysisTask task, {
    required AppLocalizations l10n,
    required Future<void> Function(AnalysisTask, double, String) onProgress,
    ImageProcessingService? imageService,
  }) async {
    final rawPrimary = task.rawImageBytes;
    if (task.imagePath.isNotEmpty || rawPrimary == null) return null;
    final images = imageService ??
        resolveService<ImageProcessingService>(() => ImageProcessingService.instance);
    await onProgress(task, 0.20, l10n.queueCompressingImage);
    final rawExtras = (task.extraFrameBytes ?? const <Uint8List>[]).take(2).toList();
    final allCompressed = await Future.wait([
      images.compressAndResizeAsync(rawPrimary),
      for (final frame in rawExtras) images.compressAndResizeAsync(frame),
    ]);
    final compressed = allCompressed.first;
    final compressedExtras = allCompressed.sublist(1);
    await onProgress(task, 0.35, l10n.queueSavingPhoto);
    task.imagePath = await images.saveMealImage(
      compressed,
      mealType: task.mealType,
      date: task.date,
    );
    final savedExtras = <String>[];
    for (final extra in compressedExtras) {
      savedExtras.add(
        await images.saveMealImage(
          extra,
          mealType: task.mealType,
          date: task.date,
        ),
      );
    }
    task.extraImagePaths = savedExtras;
    task.extraFrameBytes = null;
    await persistTask(task);
    return (primary: compressed, extras: compressedExtras);
  }

  static Future<void> deleteWhere(
    String where,
    List<Object?> args, {
    IDatabaseService? databaseService,
  }) async {
    final dbSvc = databaseService ?? resolveService<IDatabaseService>(() => DatabaseService.instance);
    try {
      await (await dbSvc.database).delete('analysis_queue', where: where, whereArgs: args);
    } catch (_) {}
  }

  /// Persists [task] against only the columns currently present in SQLite.
  static Future<void> persistTask(
    AnalysisTask task, {
    IDatabaseService? databaseService,
  }) async {
    task.updatedAt = DateTime.now();
    final dbSvc = databaseService ?? resolveService<IDatabaseService>(() => DatabaseService.instance);
    try {
      final db = await dbSvc.database;
      final columns =
          await DatabaseSchema.getTableColumns(db, db, 'analysis_queue');
      final map = task.toDbMap();
      if (columns.isNotEmpty) {
        map.removeWhere((key, _) => !columns.contains(key));
      }
      await db.insert(
        'analysis_queue',
        map,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  /// Merges persisted rows into [tasks] without clobbering newly enqueued tasks.
  static Future<void> mergeRecoveredTasks(
    List<AnalysisTask> tasks, {
    IDatabaseService? databaseService,
  }) async {
    final dbSvc = databaseService ?? resolveService<IDatabaseService>(() => DatabaseService.instance);
    final db = await dbSvc.database;
    final rows = await db.query(
      'analysis_queue',
      orderBy: 'created_at DESC',
      limit: 20,
    );
    final knownIds = tasks.map((t) => t.id).toSet();
    for (final row in rows) {
      final id = row['id']?.toString();
      if (id == null || id.isEmpty || knownIds.contains(id)) continue;
      final mealId = row['result_meal_id'] as String?;
      final meal = mealId != null ? await dbSvc.getMealById(mealId) : null;
      tasks.add(await restoreTask(row, meal, databaseService: dbSvc));
      knownIds.add(id);
    }
  }

  /// Recovers one persisted task row according to its last known status.
  static Future<AnalysisTask> restoreTask(
    Map<String, dynamic> row,
    Meal? meal, {
    IDatabaseService? databaseService,
  }) async {
    final dbSvc = databaseService ?? resolveService<IDatabaseService>(() => DatabaseService.instance);
    final task = AnalysisTask.fromDbMap(row, resultMeal: meal);
    if (task.status == AnalysisStatus.waitingConfirmation) return task;
    if (!task.isPending) return task;

    final existing = meal ??
        await dbSvc.getMealById(task.id) ??
        (task.imagePath.isNotEmpty ? await dbSvc.getMealByImagePath(task.imagePath) : null);
    if (existing != null) {
      task.resultMeal = existing;
      task.status = AnalysisStatus.completed;
      task.progress = 1.0;
      task.stage = AnalysisQueueContextHelper.currentL10n().queueCompleted;
      task.error = null;
      task.errorCode = null;
      await persistTask(task, databaseService: dbSvc);
      return task;
    }

    if (task.imagePath.isNotEmpty && File(task.imagePath).existsSync()) {
      task.status = AnalysisStatus.queued;
      if (task.progress <= 0.0 || task.progress >= 1.0) task.progress = 0.05;
      await persistTask(task, databaseService: dbSvc);
      return task;
    }

    task.status = AnalysisStatus.failed;
    task.error = AnalysisQueueContextHelper.currentL10n().queueImageMissingError;
    task.errorCode = imageMissingCode;
    task.rawImageBytes = null;
    task.extraFrameBytes = null;
    await persistTask(task, databaseService: dbSvc);
    return task;
  }

  /// Returns whether a failed task qualifies for automatic lifecycle resume.
  static bool isAutoRetryable(AnalysisTask task) =>
      task.status == AnalysisStatus.failed &&
      task.retryCount < 2 &&
      (task.errorCode == DecisionGateReason.networkError ||
          task.errorCode == DecisionGateReason.timeout) &&
      task.imagePath.isNotEmpty &&
      File(task.imagePath).existsSync();

  /// Retains all active/pending tasks and at most [maxInactive] newest completed/failed tasks.
  /// Clears in-memory byte buffers of evicted tasks and returns them for cache cleanup.
  static List<AnalysisTask> pruneInactiveTasks(
    List<AnalysisTask> tasks, {
    int maxInactive = 20,
  }) {
    final inactive = tasks.where((t) => !t.isPending).toList();
    if (inactive.length <= maxInactive) return const [];
    inactive.sort((a, b) {
      final cmp = b.updatedAt.compareTo(a.updatedAt);
      return cmp != 0 ? cmp : b.createdAt.compareTo(a.createdAt);
    });
    final evicted = inactive.sublist(maxInactive);
    final evictedIds = evicted.map((t) => t.id).toSet();
    for (final task in evicted) {
      task.rawImageBytes = null;
      task.extraFrameBytes = null;
    }
    tasks.removeWhere((t) => evictedIds.contains(t.id));
    return evicted;
  }

  /// Deletes task image files that are not referenced by any saved meal.
  static Future<void> deleteUnreferencedImages(
    AnalysisTask task, {
    DatabaseService? databaseService,
    ImageProcessingService? imageService,
  }) async {
    final paths = <String>{};
    void addPath(String? raw) {
      final trimmed = raw?.trim() ?? '';
      if (trimmed.isNotEmpty) paths.add(trimmed);
    }

    addPath(task.imagePath);
    for (final extra in task.extraImagePaths) {
      addPath(extra);
    }
    if (paths.isEmpty) return;

    final db = databaseService ?? resolveService<DatabaseService>(() => DatabaseService.instance);
    final images = imageService ?? resolveService<ImageProcessingService>(() => ImageProcessingService.instance);
    final referenced = <String>{};
    try {
      referenced.addAll(await db.getReferencedImagePaths());
    } catch (_) {}

    for (final path in paths) {
      if (referenced.contains(path)) continue;
      await images.deleteMealImage(path);
    }
  }
}
