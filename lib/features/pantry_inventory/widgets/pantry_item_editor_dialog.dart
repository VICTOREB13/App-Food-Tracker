import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/ui/components/ve_dialog_header.dart';
import 'package:food_tracker/core/utils/number_parser.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

Future<PantryItem?> showPantryItemEditorDialog(BuildContext context, {PantryItem? item}) {
  return showDialog<PantryItem>(
    context: context,
    builder: (_) => PantryItemEditorDialog(initialItem: item),
  );
}

class PantryItemEditorDialog extends StatefulWidget {
  final PantryItem? initialItem;

  const PantryItemEditorDialog({super.key, this.initialItem});

  @override
  State<PantryItemEditorDialog> createState() => _PantryItemEditorDialogState();
}

class _PantryItemEditorDialogState extends State<PantryItemEditorDialog> {
  late final TextEditingController _nameCtrl, _brandCtrl, _servingSizeCtrl;
  late final TextEditingController _packageWeightCtrl, _calCtrl, _protCtrl, _carbsCtrl, _fatCtrl;
  String? _nameError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final item = widget.initialItem;
    _nameCtrl = TextEditingController(text: item?.name ?? '');
    _brandCtrl = TextEditingController(text: item?.brand ?? '');
    _servingSizeCtrl = TextEditingController(text: item != null ? item.servingSize.toStringAsFixed(0) : '100');
    _packageWeightCtrl = TextEditingController(text: item?.packageWeight != null ? item!.packageWeight!.toStringAsFixed(0) : '');
    _calCtrl = TextEditingController(text: item != null ? item.calories.toStringAsFixed(0) : '100');
    _protCtrl = TextEditingController(text: item != null ? item.protein.toStringAsFixed(1) : '5.0');
    _carbsCtrl = TextEditingController(text: item != null ? item.carbs.toStringAsFixed(1) : '15.0');
    _fatCtrl = TextEditingController(text: item != null ? item.fat.toStringAsFixed(1) : '2.0');
  }

  @override
  void dispose() {
    for (final c in [_nameCtrl, _brandCtrl, _servingSizeCtrl, _packageWeightCtrl, _calCtrl, _protCtrl, _carbsCtrl, _fatCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = AppLocalizations.of(context).pantryNameRequiredError);
      return;
    }
    setState(() {
      _nameError = null;
      _isSaving = true;
    });

    final serving = parseLocalizedDouble(_servingSizeCtrl.text) ?? 100.0;
    final package = parseLocalizedDouble(_packageWeightCtrl.text);
    final cal = parseLocalizedDouble(_calCtrl.text) ?? 0.0;
    final prot = parseLocalizedDouble(_protCtrl.text) ?? 0.0;
    final carbs = parseLocalizedDouble(_carbsCtrl.text) ?? 0.0;
    final fat = parseLocalizedDouble(_fatCtrl.text) ?? 0.0;

    final existing = widget.initialItem;
    final newItem = PantryItem(
      id: existing?.id,
      name: name,
      brand: _brandCtrl.text.trim().isNotEmpty ? _brandCtrl.text.trim() : null,
      category: existing?.category,
      servingSize: serving > 0 ? serving : 100.0,
      servingUnit: existing?.servingUnit ?? 'g',
      packageWeight: package != null && package > 0 ? package : null,
      calories: cal,
      protein: prot,
      carbs: carbs,
      fat: fat,
      fiber: existing?.fiber ?? 0.0,
      sodium: existing?.sodium ?? 0.0,
      sugar: existing?.sugar ?? 0.0,
      barcode: existing?.barcode,
      nutritionLabelImagePath: existing?.nutritionLabelImagePath,
      isVerifiedByUser: existing?.isVerifiedByUser ?? false,
      matchKeywords: existing?.matchKeywords,
      isFavorite: existing?.isFavorite ?? false,
      expirationDate: existing?.expirationDate,
      stockQuantity: existing?.stockQuantity,
    );

    try {
      final dao = resolveService<DatabaseService>(() => DatabaseService.instance).pantryDao;
      if (widget.initialItem == null) {
        await dao.insertPantryItem(newItem);
      } else {
        await dao.updatePantryItem(newItem);
      }
      if (mounted) Navigator.of(context).pop(newItem);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isEditing = widget.initialItem != null;
    final numStyle = AppTypography.numeric(fontSize: 14, color: AppColors.textPrimary(context));

    return VeDialogSurface(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              VeDialogHeader(
                title: isEditing ? l10n.editProductTitle : l10n.addProductToPantryTitle,
                icon: Icons.kitchen_outlined,
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('pantry_name_input'),
                controller: _nameCtrl,
                onChanged: (_) {
                  if (_nameError != null) setState(() => _nameError = null);
                },
                decoration: InputDecoration(
                  labelText: l10n.productNameRequired,
                  errorText: _nameError,
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('pantry_brand_input'),
                controller: _brandCtrl,
                decoration: InputDecoration(labelText: l10n.brandOptionalLabel, isDense: true),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('pantry_serving_input'),
                      controller: _servingSizeCtrl,
                      style: numStyle,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: l10n.servingGramsLabel, isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('pantry_package_input'),
                      controller: _packageWeightCtrl,
                      style: numStyle,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: l10n.packageGramsLabel, isDense: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                l10n.nutrientsPerReferenceServing,
                style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context)),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('pantry_cal_input'),
                      controller: _calCtrl,
                      style: numStyle,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: l10n.calories, suffixText: 'kcal', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('pantry_prot_input'),
                      controller: _protCtrl,
                      style: numStyle,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: l10n.protein, suffixText: 'g', isDense: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('pantry_carbs_input'),
                      controller: _carbsCtrl,
                      style: numStyle,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: l10n.carbs, suffixText: 'g', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('pantry_fat_input'),
                      controller: _fatCtrl,
                      style: numStyle,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: l10n.fat, suffixText: 'g', isDense: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    child: Text(l10n.cancel, style: AppTypography.body(color: AppColors.textSecondary(context))),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    key: const Key('pantry_save_button'),
                    onPressed: _isSaving ? null : _handleSave,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryFill,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(
                      isEditing ? l10n.saveChangesAction : l10n.addAction,
                      style: AppTypography.body(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
