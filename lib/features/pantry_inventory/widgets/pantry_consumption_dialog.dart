import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/ui/components/ve_dialog_header.dart';
import 'package:food_tracker/core/utils/number_parser.dart';
import 'package:food_tracker/features/food_entry/food_entry.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

Future<bool?> showPantryConsumptionDialog(BuildContext context, PantryItem item, {DateTime? date}) {
  return showDialog<bool>(context: context, builder: (_) => PantryConsumptionDialog(pantryItem: item, targetDate: date));
}

class PantryConsumptionDialog extends StatefulWidget {
  final PantryItem pantryItem;
  final DateTime? targetDate;

  const PantryConsumptionDialog({super.key, required this.pantryItem, this.targetDate});

  @override
  State<PantryConsumptionDialog> createState() => _PantryConsumptionDialogState();
}

class _PantryConsumptionDialogState extends State<PantryConsumptionDialog> {
  late final TextEditingController _gramsController;
  String _selectedMealType = Meal.validMealTypes[1];
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final defaultGrams = widget.pantryItem.servingSize > 0 ? widget.pantryItem.servingSize : 100.0;
    _gramsController = TextEditingController(text: defaultGrams.toStringAsFixed(0));
    _gramsController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _gramsController.dispose();
    super.dispose();
  }

  double get _currentGrams => parseLocalizedDouble(_gramsController.text) ?? 0.0;

  Future<void> _handleConfirm() async {
    final grams = _currentGrams;
    if (grams <= 0) return;

    setState(() => _isSaving = true);
    try {
      final scaledItem = widget.pantryItem.toScaledFoodItem(gramsConsumed: grams);
      final meal = Meal(
        name: widget.pantryItem.brand != null && widget.pantryItem.brand!.isNotEmpty
            ? '${widget.pantryItem.name} (${widget.pantryItem.brand})'
            : widget.pantryItem.name,
        mealType: _selectedMealType,
        date: widget.targetDate ?? DateTime.now(),
        calories: scaledItem.calories,
        protein: scaledItem.protein,
        carbs: scaledItem.carbs,
        fat: scaledItem.fat,
        fiber: scaledItem.fiber,
        sodium: scaledItem.sodium,
        sugar: scaledItem.sugar,
        items: [scaledItem],
      );

      await resolveService<FoodEntryController>(() => FoodEntryController.instance).saveMeal(meal);

      if (mounted) {
        final l10n = AppLocalizations.of(context);
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n.pantryItemLoggedSuccess(
                meal.name,
                _selectedMealType.toLocalizedMealType(context),
                meal.calories.toInt().toString(),
              ),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.errorRegisteringMeal(e.toString()))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final grams = _currentGrams;
    final scaled = widget.pantryItem.toScaledFoodItem(gramsConsumed: grams > 0 ? grams : 0.0);
    final ref = widget.pantryItem.servingSize > 0 ? widget.pantryItem.servingSize : 100.0;
    final primaryFg = AppColors.textForAccent(context, AppColors.primary);

    return VeDialogSurface(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              VeDialogHeader(
                title: l10n.pantryLogToMealTitle,
                subtitle: widget.pantryItem.brand,
                icon: Icons.restaurant_outlined,
                onClose: () => Navigator.of(context).pop(false),
              ),
              const SizedBox(height: 12),
              Text(
                widget.pantryItem.name,
                style: AppTypography.display(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary(context)),
              ),
              const SizedBox(height: 12),
              Text(l10n.targetMealLabel, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textSecondary(context))),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: Meal.validMealTypes.map((type) {
                  final isSel = _selectedMealType == type;
                  return ChoiceChip(
                    label: Text(type.toLocalizedMealType(context)),
                    selected: isSel,
                    selectedColor: AppColors.primaryFill,
                    backgroundColor: AppColors.surfaceSubtle(context),
                    showCheckmark: false,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    labelStyle: AppTypography.body(
                      fontSize: 11,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                      color: isSel ? Colors.white : AppColors.textPrimary(context),
                    ),
                    onSelected: (val) {
                      if (val) setState(() => _selectedMealType = type);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('consumption_grams_input'),
                controller: _gramsController,
                style: AppTypography.numeric(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary(context)),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: l10n.gramsToConsume,
                  suffixText: 'g',
                  helperText: l10n.referenceServingInfo(ref.toInt().toString()),
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.22)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.liveCalculatedNutrients,
                      style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.bold, color: primaryFg),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildMacroItem(l10n.calories, '${scaled.calories.round()} kcal', AppColors.primary),
                        _buildMacroItem(l10n.protein, '${scaled.protein.toStringAsFixed(1)}g', AppColors.protein),
                        _buildMacroItem(l10n.carbs, '${scaled.carbs.toStringAsFixed(1)}g', AppColors.carbs),
                        _buildMacroItem(l10n.fat, '${scaled.fat.toStringAsFixed(1)}g', AppColors.fat),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    child: Text(l10n.cancel, style: AppTypography.body(color: AppColors.textSecondary(context))),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    key: const Key('consumption_confirm_button'),
                    onPressed: (_isSaving || grams <= 0) ? null : _handleConfirm,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryFill,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: _isSaving
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(l10n.addToMealTypeAction(_selectedMealType.toLocalizedMealType(context)), style: AppTypography.body(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMacroItem(String label, String value, Color accent) {
    final fg = AppColors.textForAccent(context, accent);
    return Column(
      children: [
        Text(value, style: AppTypography.numeric(fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
        Text(label, style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context))),
      ],
    );
  }
}
