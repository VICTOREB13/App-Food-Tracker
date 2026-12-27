import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/models/analysis_task.dart';
import 'package:food_tracker/core/services/ai/decision_gate_reason.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_context_helper.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Persistence, crash-recovery, and image lifecycle helpers for [AnalysisTask].
class AnalysisQueuePersistenceHelper {
  AnalysisQueuePersistenceHelper._();

  static const String imageMissingCode = 'image_missing';

  /// Pre-saves compressed photos to disk before the worker runs so a crash
  /// cannot orphan an in-memory-only task. Keeps original raw bytes intact
  /// for later high-detail recompression.
  static Future<void> presaveImagesIfNeeded(AnalysisTask task) async {
    final raw = task.rawImageBytes;
    if (task.imagePath.isNotEmpty || raw == null || raw.lengthInBytes <= 4) {
      return;
    }
    try {
      final compressed =
          await ImageProcessingService.instance.compressAndResizeAsync(raw);
      final compressedExtras = <Uint8List>[];
      final rawExtras = (task.extraFrameBytes ?? const <Uint8List>[]).take(2).toList();
      for (final frame in rawExtras) {
        compressedExtras.add(
          await ImageProcessingService.instance.compressAndResizeAsync(frame),
        );
      }
      final primaryPath = await ImageProcessingService.instance.saveMealImage(
        compressed,
        mealType: task.mealType,
        date: task.date,
      );
      final savedExtras = <String>[];
      for (final extra in compressedExtras) {
        savedExtras.add(
          await ImageProcessingService.instance.saveMealImage(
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
    } catch (e) {
      debugPrint('AnalysisQueueService: pre-save failed, worker will retry ($e)');
    }
  }

  /// Compresses and saves raw frames during normal worker processing.
  static Future<void> compressAndSaveForProcessing(
    AnalysisTask task, {
    required AppLocalizations l10n,
    required Future<void> Function(AnalysisTask, double, String) onProgress,
  }) async {
    final rawPrimary = task.rawImageBytes;
    if (task.imagePath.isNotEmpty || rawPrimary == null) return;
    await onProgress(task, 0.20, l10n.queueCompressingImage);
    final compressed = await ImageProcessingService.instance
        .compressAndResizeAsync(rawPrimary);
    final compressedExtras = <Uint8List>[];
    if (task.extraFrameBytes != null && task.extraFrameBytes!.isNotEmpty) {
      for (final frame in task.extraFrameBytes!.take(2)) {
        compressedExtras.add(
          await ImageProcessingService.instance.compressAndResizeAsync(frame),
        );
      }
    }
    await onProgress(task, 0.35, l10n.queueSavingPhoto);
    task.imagePath = await ImageProcessingService.instance.saveMealImage(
      compressed,
      mealType: task.mealType,
      date: task.date,
    );
    final savedExtras = <String>[];
    for (final extra in compressedExtras) {
      savedExtras.add(
        await ImageProcessingService.instance.saveMealImage(
          extra,
          mealType: task.mealType,
          date: task.date,
        ),
      );
    }
    task.extraImagePaths = savedExtras;
    task.extraFrameBytes = null;
    await persistTask(task);
  }

  /// Persists [task] against only the columns currently present in SQLite.
  static Future<void> persistTask(AnalysisTask task) async {
    task.updatedAt = DateTime.now();
    try {
      final db = await DatabaseService.instance.database;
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
  static Future<void> mergeRecoveredTasks(List<AnalysisTask> tasks) async {
    final db = await DatabaseService.instance.database;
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
      final meal = mealId != null
          ? await DatabaseService.instance.getMealById(mealId)
          : null;
      tasks.add(await restoreTask(row, meal));
      knownIds.add(id);
    }
  }

  /// Recovers one persisted task row according to its last known status.
  static Future<AnalysisTask> restoreTask(
    Map<String, dynamic> row,
    Meal? meal,
  ) async {
    final task = AnalysisTask.fromDbMap(row, resultMeal: meal);
    if (task.status == AnalysisStatus.waitingConfirmation) return task;
    if (!task.isPending) return task;

    final existing = meal ??
        await DatabaseService.instance.getMealById(task.id) ??
        (task.imagePath.isNotEmpty
            ? await DatabaseService.instance
                .getMealByImagePath(task.imagePath)
            : null);
    if (existing != null) {
      task.resultMeal = existing;
      task.status = AnalysisStatus.completed;
      task.progress = 1.0;
      task.stage = AnalysisQueueContextHelper.currentL10n().queueCompleted;
      task.error = null;
      task.errorCode = null;
      await persistTask(task);
      return task;
    }

    if (task.imagePath.isNotEmpty && File(task.imagePath).existsSync()) {
      task.status = AnalysisStatus.queued;
      if (task.progress <= 0.0 || task.progress >= 1.0) task.progress = 0.05;
      await persistTask(task);
      return task;
    }

    task.status = AnalysisStatus.failed;
    task.error = AnalysisQueueContextHelper.currentL10n().queueImageMissingError;
    task.errorCode = imageMissingCode;
    task.rawImageBytes = null;
    task.extraFrameBytes = null;
    await persistTask(task);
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

  /// Deletes task image files that are not referenced by any saved meal.
  static Future<void> deleteUnreferencedImages(AnalysisTask task) async {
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

    final referenced = <String>{};
    try {
      final meals = await DatabaseService.instance.getAllMeals();
      for (final meal in meals) {
        referenced.addAll(meal.allImagePaths);
      }
    } catch (_) {}

    for (final path in paths) {
      if (referenced.contains(path)) continue;
      await ImageProcessingService.instance.deleteMealImage(path);
    }
  }
}
