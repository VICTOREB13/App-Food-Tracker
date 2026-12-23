export 'package:food_tracker/core/models/analysis_task.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/features/dashboard/dashboard.controller.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/models/analysis_task.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/ai/ai_error_mapper.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/features/food_entry/services/analysis_provider_helper.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_context_helper.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/core/services/platform/notification_service.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_analysis_pacing.dart';

/// Background task orchestrator managing meal photo optimization, AI analysis, and retries.
class AnalysisQueueService extends ChangeNotifier {
  static final AnalysisQueueService instance = AnalysisQueueService._();
  AnalysisQueueService._();

  @visibleForTesting DecisionGateService? decisionGateOverride;
  @visibleForTesting IVisionModelProvider Function({required String apiKey, required String modelName, String? masterPrompt})? visionFactoryOverride;

  final List<AnalysisTask> _tasks = [];
  bool _isWorkerRunning = false;

  List<AnalysisTask> get tasks => List.unmodifiable(_tasks);
  List<AnalysisTask> get activeTasks => _tasks.where((t) => t.isPending).toList();
  List<AnalysisTask> get failedTasks => _tasks.where((t) => t.status == AnalysisStatus.failed).toList();
  List<AnalysisTask> get completedTasks => _tasks.where((t) => t.status == AnalysisStatus.completed).toList();
  List<AnalysisTask> get visibleTasks => _tasks.where((t) => t.isPending || t.status == AnalysisStatus.failed || t.status == AnalysisStatus.completed).toList();
  AnalysisTask? get currentActiveTask => _tasks.cast<AnalysisTask?>().firstWhere((t) => t != null && t.isPending, orElse: () => null);
  AnalysisTask? get latestCompletedTask => _tasks.cast<AnalysisTask?>().firstWhere((t) => t != null && t.status == AnalysisStatus.completed, orElse: () => null);
  AnalysisTask? get latestFailedTask => _tasks.cast<AnalysisTask?>().firstWhere((t) => t != null && t.status == AnalysisStatus.failed, orElse: () => null);

  Future<void> init() async {
    try {
      final db = await DatabaseService.instance.database;
      await DatabaseSchema.createAnalysisQueueTable(db);
      await db.delete('analysis_queue', where: 'status = ?', whereArgs: ['completed']);
      final rows = await db.query('analysis_queue', orderBy: 'created_at DESC', limit: 20);
      _tasks.clear();
      for (final r in rows) {
        final mealId = r['result_meal_id'] as String?;
        final meal = mealId != null ? await DatabaseService.instance.getMealById(mealId) : null;
        final task = AnalysisTask.fromDbMap(r, resultMeal: meal);
        if (task.isPending) {
          final existing = meal ?? await DatabaseService.instance.getMealById(task.id) ?? await DatabaseService.instance.getMealByImagePath(task.imagePath);
          if (existing != null) {
            task.resultMeal = existing; task.status = AnalysisStatus.completed;
            task.progress = 1.0; task.stage = AnalysisQueueContextHelper.currentL10n().queueCompleted;
          } else {
            task.status = (task.imagePath.isNotEmpty && File(task.imagePath).existsSync()) ? AnalysisStatus.queued : AnalysisStatus.failed;
          }
        }
        _tasks.add(task);
      }
      notifyListeners();
      if (_tasks.any((t) => t.status == AnalysisStatus.queued)) _triggerWorker();
    } catch (e) { debugPrint('AnalysisQueueService: Error initializing queue table: $e'); }
  }

  Future<AnalysisTask> _enqueue(AnalysisTask task) async {
    _tasks.insert(0, task);
    await _persistTaskToDb(task);
    notifyListeners();
    _triggerWorker();
    return task;
  }

  Future<AnalysisTask> enqueueMealAnalysis({
    required Uint8List rawImageBytes, required String mealType, required DateTime date,
    String? userContext, double? dishwareDiameterCm, double? dishDepthCm, String? dishShape,
    List<FoodItem>? initialItems, String? currentDishName,
  }) => _enqueue(AnalysisTask(
        rawImageBytes: rawImageBytes, dishwareDiameterCm: dishwareDiameterCm, dishDepthCm: dishDepthCm,
        dishShape: dishShape, mealType: mealType, date: date, userContext: userContext,
        status: AnalysisStatus.queued, progress: 0.05, stage: AnalysisQueueContextHelper.currentL10n().queueOptimizingPhoto,
      ));

  Future<AnalysisTask> enqueueMultiAngleMealAnalysis({
    required List<Uint8List> rawFramesBytes, required String mealType, required DateTime date,
    String? userContext, double? dishwareDiameterCm, double? dishDepthCm, String? dishShape,
  }) {
    if (rawFramesBytes.isEmpty) throw ArgumentError('rawFramesBytes must not be empty');
    final capped = rawFramesBytes.take(3).toList();
    final l10n = AnalysisQueueContextHelper.currentL10n();
    return _enqueue(AnalysisTask(
      rawImageBytes: capped.first, extraFrameBytes: capped.length > 1 ? capped.sublist(1) : null,
      dishwareDiameterCm: dishwareDiameterCm, dishDepthCm: dishDepthCm, dishShape: dishShape,
      mealType: mealType, date: date, userContext: userContext, status: AnalysisStatus.queued,
      progress: 0.05, stage: capped.length > 1 ? l10n.queueOptimizingAngles(capped.length) : l10n.queueOptimizingPhoto,
    ));
  }

  void _triggerWorker() { if (!_isWorkerRunning) _runWorkerLoop(); }

  Future<void> _runWorkerLoop() async {
    _isWorkerRunning = true;
    try {
      while (true) {
        final pending = _tasks.cast<AnalysisTask?>().lastWhere((t) => t != null && t.status == AnalysisStatus.queued, orElse: () => null);
        if (pending == null) break;
        await _processTask(pending);
      }
    } finally { _isWorkerRunning = false; }
  }

  Future<void> _updateProgress(AnalysisTask task, double progress, String stage) async {
    task.progress = progress; task.stage = stage; notifyListeners(); await _persistTaskToDb(task);
  }

  Future<void> _refreshControllers() async {
    try { await DashboardController.instance.loadDashboardData(); await FoodEntryController.instance.loadMeals(); } catch (_) {}
  }

  Future<void> _processTask(AnalysisTask task) async {
    task.status = AnalysisStatus.processing;
    var activeProvider = AiInferenceProvider.gemini;
    var l10n = AnalysisQueueContextHelper.currentL10n();
    final rawPrimary = task.rawImageBytes;
    try {
      if (task.imagePath.isEmpty && rawPrimary != null) {
        await _updateProgress(task, 0.20, l10n.queueCompressingImage);
        final compressed = await ImageProcessingService.instance.compressAndResizeAsync(rawPrimary);
        final compressedExtras = <Uint8List>[];
        if (task.extraFrameBytes != null && task.extraFrameBytes!.isNotEmpty) {
          for (final frame in task.extraFrameBytes!.take(2)) {
            compressedExtras.add(await ImageProcessingService.instance.compressAndResizeAsync(frame));
          }
        }
        await _updateProgress(task, 0.35, l10n.queueSavingPhoto);
        task.imagePath = await ImageProcessingService.instance.saveMealImage(compressed, mealType: task.mealType, date: task.date);
        final savedExtras = <String>[];
        for (final extra in compressedExtras) {
          savedExtras.add(await ImageProcessingService.instance.saveMealImage(extra, mealType: task.mealType, date: task.date));
        }
        task.extraImagePaths = savedExtras;
        task.extraFrameBytes = null;
        await _persistTaskToDb(task);
      }
      final config = await AnalysisProviderHelper.resolve();
      activeProvider = config.provider;
      l10n = AnalysisQueueContextHelper.l10nFor(config.language);
      final file = File(task.imagePath);
      if (!await file.exists()) throw Exception(l10n.queueImageMissingError);
      final bytes = await file.readAsBytes();
      final extras = await AnalysisQueueContextHelper.loadExtraFrames(
        extraImagePaths: task.extraImagePaths,
        inMemoryExtras: task.extraFrameBytes,
      );
      final extraBytes = extras.bytes;
      final loadedExtraPaths = extras.paths;
      if (loadedExtraPaths.length != task.extraImagePaths.length) {
        task.extraImagePaths = loadedExtraPaths;
      }
      if (config.shouldRunDecisionGate && !task.forceAnalyze && task.decisionResult == null) {
        await _updateProgress(task, 0.40, l10n.queueEvaluatingImage);
        final gate = await (decisionGateOverride ?? DecisionGateService.instance).evaluatePhoto(photoBytes: bytes, userNotes: task.userContext);
        task.decisionResult = gate;
        if (gate.shouldWarn) {
          task.status = AnalysisStatus.waitingConfirmation;
          task.stage = !gate.isFood ? l10n.queueNotFood : l10n.queueLowQuality;
          await _persistTaskToDb(task);
          notifyListeners();
          return;
        }
      }
      final analysisBytes = await AnalysisQueueContextHelper.maybeUpgradePrimaryToHighDetail(currentBytes: bytes, originalRawBytes: rawPrimary, decision: task.decisionResult);
      task.rawImageBytes = null;
      final isHighDetail = AnalysisQueueContextHelper.isHighDetailDecision(task.decisionResult);
      final effectiveUserContext = await AnalysisQueueContextHelper.appendCorrectionContext(task.userContext, language: config.language);
      await _updateProgress(task, 0.45, l10n.queueQueryingModel(config.effectiveModel));
      final visionProvider = AnalysisProviderHelper.buildProvider(config: config, factoryOverride: visionFactoryOverride);
      double? diameter = task.dishwareDiameterCm, depthCm = task.dishDepthCm;
      String? shape = task.dishShape, pantryCtx;
      try {
        if (diameter == null || depthCm == null || shape == null) {
          final defDish = await DatabaseService.instance.dishwareDao.getDefaultDishware();
          diameter ??= defDish?.diameterCm; depthCm ??= defDish?.depthCm; shape ??= defDish?.shape;
        }
        pantryCtx = await DatabaseService.instance.getRelevantPantryPromptContext(contextHint: task.userContext);
      } catch (_) {}
      final effectivePantry = (pantryCtx != null && pantryCtx.isNotEmpty) ? pantryCtx : null;

      Timer? pacingTimer;
      MealAnalysisResult analysis;
      try {
        pacingTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
          if (task.status == AnalysisStatus.processing && task.progress < 0.90) {
            task.progress = MealAnalysisPacing.nextProgress(task.progress).clamp(0.45, 0.90);
            notifyListeners();
          }
        });
        analysis = extraBytes.isNotEmpty
            ? await visionProvider.analyzeVideoFramesMeal(
                frameBytesList: [analysisBytes, ...extraBytes], userNotes: effectiveUserContext,
                dishwareDiameterCm: diameter, dishDepthCm: depthCm, dishShape: shape,
                pantryContext: effectivePantry, precomputedDecision: task.decisionResult,
                thinkingLevel: config.thinkingLevel, maxOutputTokens: config.maxOutputTokens,
                language: config.language, highDetail: isHighDetail,
              )
            : await visionProvider.analyzeMealPhoto(
                rawImageBytes: analysisBytes, userContext: effectiveUserContext,
                dishwareDiameterCm: diameter, dishDepthCm: depthCm, dishShape: shape,
                pantryContext: effectivePantry, precomputedDecision: task.decisionResult,
                thinkingLevel: config.thinkingLevel, maxOutputTokens: config.maxOutputTokens,
                language: config.language, highDetail: isHighDetail,
              );
      } finally { pacingTimer?.cancel(); }
      task.extraFrameBytes = null;

      await _updateProgress(task, 0.90, l10n.queueSavingResult);
      final ingredientsSummary = AnalysisQueueContextHelper.formatIngredientsSummary(analysis.items, l10n);
      final existingMeal = await DatabaseService.instance.getMealByImagePath(task.imagePath);
      final meal = Meal(
        id: task.resultMeal?.id ?? existingMeal?.id ?? task.id,
        name: analysis.dishName, mealType: task.mealType, date: task.date,
        imagePath: task.imagePath, extraImagePaths: loadedExtraPaths,
        calories: analysis.totalCalories, protein: analysis.totalProtein, carbs: analysis.totalCarbs, fat: analysis.totalFat,
        notes: ingredientsSummary, items: analysis.items, aiBreakdownJson: json.encode(analysis.toMap()),
      ).recalculateFromItems(analysis.items);

      await DatabaseService.instance.upsertMeal(meal);
      await FoodEntryController.instance.loadMeals();
      task.status = AnalysisStatus.completed;
      task.isPartial = analysis.isPartial;
      task.resultMeal = meal;
      await _updateProgress(task, 1.0, l10n.queueCompleted);
      await NotificationService.instance.showMealAnalysisCompleted(mealName: meal.name, calories: meal.calories);
      await _refreshControllers();
    } catch (e) {
      task.rawImageBytes = null; task.extraFrameBytes = null;
      task.status = AnalysisStatus.failed;
      task.error = AiErrorMapper.userFriendlyErrorMessage(e, providerName: activeProvider.displayName);
      await _updateProgress(task, task.progress, l10n.queueFailed);
      await NotificationService.instance.showMealAnalysisFailed(error: task.error ?? l10n.queueUnknownError);
      await _refreshControllers();
    }
  }

  AnalysisTask? _findTask(String id) =>
      _tasks.cast<AnalysisTask?>().firstWhere((t) => t != null && t.id == id, orElse: () => null);

  Future<void> confirmAndAnalyze(String taskId) async {
    final task = _findTask(taskId);
    if (task == null || task.status != AnalysisStatus.waitingConfirmation) return;
    task.forceAnalyze = true;
    task.status = AnalysisStatus.queued;
    await _updateProgress(task, 0.45, AnalysisQueueContextHelper.currentL10n().queueResuming);
    _triggerWorker();
  }

  Meal? createManualMealFromFailedTask(String taskId) {
    final task = _findTask(taskId);
    if (task == null || task.imagePath.isEmpty) return null;
    return Meal(
      id: task.id, name: AnalysisQueueContextHelper.currentL10n().queueUnclassifiedMeal, mealType: task.mealType,
      date: task.date, imagePath: task.imagePath, extraImagePaths: task.extraImagePaths, notes: task.userContext,
    );
  }

  Future<void> retryTask(String taskId) async {
    final task = _findTask(taskId);
    if (task == null) return;
    final l10n = AnalysisQueueContextHelper.currentL10n();
    if ((task.imagePath.isEmpty || !File(task.imagePath).existsSync()) && task.rawImageBytes == null) {
      task.status = AnalysisStatus.failed;
      task.error = l10n.queueRetryImageMissingError;
      notifyListeners(); await _persistTaskToDb(task); return;
    }
    task.status = AnalysisStatus.queued; task.error = null;
    await _updateProgress(task, 0.05, l10n.queueRetrying);
    _triggerWorker();
  }
  Future<void> _persistTaskToDb(AnalysisTask task) async {
    try { await (await DatabaseService.instance.database).insert('analysis_queue', task.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace); } catch (_) {}
  }
  Future<void> _deleteFromDb(String where, List<Object?> args) async {
    try { await (await DatabaseService.instance.database).delete('analysis_queue', where: where, whereArgs: args); } catch (_) {}
  }
  Future<void> dismissTask(String taskId) async {
    final task = _findTask(taskId);
    if (task != null) { task.rawImageBytes = null; task.extraFrameBytes = null; }
    _tasks.removeWhere((t) => t.id == taskId);
    notifyListeners();
    await _deleteFromDb('id = ?', [taskId]);
  }
  Future<void> clearCompleted() async { _tasks.removeWhere((t) => t.status == AnalysisStatus.completed); notifyListeners(); await _deleteFromDb('status = ?', ['completed']); }
  @visibleForTesting void addTaskForTesting(AnalysisTask task) { _tasks.add(task); notifyListeners(); }
  @visibleForTesting void clearAllTasksForTesting() { _tasks.clear(); notifyListeners(); }
}
