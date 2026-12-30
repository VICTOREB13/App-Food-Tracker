import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/features/food_entry/services/correction_memory_service.dart';
import 'package:food_tracker/features/food_entry/services/image_processing_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';
import 'package:food_tracker/core/ui/components/confirmation_dialog.dart';
import 'package:food_tracker/core/ui/components/ve_app_bar.dart';
import 'package:food_tracker/features/food_entry/widgets/food_item_editor_dialog.dart';
import 'package:food_tracker/features/food_entry/widgets/food_items_list_card.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_ai_reanalyze_button.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_analysis_pacing.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_detail_actions.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_form_fields.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_image_card.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_image_picker.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_macro_chips_row.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_micronutrient_chips_row.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_nutrition_notice_banner.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_reasoning_section.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_sticky_action_dock.dart';
import 'food_entry.controller.dart';
import 'food_entry.model.dart';

class MealDetailView extends StatefulWidget {
  final Meal? initialMeal;
  final String? defaultMealType;
  const MealDetailView({super.key, this.initialMeal, this.defaultMealType});
  @override
  State<MealDetailView> createState() => _MealDetailViewState();
}

class _MealDetailViewState extends State<MealDetailView> {
  late final TextEditingController _nameController, _notesController;
  late String _mealType;
  late DateTime _date;
  String? _imagePath, _aiBreakdownJson, _modelUsed, _thinkingLevel, _reasoning, _decisionGateReason;
  int? _confidencePercentage, _calorieErrorMargin;
  bool _isPartial = false, _isFallback = false, _decisionGateFailOpen = false, _isSaving = false, _isReanalyzing = false;
  List<FoodItem> _items = [];
  List<String> _extraImagePaths = [];
  double _calories = 0.0, _protein = 0.0, _carbs = 0.0, _fat = 0.0, _fiber = 0.0, _sodium = 0.0, _sugar = 0.0;
  String? _analysisStage, _initialName, _initialNotes, _initialMealType, _initialImagePath;
  int _initialItemCount = 0;
  bool _allowPop = false;
  final ValueNotifier<double> _analysisProgressNotifier = ValueNotifier<double>(MealAnalysisPacing.initialProgress);
  Timer? _progressTimer, _completionTimer;
  Completer<void>? _completionCompleter;

  @override
  void initState() {
    super.initState();
    final meal = widget.initialMeal;
    _date = meal?.date ?? resolveService<FoodEntryController>(() => FoodEntryController.instance).selectedDate;
    _mealType = meal?.mealType ?? widget.defaultMealType ?? ImageProcessingService.inferMealTypeByTime(_date);
    _nameController = TextEditingController(text: meal?.name ?? '');
    _notesController = TextEditingController(text: meal?.notes ?? '');
    _imagePath = meal?.imagePath;
    _initialName = _nameController.text; _initialNotes = _notesController.text;
    _initialMealType = _mealType; _initialImagePath = _imagePath; _initialItemCount = meal?.items.length ?? 0;
    if (meal != null) {
      _items = List.from(meal.items); _extraImagePaths = List.from(meal.extraImagePaths);
      _calories = meal.calories; _protein = meal.protein; _carbs = meal.carbs; _fat = meal.fat;
      _fiber = meal.fiber; _sodium = meal.sodium; _sugar = meal.sugar;
      _confidencePercentage = meal.confidencePercentage; _calorieErrorMargin = meal.calorieErrorMargin;
      _aiBreakdownJson = meal.aiBreakdownJson; _isPartial = meal.isPartial;
      final t = meal.telemetry;
      _modelUsed = t.modelUsed; _isFallback = t.isFallback; _thinkingLevel = t.thinkingLevel;
      _reasoning = t.reasoning; _decisionGateFailOpen = t.decisionGateFailOpen; _decisionGateReason = t.decisionGateReason;
    }
  }

  @override
  void dispose() {
    _progressTimer?.cancel(); _completionTimer?.cancel();
    if (_completionCompleter != null && !_completionCompleter!.isCompleted) _completionCompleter!.complete();
    _analysisProgressNotifier.dispose(); _nameController.dispose(); _notesController.dispose();
    super.dispose();
  }

  void _recalculateTotals() {
    final t = FoodNutritionCalculator.calculateNutrientTotals(_items);
    setState(() { _calories = t['calories']!; _protein = t['protein']!; _carbs = t['carbs']!; _fat = t['fat']!; _fiber = t['fiber']!; _sodium = t['sodium']!; _sugar = t['sugar']!; });
  }

  void _startAnalysisProgress() {
    _progressTimer?.cancel(); _analysisStage = null; _analysisProgressNotifier.value = MealAnalysisPacing.initialProgress;
    _progressTimer = Timer.periodic(const Duration(milliseconds: 500), (t) {
      if (!mounted || !_isReanalyzing) { t.cancel(); return; }
      _analysisProgressNotifier.value = MealAnalysisPacing.nextProgress(_analysisProgressNotifier.value);
    });
  }

  Future<void> _pickImage() async {
    final savedPath = await pickAndSaveMealImage(
      context: context, mealType: _mealType, date: _date,
      mealId: widget.initialMeal?.id, currentPath: _imagePath,
    );
    if (savedPath != null && mounted) {
      setState(() => _imagePath = savedPath);
      final storage = resolveService<SecureStorageService>(() => SecureStorageService.instance);
      final provider = await storage.getAiInferenceProvider();
      final apiKey = await storage.getApiKeyForProvider(provider);
      if (apiKey != null && apiKey.trim().isNotEmpty && mounted) await _reanalyzeWithAi();
    }
  }

  Future<void> _reanalyzeWithAi({bool highDetail = false}) async {
    if (_isSaving || _imagePath == null) return;
    setState(() => _isReanalyzing = true);
    _startAnalysisProgress();
    try {
      final analysis = await reanalyzeMealWithAi(
        context: context, imagePath: _imagePath, extraImagePaths: _extraImagePaths,
        currentDishName: _nameController.text.trim(),
        currentNotes: _notesController.text.trim(), currentItems: _items,
        highDetail: highDetail,
      );
      if (analysis != null && mounted) {
        _progressTimer?.cancel();
        final l10n = AppLocalizations.of(context);
        _analysisStage = l10n.analysisStageComplete;
        _analysisProgressNotifier.value = 1.0;
        _completionTimer?.cancel();
        final completer = Completer<void>(); _completionCompleter = completer;
        _completionTimer = Timer(const Duration(milliseconds: 350), () { if (!completer.isCompleted) completer.complete(); });
        await completer.future;
        if (!mounted) return;
        setState(() {
          if (_nameController.text.trim().isEmpty && analysis.dishName.isNotEmpty) {
            _nameController.text = analysis.dishName;
          }
          if (_notesController.text.trim().isEmpty && analysis.items.isNotEmpty) {
            final summary = analysis.items.map((e) => '${e.name} (${e.estimatedGrams.toStringAsFixed(0)}g)').join(', ');
            _notesController.text = '${l10n.ingredients}: $summary';
          }
          _items = List.from(analysis.items);
          _calories = analysis.totalCalories; _protein = analysis.totalProtein;
          _carbs = analysis.totalCarbs; _fat = analysis.totalFat;
          _confidencePercentage = analysis.confidencePercentage;
          _calorieErrorMargin = analysis.calorieErrorMargin;
          _aiBreakdownJson = json.encode(analysis.toMap());
          _isPartial = analysis.isPartial;
          _modelUsed = analysis.modelUsed; _isFallback = analysis.isFallback; _thinkingLevel = analysis.thinkingLevel;
          _reasoning = analysis.reasoning; _decisionGateFailOpen = analysis.decisionGateFailOpen;
          _decisionGateReason = analysis.decisionGateReason;
        });
        if (_items.isNotEmpty) _recalculateTotals();
      }
    } finally {
      _progressTimer?.cancel();
      if (mounted) {
        _analysisProgressNotifier.value = MealAnalysisPacing.initialProgress;
        setState(() { _isReanalyzing = false; _analysisStage = null; });
      }
    }
  }

  Future<void> _saveMeal() async {
    if (_isSaving || _isReanalyzing) return;
    final notes = _notesController.text.trim();
    setState(() => _isSaving = true);
    final saved = await saveMealEntry(
      context: context, initialMeal: widget.initialMeal,
      name: _nameController.text.trim(), mealType: _mealType, date: _date,
      imagePath: _imagePath, extraImagePaths: _extraImagePaths,
      calories: _calories, protein: _protein, carbs: _carbs, fat: _fat,
      fiber: _fiber, sodium: _sodium, sugar: _sugar,
      notes: notes.isNotEmpty ? notes : null, items: _items, aiBreakdownJson: _aiBreakdownJson,
    );
    if (mounted) setState(() => _isSaving = false);
    if (saved) unawaited(_flushPendingCorrections());
    if (saved && mounted) { setState(() => _allowPop = true); Navigator.of(context).pop(); }
  }

  Future<void> _deleteMeal() async {
    final meal = widget.initialMeal;
    if (meal != null && await confirmAndDeleteMeal(context, meal) && mounted) {
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
    }
  }

  bool get _isDirty =>
      _nameController.text != _initialName || _notesController.text != _initialNotes ||
      _mealType != _initialMealType || _imagePath != _initialImagePath ||
      _items.length != _initialItemCount || _pendingCorrections.isNotEmpty;

  Future<void> _confirmAndPop() async {
    if (!_isDirty) {
      if (mounted) { setState(() => _allowPop = true); Navigator.of(context).pop(); }
      return;
    }
    final l10n = AppLocalizations.of(context);
    final discard = await showVeConfirmationDialog(
      context, title: l10n.unsavedChangesTitle, message: l10n.unsavedChangesMessage,
      confirmLabel: l10n.discardAction, isDestructive: true,
    );
    if (discard == true && mounted) { setState(() => _allowPop = true); Navigator.of(context).pop(); }
  }

  Future<void> _addItem() async {
    final newItem = await showFoodItemEditorDialog(context);
    if (newItem != null) {
      setState(() => _items.add(newItem));
      _recalculateTotals();
    }
  }

  final Map<String, ({String name, double original, double updated})> _pendingCorrections = {};

  Future<void> _editItem(FoodItem item) async {
    final edited = await showFoodItemEditorDialog(context, initialItem: item);
    if (edited != null) {
      final idx = _items.indexWhere((e) => e.id == item.id);
      if (idx != -1) {
        final original = _items[idx];
        final prior = _pendingCorrections[item.id];
        setState(() => _items[idx] = edited);
        _recalculateTotals();
        _pendingCorrections[item.id] = (
          name: edited.name,
          original: prior?.original ?? original.estimatedGrams,
          updated: edited.estimatedGrams,
        );
      }
    }
  }

  Future<void> _flushPendingCorrections() async {
    final pending = _pendingCorrections.values.toList(); _pendingCorrections.clear();
    final memory = resolveService<CorrectionMemoryService>(() => CorrectionMemoryService.instance);
    for (final c in pending) { try { await memory.recordCorrection(c.name, c.original, c.updated); } catch (_) {} }
  }

  void _deleteItem(FoodItem item) { setState(() => _items.removeWhere((e) => e.id == item.id)); _recalculateTotals(); }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isEditing = widget.initialMeal != null;

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) { if (!didPop && !_isSaving) _confirmAndPop(); },
      child: Scaffold(
      appBar: VeAppBar(title: isEditing ? l10n.mealDetails : l10n.newMeal),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          ValueListenableBuilder<double>(
            valueListenable: _analysisProgressNotifier,
            builder: (context, progress, _) => MealImageCard(
              imagePath: _imagePath, extraImagePaths: _extraImagePaths, dishName: _nameController.text,
              onPickImage: _pickImage, isAnalyzing: _isReanalyzing,
              analysisStage: _isReanalyzing ? (_analysisStage ?? MealAnalysisPacing.getStageMessage(progress, l10n)) : null,
              analysisProgress: _isReanalyzing ? progress : null,
            ),
          ),
          if (_imagePath != null)
            Padding(padding: const EdgeInsets.only(top: 10), child: MealAiReanalyzeButton(isReanalyzing: _isReanalyzing, onPressed: () => _reanalyzeWithAi(), onHighDetailPressed: () => _reanalyzeWithAi(highDetail: true))),
          const SizedBox(height: 16),
          MealMacroChipsRow(calories: _calories, protein: _protein, carbs: _carbs, fat: _fat),
          const SizedBox(height: 8),
          MealReasoningSection(
            items: _items, confidencePercentage: _confidencePercentage, calorieErrorMargin: _calorieErrorMargin,
            isPartial: _isPartial, modelUsed: _modelUsed, isFallback: _isFallback, thinkingLevel: _thinkingLevel,
            reasoning: _reasoning, decisionGateFailOpen: _decisionGateFailOpen, decisionGateReason: _decisionGateReason,
          ),
          if (_calories >= 900 || _fat >= 45)
            Padding(padding: const EdgeInsets.only(top: 10), child: MealNutritionNoticeBanner(calories: _calories, fat: _fat)),
          if (_fiber > 0 || _sodium > 0 || _sugar > 0)
            Padding(padding: const EdgeInsets.only(top: 8), child: MealMicronutrientChipsRow(fiber: _fiber, sodium: _sodium, sugar: _sugar)),
          const SizedBox(height: 16),
          MealFormFields(
            nameController: _nameController, notesController: _notesController, mealType: _mealType,
            onMealTypeChanged: (val) { if (val != null && val != _mealType) setState(() => _mealType = val); },
          ),
          const SizedBox(height: 16),
          FoodItemsListCard(items: _items, onAddItem: _addItem, onEditItem: _editItem, onDeleteItem: _deleteItem),
          const SizedBox(height: 24),
        ],
      ),
      bottomNavigationBar: MealStickyActionDock(isSaving: _isSaving || _isReanalyzing, isEditing: isEditing, onSave: _saveMeal, onDelete: isEditing ? _deleteMeal : null, onCancel: _confirmAndPop),
    ),
    );
  }
}
