import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/features/dashboard/widgets/quick_log_chips_strip.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_dialog_header.dart';
import 'package:food_tracker/core/utils/number_parser.dart';

Future<Meal?> showQuickMealDialog(BuildContext context, {DateTime? date}) {
  return showDialog<Meal>(
    context: context,
    builder: (ctx) => _QuickMealDialog(date: date ?? DateTime.now()),
  );
}

class _QuickMealDialog extends StatefulWidget {
  final DateTime date;
  const _QuickMealDialog({required this.date});

  @override
  State<_QuickMealDialog> createState() => _QuickMealDialogState();
}

class _QuickMealDialogState extends State<_QuickMealDialog> {
  final _nameController = TextEditingController();
  final _caloriesController = TextEditingController(text: '300');
  final _proteinController = TextEditingController();
  final _carbsController = TextEditingController();
  final _fatController = TextEditingController();
  String _mealType = 'Snack';

  Timer? _debounceTimer;
  List<FoodSearchSuggestion> _suggestions = [];
  QuickLogSuggestions _quickLogSuggestions = const QuickLogSuggestions();
  String? _calError;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onNameChanged);
    _loadQuickLogSuggestions();
  }

  Future<void> _loadQuickLogSuggestions() async {
    final loaded = await resolveService<QuickLogSuggestionsService>(() => QuickLogSuggestionsService.instance).load();
    if (mounted && !loaded.isEmpty) {
      setState(() => _quickLogSuggestions = loaded);
    }
  }

  void _applyTemplate(MealTemplate t) {
    _nameController.text = t.name;
    _caloriesController.text = t.calories.toStringAsFixed(0);
    _proteinController.text = t.protein.toStringAsFixed(1);
    _carbsController.text = t.carbs.toStringAsFixed(1);
    _fatController.text = t.fat.toStringAsFixed(1);
    setState(() {
      _mealType = Meal.validMealTypes.contains(t.mealType) ? t.mealType : _mealType;
      _suggestions = [];
    });
  }

  void _applyFrequent(FrequentMealSummary f) {
    _nameController.text = f.name;
    _caloriesController.text = f.calories.toStringAsFixed(0);
    _proteinController.text = f.protein.toStringAsFixed(1);
    _carbsController.text = f.carbs.toStringAsFixed(1);
    _fatController.text = f.fat.toStringAsFixed(1);
    setState(() {
      _mealType = Meal.validMealTypes.contains(f.mealType) ? f.mealType : _mealType;
      _suggestions = [];
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _nameController.removeListener(_onNameChanged);
    _nameController.dispose();
    _caloriesController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    super.dispose();
  }

  void _onNameChanged() {
    final query = _nameController.text.trim();
    _debounceTimer?.cancel();
    if (query.length < 2) {
      if (_suggestions.isNotEmpty) setState(() => _suggestions = []);
      return;
    }
    _debounceTimer = Timer(const Duration(milliseconds: 350), () async {
      final results = await resolveService<FoodSearchCoordinator>(() => FoodSearchCoordinator.instance).search(query);
      if (mounted) setState(() => _suggestions = results);
    });
  }

  void _applySuggestion(FoodSearchSuggestion s) {
    _nameController.text = s.brand != null && s.brand!.isNotEmpty ? '${s.name} (${s.brand})' : s.name;
    _caloriesController.text = s.caloriesPer100g.toStringAsFixed(0);
    _proteinController.text = s.proteinPer100g.toStringAsFixed(1);
    _carbsController.text = s.carbsPer100g.toStringAsFixed(1);
    _fatController.text = s.fatPer100g.toStringAsFixed(1);
    setState(() => _suggestions = []);
  }

  void _submit() {
    final l10n = AppLocalizations.of(context);
    final name = _nameController.text.trim().isEmpty ? l10n.quickMealDefaultName : _nameController.text.trim();
    final cal = parseLocalizedDouble(_caloriesController.text) ?? 0.0;
    if (cal <= 0) {
      setState(() => _calError = l10n.caloriesPositiveError);
      return;
    }

    final protein = parseLocalizedDouble(_proteinController.text) ?? 0.0;
    final carbs = parseLocalizedDouble(_carbsController.text) ?? 0.0;
    final fat = parseLocalizedDouble(_fatController.text) ?? 0.0;

    final meal = Meal(
      name: name,
      mealType: _mealType,
      date: widget.date,
      calories: cal,
      protein: protein,
      carbs: carbs,
      fat: fat,
      notes: l10n.quickMealNotesDefault,
    );
    Navigator.of(context).pop(meal);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final numStyle = AppTypography.numeric(fontSize: 14, color: AppColors.textPrimary(context));
    final primaryText = AppColors.textForAccent(context, AppColors.primary);
    return VeDialogSurface(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VeDialogHeader(title: l10n.quickMealTitle, icon: Icons.bolt, iconColor: AppColors.carbsAmber),
            const SizedBox(height: 12),
            QuickLogChipsStrip(suggestions: _quickLogSuggestions, onSelectTemplate: _applyTemplate, onSelectFrequent: _applyFrequent),
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: l10n.quickMealDescriptionLabel,
                hintText: l10n.foodItemExamples,
                suffixIcon: Icon(Icons.search, size: 18, color: primaryText),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
            ),
            if (_suggestions.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 4, bottom: 6),
                constraints: const BoxConstraints(maxHeight: 120),
                decoration: BoxDecoration(color: AppColors.surface(context), borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.border(context))),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _suggestions.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: AppColors.border(context)),
                  itemBuilder: (ctx, i) {
                    final s = _suggestions[i];
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                      title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600)),
                      subtitle: Text('${s.caloriesPer100g.toInt()} kcal (100g)', style: AppTypography.numeric(fontSize: 11, color: AppColors.textMuted(context))),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
                        child: Text(s.sourceBadgeLabel, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.bold, color: primaryText)),
                      ),
                      onTap: () => _applySuggestion(s),
                    );
                  },
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _caloriesController,
              style: numStyle,
              onChanged: (_) { if (_calError != null) setState(() => _calError = null); },
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l10n.estimatedCaloriesLabel, errorText: _calError),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (_, constraints) {
                final pField = TextField(controller: _proteinController, style: numStyle, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: l10n.proteinGramsLabel, hintText: '0'));
                final cField = TextField(controller: _carbsController, style: numStyle, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: l10n.carbsGramsLabel, hintText: '0'));
                final fField = TextField(controller: _fatController, style: numStyle, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: l10n.fatGramsLabel, hintText: '0'));
                if (constraints.maxWidth < 340) {
                  return Column(children: [
                    Row(children: [Expanded(child: pField), const SizedBox(width: 8), Expanded(child: cField)]),
                    const SizedBox(height: 10),
                    fField,
                  ]);
                }
                return Row(children: [Expanded(child: pField), const SizedBox(width: 8), Expanded(child: cField), const SizedBox(width: 8), Expanded(child: fField)]);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _mealType,
              menuMaxHeight: 280,
              decoration: InputDecoration(labelText: l10n.mealTypeFieldLabel),
              items: Meal.validMealTypes.map((t) => DropdownMenuItem(value: t, child: Text(t.toLocalizedMealType(context)))).toList(),
              onChanged: (val) { if (val != null) setState(() => _mealType = val); },
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(style: TextButton.styleFrom(minimumSize: const Size(0, 48)), onPressed: () => Navigator.of(context).pop(), child: Text(l10n.cancel, style: AppTypography.body(color: AppColors.textSecondary(context)))),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _submit,
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryFill, foregroundColor: Colors.white, elevation: 0, minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: Text(l10n.addAction, style: AppTypography.body(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
