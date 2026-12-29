export 'package:food_tracker/core/models/analysis_task.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/domain/food_item.dart';
import 'package:food_tracker/core/domain/meal.dart';
import 'package:food_tracker/core/domain/meal_analysis_result.dart';
import 'package:food_tracker/features/food_entry/food_entry.controller.dart';
import 'package:food_tracker/core/database/daos/database_schema.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/interfaces/vision_model_provider_interface.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/models/analysis_task.dart';
import 'package:food_tracker/core/services/ai/ai_error_mapper.dart';
import 'package:food_tracker/core/services/ai/decision_gate_reason.dart';
import 'package:food_tracker/core/services/ai/decision_gate_service.dart';
import 'package:food_tracker/core/services/platform/background_analysis_service.dart';
import 'package:food_tracker/core/services/platform/notification_service.dart';
import 'package:food_tracker/features/food_entry/services/analysis_provider_helper.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_context_helper.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_persistence_helper.dart';
import 'package:food_tracker/features/food_entry/services/image_quality_analyzer.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_analysis_pacing.dart';

/// Background task orchestrator managing meal photo optimization, AI analysis, and retries.
class AnalysisQueueService extends ChangeNotifier {
  static final AnalysisQueueService instance = AnalysisQueueService._();
  AnalysisQueueService._();

  static const int maxAutoResumeBatch = 2;
  static const int maxRetainedInactiveTasks = 20;

  /// Optional hook fired after an analysis commits a meal so outer slices (e.g. dashboard) can refresh.
  FutureOr<void> Function()? onMealCommitted;

  @visibleForTesting DecisionGateService? decisionGateOverride;
  @visibleForTesting IVisionModelProvider Function({required String apiKey, required String modelName, String? masterPrompt})? visionFactoryOverride;
  @visibleForTesting DatabaseService? databaseOverride;
  @visibleForTesting BackgroundAnalysisService? backgroundOverride;
  @visibleForTesting NotificationService? notificationOverride;

  DatabaseService get _db => databaseOverride ?? resolveService<DatabaseService>(() => DatabaseService.instance);
  BackgroundAnalysisService get _bg => backgroundOverride ?? resolveService<BackgroundAnalysisService>(() => BackgroundAnalysisService.instance);
  NotificationService get _notif => notificationOverride ?? resolveService<NotificationService>(() => NotificationService.instance);

  final List<AnalysisTask> _tasks = [];
  final Map<String, CompressedTaskFrames> _compressedCache = {};
  final Map<String, Future<void>> _presaveFutures = {};
  bool _isWorkerRunning = false;
  String? _lastFgStage;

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
      final db = await _db.database;
      await DatabaseSchema.createAnalysisQueueTable(db);
      await db.delete('analysis_queue', where: 'status = ?', whereArgs: ['completed']);
      await AnalysisQueuePersistenceHelper.mergeRecoveredTasks(_tasks);
      _pruneInactive();
      notifyListeners();
      if (_tasks.any((t) => t.status == AnalysisStatus.queued)) _triggerWorker();
    } catch (e) { debugPrint('AnalysisQueueService: Error initializing queue table: $e'); }
  }

  Future<AnalysisTask> _enqueue(AnalysisTask task, {Uint8List? precompressedBytes}) async {
    if (precompressedBytes != null && precompressedBytes.isNotEmpty) {
      _compressedCache[task.id] = (primary: precompressedBytes, extras: const <Uint8List>[]);
    }
    _tasks.insert(0, task); notifyListeners();
    final presave = AnalysisQueuePersistenceHelper
        .presaveImagesIfNeeded(task, precompressedPrimary: precompressedBytes)
        .then((cached) async {
      if (!_tasks.any((t) => t.id == task.id)) return;
      if (cached != null) _compressedCache[task.id] = cached;
      await _persistTaskToDb(task);
    });
    _presaveFutures[task.id] = presave; _triggerWorker();
    try { await presave; } finally { _presaveFutures.remove(task.id); }
    return task;
  }

  Future<AnalysisTask> enqueueMealAnalysis({
    required Uint8List rawImageBytes, required String mealType, required DateTime date,
    Uint8List? precompressedBytes, String? imageDhash,
    String? userContext, double? dishwareDiameterCm, double? dishDepthCm, String? dishShape,
    List<FoodItem>? initialItems, String? currentDishName,
  }) => _enqueue(AnalysisTask(
        rawImageBytes: rawImageBytes, imageDhash: imageDhash, dishwareDiameterCm: dishwareDiameterCm,
        dishDepthCm: dishDepthCm, dishShape: dishShape, mealType: mealType, date: date, userContext: userContext,
        status: AnalysisStatus.queued, progress: 0.05, stage: AnalysisQueueContextHelper.currentL10n().queueOptimizingPhoto,
      ), precompressedBytes: precompressedBytes);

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
    final initL10n = AnalysisQueueContextHelper.currentL10n();
    _lastFgStage = initL10n.queueQueued;
    await _bg.start(title: initL10n.appTitle, text: initL10n.queueQueued);
    try {
      while (true) {
        final pending = _tasks.cast<AnalysisTask?>().lastWhere((t) => t != null && t.status == AnalysisStatus.queued, orElse: () => null);
        if (pending == null) break;
        await _processTask(pending);
      }
    } finally {
      await _bg.stop();
      _isWorkerRunning = false; _lastFgStage = null;
      if (_tasks.any((t) => t.status == AnalysisStatus.queued)) _triggerWorker();
    }
  }

  Future<void> _updateProgress(AnalysisTask task, double progress, String stage) async {
    task.progress = progress; task.stage = stage; notifyListeners(); await _persistTaskToDb(task);
    if (_isWorkerRunning && stage != _lastFgStage) {
      _lastFgStage = stage;
      unawaited(_bg.update(title: AnalysisQueueContextHelper.currentL10n().appTitle, text: stage));
    }
  }

  void _pruneInactive() {
    for (final evicted in AnalysisQueuePersistenceHelper.pruneInactiveTasks(_tasks, maxInactive: maxRetainedInactiveTasks)) {
      _compressedCache.remove(evicted.id); _presaveFutures.remove(evicted.id);
    }
  }
  Future<void> _refreshControllers() async {
    try {
      if (onMealCommitted != null) { await onMealCommitted!.call(); }
      else { await resolveService<FoodEntryController>(() => FoodEntryController.instance).loadMeals(); }
    } catch (_) {}
  }

  Future<void> _processTask(AnalysisTask task) async {
    task.status = AnalysisStatus.processing;
    var activeProvider = AiInferenceProvider.gemini;
    var l10n = AnalysisQueueContextHelper.currentL10n();
    final rawPrimary = task.rawImageBytes;
    try {
      final presave = _presaveFutures.remove(task.id);
      if (presave != null) await presave;
      final mem = _compressedCache.remove(task.id) ??
          await AnalysisQueuePersistenceHelper.compressAndSaveForProcessing(task, l10n: l10n, onProgress: _updateProgress);
      final config = await AnalysisProviderHelper.resolve();
      activeProvider = config.provider; l10n = AnalysisQueueContextHelper.l10nFor(config.language);
      final file = File(task.imagePath);
      if (mem == null && !await file.exists()) throw Exception(l10n.queueImageMissingError);
      final bytes = mem?.primary ?? await file.readAsBytes();
      final extras = (mem != null && mem.extras.length == task.extraImagePaths.length)
          ? (bytes: mem.extras, paths: task.extraImagePaths)
          : await AnalysisQueueContextHelper.loadExtraFrames(extraImagePaths: task.extraImagePaths, inMemoryExtras: task.extraFrameBytes);
      final extraBytes = extras.bytes;
      if (extras.paths.length != task.extraImagePaths.length) task.extraImagePaths = extras.paths;
      final isMetered = await _bg.isMeteredNetwork();
      final skipGate = isMetered || !config.shouldRunDecisionGate || task.forceAnalyze;
      if (!skipGate && task.decisionResult == null) {
        await _updateProgress(task, 0.40, l10n.queueEvaluatingImage);
        final gate = await (decisionGateOverride ?? resolveService<DecisionGateService>(() => DecisionGateService.instance)).evaluatePhoto(photoBytes: bytes, userNotes: task.userContext);
        task.decisionResult = gate;
        if (gate.shouldWarn) {
          task.status = AnalysisStatus.waitingConfirmation;
          task.stage = !gate.isFood ? l10n.queueNotFood : l10n.queueLowQuality;
          await _persistTaskToDb(task); notifyListeners(); return;
        }
      }
      final imageDhash = task.imageDhash ?? await ImageQualityAnalyzer.computeDHashAsync(bytes);
      if (imageDhash != null) task.imageDhash ??= imageDhash;
      final analysisBytes = await AnalysisQueueContextHelper.maybeUpgradePrimaryToHighDetail(currentBytes: bytes, originalRawBytes: rawPrimary, decision: task.decisionResult);
      task.rawImageBytes = null;
      final isHighDetail = AnalysisQueueContextHelper.isHighDetailDecision(task.decisionResult);
      final effectiveUserContext = await AnalysisQueueContextHelper.appendCorrectionContext(task.userContext, language: config.language);
      await _updateProgress(task, 0.45, l10n.queueQueryingModel(config.effectiveModel));
      final visionProvider = AnalysisProviderHelper.buildProvider(config: config, factoryOverride: visionFactoryOverride);
      final plate = await AnalysisQueueContextHelper.loadPlateAndPantryContext(dishwareDiameterCm: task.dishwareDiameterCm, dishDepthCm: task.dishDepthCm, dishShape: task.dishShape, userContext: task.userContext);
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
            ? await visionProvider.analyzeVideoFramesMeal(frameBytesList: [analysisBytes, ...extraBytes], userNotes: effectiveUserContext, dishwareDiameterCm: plate.diameter, dishDepthCm: plate.depth, dishShape: plate.shape, pantryContext: plate.pantry, precomputedDecision: task.decisionResult, skipDecisionGate: skipGate, thinkingLevel: config.thinkingLevel, maxOutputTokens: config.maxOutputTokens, language: config.language, highDetail: isHighDetail)
            : await visionProvider.analyzeMealPhoto(rawImageBytes: analysisBytes, userContext: effectiveUserContext, dishwareDiameterCm: plate.diameter, dishDepthCm: plate.depth, dishShape: plate.shape, pantryContext: plate.pantry, precomputedDecision: task.decisionResult, skipDecisionGate: skipGate, thinkingLevel: config.thinkingLevel, maxOutputTokens: config.maxOutputTokens, language: config.language, highDetail: isHighDetail);
      } finally { pacingTimer?.cancel(); }
      task.extraFrameBytes = null;
      await _updateProgress(task, 0.90, l10n.queueSavingResult);
      final existingMeal = await _db.getMealByImagePath(task.imagePath);
      final meal = Meal(
        id: task.resultMeal?.id ?? existingMeal?.id ?? task.id, name: analysis.dishName, mealType: task.mealType, date: task.date,
        imagePath: task.imagePath, imageDhash: imageDhash ?? existingMeal?.imageDhash, extraImagePaths: extras.paths,
        calories: analysis.totalCalories, protein: analysis.totalProtein, carbs: analysis.totalCarbs, fat: analysis.totalFat,
        notes: AnalysisQueueContextHelper.formatIngredientsSummary(analysis.items, l10n), items: analysis.items, aiBreakdownJson: json.encode(analysis.toMap()),
      ).recalculateFromItems(analysis.items);
      await _db.upsertMeal(meal);
      task.status = AnalysisStatus.completed; task.isPartial = analysis.isPartial;
      task.resultMeal = meal; task.error = null; task.errorCode = null;
      await _updateProgress(task, 1.0, l10n.queueCompleted); _pruneInactive();
      await _notif.showMealAnalysisCompleted(mealName: meal.name, calories: meal.calories);
      await _refreshControllers();
    } catch (e) {
      task.rawImageBytes = null; task.extraFrameBytes = null; task.status = AnalysisStatus.failed;
      task.errorCode = DecisionGateReason.classifyError(e);
      task.error = AiErrorMapper.userFriendlyErrorMessage(e, providerName: activeProvider.displayName, language: l10n.localeName);
      await _updateProgress(task, task.progress, l10n.queueFailed); _pruneInactive();
      await _notif.showMealAnalysisFailed(error: task.error ?? l10n.queueUnknownError);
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
    if (task == null || task.status != AnalysisStatus.failed) return;
    final l10n = AnalysisQueueContextHelper.currentL10n();
    if ((task.imagePath.isEmpty || !File(task.imagePath).existsSync()) && task.rawImageBytes == null) {
      task.status = AnalysisStatus.failed; task.error = l10n.queueRetryImageMissingError;
      task.errorCode = AnalysisQueuePersistenceHelper.imageMissingCode;
      notifyListeners(); await _persistTaskToDb(task); return;
    }
    task.status = AnalysisStatus.queued; task.error = null; task.errorCode = null;
    await _updateProgress(task, 0.05, l10n.queueRetrying); _triggerWorker();
  }

  /// Auto-retries up to [maxAutoResumeBatch] transient failures when returning to foreground.
  Future<void> onAppResumed() async {
    final candidates = _tasks.where(AnalysisQueuePersistenceHelper.isAutoRetryable).take(maxAutoResumeBatch).toList();
    if (candidates.isEmpty) return;
    final l10n = AnalysisQueueContextHelper.currentL10n();
    for (final task in candidates) {
      task.retryCount += 1; task.status = AnalysisStatus.queued; task.error = null;
      task.errorCode = null; task.progress = 0.05; task.stage = l10n.queueRetrying;
      await _persistTaskToDb(task);
    }
    notifyListeners(); _triggerWorker();
  }

  Future<void> _persistTaskToDb(AnalysisTask task) => AnalysisQueuePersistenceHelper.persistTask(task);

  Future<void> dismissTask(String taskId) async {
    final task = _findTask(taskId); _compressedCache.remove(taskId); _presaveFutures.remove(taskId);
    if (task != null) { task.rawImageBytes = null; task.extraFrameBytes = null; }
    _tasks.removeWhere((t) => t.id == taskId); notifyListeners();
    await AnalysisQueuePersistenceHelper.deleteWhere('id = ?', [taskId]);
    if (task != null) await AnalysisQueuePersistenceHelper.deleteUnreferencedImages(task);
  }

  Future<void> clearCompleted() async {
    _tasks.removeWhere((t) => t.status == AnalysisStatus.completed); notifyListeners();
    await AnalysisQueuePersistenceHelper.deleteWhere('status = ?', ['completed']);
  }
  @visibleForTesting void addTaskForTesting(AnalysisTask task) { _tasks.add(task); _pruneInactive(); notifyListeners(); }
  @visibleForTesting void clearAllTasksForTesting() { _tasks.clear(); _compressedCache.clear(); _presaveFutures.clear(); notifyListeners(); }
}
