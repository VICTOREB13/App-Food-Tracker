import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'food_entry.controller.dart';
import 'package:food_tracker/features/food_entry/models/calibrated_dishware.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/confirmation_dialog.dart';
import 'package:food_tracker/core/ui/components/ve_app_bar.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/core/ui/components/ve_dialog_header.dart';
import 'package:food_tracker/core/utils/number_parser.dart';

class DishwareSettingsScreen extends StatefulWidget {
  const DishwareSettingsScreen({super.key});

  @override
  State<DishwareSettingsScreen> createState() => _DishwareSettingsScreenState();
}

class _DishwareSettingsScreenState extends State<DishwareSettingsScreen> {
  List<CalibratedDishware> _dishwareList = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDishware();
  }

  Future<void> _loadDishware() async {
    setState(() => _isLoading = true);
    try {
      final ctrl = resolveService<FoodEntryController>(() => FoodEntryController.instance);
      await ctrl.loadDishware();
      if (mounted) {
        setState(() {
          _dishwareList = ctrl.dishwareList;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showAddEditDialog([CalibratedDishware? existing]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _DishwareEditorDialog(
        existing: existing,
        defaultChecked: existing?.isDefault ?? _dishwareList.isEmpty,
      ),
    );
    if (saved == true && mounted) _loadDishware();
  }

  Future<void> _deleteDishware(CalibratedDishware item) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showVeConfirmationDialog(
      context, title: l10n.deleteDishwareConfirmTitle,
      message: l10n.deleteDishwareConfirmMessage, confirmLabel: l10n.delete, isDestructive: true,
    );
    if (ok != true || !mounted) return;
    await resolveService<FoodEntryController>(() => FoodEntryController.instance).deleteDishware(item.id);
    _loadDishware();
  }

  Future<void> _setDefault(CalibratedDishware item) async {
    await resolveService<FoodEntryController>(() => FoodEntryController.instance).setDefaultDishware(item.id);
    _loadDishware();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: VeAppBar(
        title: l10n.calibratedDishware,
        subtitle: l10n.dishwareSubtitle,
        showVeBadge: false,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddEditDialog(),
        backgroundColor: AppColors.primaryFill,
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(l10n.newDishAction, style: AppTypography.body(fontWeight: FontWeight.w700, color: Colors.white)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                VeCard(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.straighten_rounded, color: AppColors.primary, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.dishwareDescription,
                          style: AppTypography.body(fontSize: 12, color: AppColors.textSecondary(context), height: 1.3),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_dishwareList.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        l10n.noCalibratedDishware,
                        textAlign: TextAlign.center,
                        style: AppTypography.body(fontSize: 13, color: AppColors.textMuted(context)),
                      ),
                    ),
                  )
                else
                  ..._dishwareList.map((dish) => _buildDishTile(dish)),
                const SizedBox(height: 72),
              ],
            ),
    );
  }

  Widget _buildDishTile(CalibratedDishware dish) {
    final l10n = AppLocalizations.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: VeCard(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              color: dish.isDefault ? AppColors.primary.withValues(alpha: 0.15) : AppColors.surface(context),
              shape: BoxShape.circle,
              border: Border.all(color: dish.isDefault ? AppColors.primary : AppColors.border(context)),
            ),
            child: Icon(Icons.radio_button_checked, size: 20, color: dish.isDefault ? AppColors.primary : AppColors.textMuted(context)),
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  dish.name,
                  style: AppTypography.display(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
              if (dish.isDefault)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: AppColors.primaryFill, borderRadius: BorderRadius.circular(4)),
                  child: Text(l10n.defaultReferenceBadge, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                ),
            ],
          ),
          subtitle: Text(
            l10n.dishDimensions(dish.diameterCm.toStringAsFixed(1), dish.depthCm.toStringAsFixed(1)),
            style: AppTypography.numeric(fontSize: 12, color: AppColors.textSecondary(context)),
          ),
          trailing: PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, size: 20),
            onSelected: (val) {
              if (val == 'edit') _showAddEditDialog(dish);
              if (val == 'default') _setDefault(dish);
              if (val == 'delete') _deleteDishware(dish);
            },
            itemBuilder: (_) => [
              if (!dish.isDefault) PopupMenuItem(value: 'default', child: Text(l10n.setAsDefaultAction)),
              PopupMenuItem(value: 'edit', child: Text(l10n.edit)),
              PopupMenuItem(value: 'delete', child: Text(l10n.delete)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Canonical VSA alias for DishwareSettingsScreen
typedef DishwareSettingsView = DishwareSettingsScreen;

class _DishwareEditorDialog extends StatefulWidget {
  final CalibratedDishware? existing;
  final bool defaultChecked;

  const _DishwareEditorDialog({required this.existing, required this.defaultChecked});

  @override
  State<_DishwareEditorDialog> createState() => _DishwareEditorDialogState();
}

class _DishwareEditorDialogState extends State<_DishwareEditorDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _diameterCtrl;
  late final TextEditingController _depthCtrl;
  late bool _isDefault;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _diameterCtrl = TextEditingController(text: e != null ? e.diameterCm.toStringAsFixed(1) : '26.0');
    _depthCtrl = TextEditingController(text: e != null ? e.depthCm.toStringAsFixed(1) : '2.5');
    _isDefault = widget.defaultChecked;
  }

  @override
  void dispose() { _nameCtrl.dispose(); _diameterCtrl.dispose(); _depthCtrl.dispose(); super.dispose(); }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) { setState(() => _nameError = AppLocalizations.of(context).dishNameRequiredError); return; }
    final dishware = CalibratedDishware(
      id: widget.existing?.id, name: name,
      diameterCm: parseLocalizedDouble(_diameterCtrl.text) ?? 26.0,
      depthCm: parseLocalizedDouble(_depthCtrl.text) ?? 2.0,
      isDefault: _isDefault,
    );
    final ctrl = resolveService<FoodEntryController>(() => FoodEntryController.instance);
    await ctrl.saveDishware(dishware);
    if (_isDefault) await ctrl.setDefaultDishware(dishware.id);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return VeDialogSurface(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VeDialogHeader(title: widget.existing == null ? l10n.calibrateDishTitle : l10n.editDishTitle, icon: Icons.straighten_rounded),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              onChanged: (_) { if (_nameError != null) setState(() => _nameError = null); },
              decoration: InputDecoration(labelText: l10n.dishNameWithExample, errorText: _nameError),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextField(controller: _diameterCtrl, style: AppTypography.numeric(fontSize: 14), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: l10n.diameterLabel, suffixText: 'cm'))),
              const SizedBox(width: 12),
              Expanded(child: TextField(controller: _depthCtrl, style: AppTypography.numeric(fontSize: 14), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: l10n.depthLabel, suffixText: 'cm'))),
            ]),
            const SizedBox(height: 8),
            CheckboxListTile(contentPadding: EdgeInsets.zero, title: Text(l10n.useAsDefaultReference, style: AppTypography.body(fontSize: 12)), value: _isDefault, onChanged: (val) => setState(() => _isDefault = val ?? false)),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(style: TextButton.styleFrom(minimumSize: const Size(0, 48)), onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.cancel)),
              const SizedBox(width: 8),
              ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryFill, foregroundColor: Colors.white, elevation: 0, minimumSize: const Size(0, 48)), onPressed: _save, child: Text(l10n.save)),
            ]),
          ],
        ),
      ),
    );
  }
}
