import 'dart:async';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/features/food_entry/food_entry.model.dart';
import 'package:food_tracker/features/food_entry/services/correction_memory_service.dart';
import 'package:food_tracker/features/food_entry/services/food_search_coordinator.dart';
import 'package:food_tracker/features/food_entry/services/offline_food_estimator_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_dialog_header.dart';
import 'package:food_tracker/core/utils/number_parser.dart';
import 'food_search_suggestions_list.dart';
import 'usual_portion_chip.dart';

Future<FoodItem?> showFoodItemEditorDialog(BuildContext context, {FoodItem? initialItem}) {
  return showDialog<FoodItem>(
    context: context,
    builder: (ctx) => _FoodItemEditorDialog(initialItem: initialItem),
  );
}

class _FoodItemEditorDialog extends StatefulWidget {
  final FoodItem? initialItem;
  const _FoodItemEditorDialog({this.initialItem});

  @override
  State<_FoodItemEditorDialog> createState() => _FoodItemEditorDialogState();
}

class _FoodItemEditorDialogState extends State<_FoodItemEditorDialog> {
  late final TextEditingController _nameController, _gramsController, _caloriesController;
  late final TextEditingController _proteinController, _carbsController, _fatController;
  double? _estimatedFiber, _estimatedSodium, _estimatedSugar;
  bool _hasAutoEstimated = false;
  Timer? _debounceTimer;
  List<FoodSearchSuggestion> _suggestions = [];
  FoodSearchSuggestion? _activeSuggestion;
  CorrectionMemoryEntry? _memoryEntry;
  FoodItem? _scalingBaseline;
  bool _isUpdatingControllers = false;

  @override
  void initState() {
    super.initState();
    final item = widget.initialItem;
    if (item != null && item.estimatedGrams > 0 && item.calories > 0) {
      _scalingBaseline = item;
    }
    _nameController = TextEditingController(text: item?.name ?? '');
    _gramsController = TextEditingController(text: item != null ? item.estimatedGrams.toStringAsFixed(0) : '100');
    _caloriesController = TextEditingController(text: item != null ? item.calories.toStringAsFixed(0) : '150');
    _proteinController = TextEditingController(text: item != null ? item.protein.toStringAsFixed(1) : '5.0');
    _carbsController = TextEditingController(text: item != null ? item.carbs.toStringAsFixed(1) : '20.0');
    _fatController = TextEditingController(text: item != null ? item.fat.toStringAsFixed(1) : '3.0');
    _nameController.addListener(_onNameInputChanged);
    _gramsController.addListener(_onGramsChanged);
    _caloriesController.addListener(_checkAndAutoEstimate);
    if (item != null && item.name.trim().isNotEmpty) _lookupMemory(item.name);
  }

  Future<void> _lookupMemory(String rawName) async {
    final entry = await resolveService<CorrectionMemoryService>(() => CorrectionMemoryService.instance)
        .lookupByName(rawName);
    if (!mounted) return;
    setState(() => _memoryEntry = entry);
    if (entry != null && entry.hasVerifiedDensity && widget.initialItem == null) {
      _applyVerifiedDensity(entry);
    }
  }

  void _writeScaledValues({required double cal, required double prot, required double carbs, required double fat, required double fiber, required double sodium, required double sugar}) {
    _isUpdatingControllers = true;
    _caloriesController.text = cal.toStringAsFixed(0);
    _proteinController.text = prot.toStringAsFixed(1);
    _carbsController.text = carbs.toStringAsFixed(1);
    _fatController.text = fat.toStringAsFixed(1);
    _estimatedFiber = fiber;
    _estimatedSodium = sodium;
    _estimatedSugar = sugar;
    _isUpdatingControllers = false;
  }

  void _applyVerifiedDensity(CorrectionMemoryEntry entry) {
    final grams = parseLocalizedDouble(_gramsController.text) ?? 100.0;
    if (grams <= 0) return;
    final r = grams / 100.0;
    _writeScaledValues(
      cal: entry.kcalPer100g! * r, prot: (entry.proteinPer100g ?? 0.0) * r,
      carbs: (entry.carbsPer100g ?? 0.0) * r, fat: (entry.fatPer100g ?? 0.0) * r,
      fiber: (entry.fiberPer100g ?? 0.0) * r, sodium: (entry.sodiumPer100g ?? 0.0) * r,
      sugar: (entry.sugarPer100g ?? 0.0) * r,
    );
  }

  void _applyHabitualGrams() {
    final g = _memoryEntry?.avgGrams;
    if (g != null && g > 0) _gramsController.text = g.round().toString();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _nameController.removeListener(_onNameInputChanged);
    _gramsController.removeListener(_onGramsChanged);
    _caloriesController.removeListener(_checkAndAutoEstimate);
    for (final c in [_nameController, _gramsController, _caloriesController, _proteinController, _carbsController, _fatController]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onGramsChanged() {
    if (_isUpdatingControllers) return;
    final grams = parseLocalizedDouble(_gramsController.text) ?? 0.0;
    if (grams > 0 && _activeSuggestion != null) {
      final s = _activeSuggestion!;
      final r = grams / 100.0;
      _writeScaledValues(cal: s.caloriesPer100g * r, prot: s.proteinPer100g * r, carbs: s.carbsPer100g * r, fat: s.fatPer100g * r, fiber: s.fiberPer100g * r, sodium: s.sodiumPer100g * r, sugar: s.sugarPer100g * r);
      if (mounted) setState(() {});
      return;
    }
    if (grams > 0 && _scalingBaseline != null) {
      final sc = FoodNutritionCalculator.scaleItemPortion(_scalingBaseline!, grams);
      _writeScaledValues(cal: sc.calories, prot: sc.protein, carbs: sc.carbs, fat: sc.fat, fiber: sc.fiber, sodium: sc.sodium, sugar: sc.sugar);
      if (mounted) setState(() {});
      return;
    }
    _checkAndAutoEstimate();
  }

  void _onNameInputChanged() {
    if (_isUpdatingControllers) return;
    _checkAndAutoEstimate();
    final query = _nameController.text.trim();
    _debounceTimer?.cancel();
    if (query.length < 2) {
      if (_suggestions.isNotEmpty || _memoryEntry != null) {
        setState(() {
          _suggestions = [];
          _memoryEntry = null;
        });
      }
      return;
    }
    _debounceTimer = Timer(const Duration(milliseconds: 350), () async {
      final results = await resolveService<FoodSearchCoordinator>(() => FoodSearchCoordinator.instance)
          .search(query);
      if (mounted) setState(() => _suggestions = results);
      await _lookupMemory(query);
    });
  }

  void _applySuggestion(FoodSearchSuggestion s) {
    _activeSuggestion = s;
    final r = (parseLocalizedDouble(_gramsController.text) ?? 100.0) / 100.0;
    _nameController.text = s.brand != null && s.brand!.isNotEmpty ? '${s.name} (${s.brand})' : s.name;
    _writeScaledValues(
      cal: s.caloriesPer100g * r, prot: s.proteinPer100g * r, carbs: s.carbsPer100g * r,
      fat: s.fatPer100g * r, fiber: s.fiberPer100g * r, sodium: s.sodiumPer100g * r, sugar: s.sugarPer100g * r,
    );
    setState(() { _suggestions = []; _hasAutoEstimated = true; });
  }

  void _checkAndAutoEstimate() {
    final query = _nameController.text.trim();
    final grams = parseLocalizedDouble(_gramsController.text) ?? 0.0;
    if (query.isEmpty || grams <= 0) return;
    final cal = parseLocalizedDouble(_caloriesController.text) ?? 0.0;
    final prot = parseLocalizedDouble(_proteinController.text) ?? 0.0;
    final carbs = parseLocalizedDouble(_carbsController.text) ?? 0.0;
    final fat = parseLocalizedDouble(_fatController.text) ?? 0.0;
    if (cal == 0.0 || (prot == 0.0 && carbs == 0.0 && fat == 0.0)) {
      final est = resolveService<OfflineFoodEstimatorService>(() => OfflineFoodEstimatorService.instance)
          .estimateNutrients(query: query, grams: grams);
      if (est != null) {
        _hasAutoEstimated = true;
        _writeScaledValues(cal: est.calories, prot: est.protein, carbs: est.carbs, fat: est.fat, fiber: est.fiber, sodium: est.sodium, sugar: est.sugar);
        if (mounted) setState(() {});
      }
    }
  }

  void _onSave() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    final grams = parseLocalizedDouble(_gramsController.text) ?? 0.0;
    final cal = parseLocalizedDouble(_caloriesController.text) ?? 0.0;
    final prot = parseLocalizedDouble(_proteinController.text) ?? 0.0;
    final carbs = parseLocalizedDouble(_carbsController.text) ?? 0.0;
    final fat = parseLocalizedDouble(_fatController.text) ?? 0.0;

    final result = FoodItem(
      id: widget.initialItem?.id,
      name: name,
      estimatedGrams: grams,
      calories: cal,
      protein: prot,
      carbs: carbs,
      fat: fat,
      fiber: _estimatedFiber ?? widget.initialItem?.fiber ?? 0.0,
      sodium: _estimatedSodium ?? widget.initialItem?.sodium ?? 0.0,
      sugar: _estimatedSugar ?? widget.initialItem?.sugar ?? 0.0,
      visualJustification: widget.initialItem?.visualJustification,
    );
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isEditing = widget.initialItem != null;
    final numStyle = AppTypography.numeric(fontSize: 14, color: AppColors.textPrimary(context));
    return VeDialogSurface(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VeDialogHeader(title: isEditing ? l10n.editIngredientTitle : l10n.addIngredientTitle, icon: Icons.restaurant_outlined),
            const SizedBox(height: 12),
            TextField(
              controller: _nameController,
              style: AppTypography.body(fontSize: 14, color: AppColors.textPrimary(context)),
              decoration: InputDecoration(
                labelText: l10n.foodNameLabel,
                labelStyle: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondary(context)),
                suffixIcon: Icon(Icons.search, size: 18, color: AppColors.textForAccent(context, AppColors.primary)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
            ),
            FoodSearchSuggestionsList(suggestions: _suggestions, onSelect: _applySuggestion),
            if (_memoryEntry != null && ((parseLocalizedDouble(_gramsController.text) ?? 0) - _memoryEntry!.avgGrams).abs() >= 1)
              UsualPortionChip(habitualGrams: _memoryEntry!.avgGrams, onApply: _applyHabitualGrams),
            if (_hasAutoEstimated && _suggestions.isEmpty) ...[
              const SizedBox(height: 4),
              Align(alignment: Alignment.centerLeft, child: Text(l10n.nutritionalSuggestionApplied, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textForAccent(context, AppColors.success)))),
            ],
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(controller: _gramsController, keyboardType: const TextInputType.numberWithOptions(decimal: true), style: numStyle, decoration: InputDecoration(labelText: l10n.gramsLabel, suffixText: 'g', contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12)))),
              const SizedBox(width: 12),
              Expanded(child: TextField(controller: _caloriesController, keyboardType: const TextInputType.numberWithOptions(decimal: true), style: numStyle, decoration: InputDecoration(labelText: l10n.calories, suffixText: 'kcal', contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12)))),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _buildMacroField(l10n.protein, _proteinController, AppColors.protein)),
              const SizedBox(width: 12),
              Expanded(child: _buildMacroField(l10n.fat, _fatController, AppColors.fat)),
            ]),
            const SizedBox(height: 12),
            _buildMacroField(l10n.carbs, _carbsController, AppColors.carbs),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(style: TextButton.styleFrom(minimumSize: const Size(0, 48)), onPressed: () => Navigator.of(context).pop(), child: Text(l10n.cancel, style: AppTypography.body(color: AppColors.textSecondary(context)))),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _onSave,
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryFill, foregroundColor: Colors.white, elevation: 0, minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                child: Text(l10n.save, style: AppTypography.body(fontWeight: FontWeight.w700)),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _buildMacroField(String label, TextEditingController ctrl, Color color) {
    final labelColor = AppColors.textForAccent(context, color);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w600, color: labelColor))),
      ]),
      const SizedBox(height: 6),
      TextField(
        controller: ctrl, keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: AppTypography.numeric(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary(context)),
        decoration: InputDecoration(suffixText: 'g', suffixStyle: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textMuted(context)), contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
      ),
    ]);
  }
}
