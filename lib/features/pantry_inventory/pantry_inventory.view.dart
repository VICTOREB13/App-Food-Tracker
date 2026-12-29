import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/services/nutrition/nutrition_label_scanner_service.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/confirmation_dialog.dart';
import 'package:food_tracker/core/ui/components/ve_app_bar.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/core/ui/components/ve_floating_bottom_dock.dart';
import 'package:food_tracker/features/pantry_inventory/widgets/pantry_consumption_dialog.dart';
import 'package:food_tracker/features/pantry_inventory/widgets/pantry_item_editor_dialog.dart';
import 'package:food_tracker/features/pantry_inventory/widgets/pantry_item_tile.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'pantry_inventory.controller.dart';
import 'pantry_inventory.model.dart';

/// Vertical slice screen for managing pantry catalog, stock levels,
/// and AI brand detection (< 300 LoC budget).
class PantryInventoryView extends StatefulWidget {
  final PantryInventoryController? controller;
  final bool embeddedInShell;

  const PantryInventoryView({
    super.key,
    this.controller,
    this.embeddedInShell = false,
  });

  @override
  State<PantryInventoryView> createState() => _PantryInventoryViewState();
}

class _PantryInventoryViewState extends State<PantryInventoryView> {
  late final PantryInventoryController _controller;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ??
        resolveService<PantryInventoryController>(() => PantryInventoryController.instance);
    _controller.loadItems();
  }

  Future<void> _scanLabelWithCamera() async {
    XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
    } catch (e) {
      debugPrint('[PantryInventoryView] Camera pick failed: $e');
      return;
    }
    if (picked == null) return;
    _controller.setScanning(true);
    try {
      final scanner = resolveService<NutritionLabelScannerService>(() => NutritionLabelScannerService.instance);
      final scanned = picked.path.trim().isNotEmpty
          ? await scanner.scanNutritionLabel(imagePath: picked.path)
          : await scanner.scanNutritionLabel(imageBytes: await picked.readAsBytes());
      if (!mounted) return;
      _controller.setScanning(false);
      if (scanned != null) {
        _showEditDialog(scanned);
      } else {
        final l10n = AppLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.failedToExtractNutritionLabel), backgroundColor: AppColors.primary),
        );
      }
    } catch (e) {
      if (!mounted) return;
      _controller.setScanning(false);
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.scanError('$e')), backgroundColor: AppColors.primary),
      );
    } finally {
      try {
        final tempFile = File(picked.path);
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {}
    }
  }

  Future<void> _showEditDialog([PantryItem? item]) async {
    final saved = await showPantryItemEditorDialog(context, item: item);
    if (saved != null) _controller.loadItems();
  }

  Future<void> _consumeItem(PantryItem item) async {
    final consumed = await showPantryConsumptionDialog(context, item);
    if (consumed == true) _controller.loadItems();
  }

  Future<void> _confirmDeleteItem(PantryItem item) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showVeConfirmationDialog(
      context,
      title: l10n.delete,
      message: item.name,
      confirmLabel: l10n.delete,
      cancelLabel: l10n.cancel,
      isDestructive: true,
    );
    if (confirmed == true && mounted) await _controller.deleteItem(item.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final dockOffset = widget.embeddedInShell ? VeFloatingBottomDock.reservedBottomSpace(context) : 0.0;
    final fabOffset = widget.embeddedInShell ? VeFloatingBottomDock.dockHeight + VeFloatingBottomDock.bottomMargin : 0.0;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final state = _controller.state;
        final filtered = state.filteredItems;
        return Scaffold(
          appBar: VeAppBar(title: l10n.myPantry, subtitle: l10n.pantryDescription, showVeBadge: false),
          floatingActionButton: Padding(
            padding: EdgeInsets.only(bottom: fabOffset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.small(
                  heroTag: 'fab_scan_label',
                  tooltip: l10n.widgetScanCameraSubtitle,
                  onPressed: state.isScanning ? null : _scanLabelWithCamera,
                  backgroundColor: AppColors.surface(context),
                  child: state.isScanning
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.document_scanner_outlined, color: AppColors.primary),
                ),
                const SizedBox(height: 10),
                FloatingActionButton.extended(
                  heroTag: 'fab_add_pantry',
                  onPressed: () => _showEditDialog(),
                  backgroundColor: AppColors.primaryFill,
                  icon: const Icon(Icons.add, color: Colors.white),
                  label: Text(l10n.addProductAction, style: AppTypography.body(fontWeight: FontWeight.w700, color: Colors.white)),
                ),
              ],
            ),
          ),
          body: state.isLoading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, dockOffset + 16),
                  children: [
                    _buildCategoryFilterRow(context, l10n, state),
                    const SizedBox(height: 12),
                    if (filtered.isEmpty)
                      _buildEmptyState(context, l10n, state.isScanning)
                    else
                      ...filtered.map(
                        (item) => PantryItemTile(
                          item: item,
                          onTap: () => _showEditDialog(item),
                          onConsume: () => _consumeItem(item),
                          onDelete: () => _confirmDeleteItem(item),
                        ),
                      ),
                    const SizedBox(height: 88),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildCategoryFilterRow(BuildContext context, AppLocalizations l10n, PantryInventoryState state) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 38),
        child: Row(
          children: [
            for (var i = 0; i < PantryCategory.values.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              _buildCategoryChip(context, l10n, state, PantryCategory.values[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChip(BuildContext context, AppLocalizations l10n, PantryInventoryState state, PantryCategory category) {
    final isSelected = state.selectedCategory == category;
    return ChoiceChip(
      label: Text(category.getLocalizedLabel(l10n)),
      labelStyle: AppTypography.body(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
        color: isSelected ? Colors.white : AppColors.textPrimary(context),
      ),
      selected: isSelected,
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.surface(context),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      onSelected: (selected) {
        if (selected) {
          HapticFeedback.selectionClick();
          _controller.setCategory(category);
        }
      },
    );
  }

  Widget _buildEmptyState(BuildContext context, AppLocalizations l10n, bool isScanning) {
    return VeCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.kitchen_outlined, size: 36, color: AppColors.textMuted(context)),
          const SizedBox(height: 12),
          Text(
            l10n.noProductsInCategory,
            textAlign: TextAlign.center,
            style: AppTypography.body(fontSize: 13, color: AppColors.textSecondary(context), height: 1.4),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('empty_pantry_scan_button'),
                onPressed: isScanning ? null : _scanLabelWithCamera,
                icon: const Icon(Icons.document_scanner_outlined, size: 18),
                label: Text(l10n.widgetScanCameraSubtitle, style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
              ElevatedButton.icon(
                key: const Key('empty_pantry_add_button'),
                onPressed: () => _showEditDialog(),
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                icon: const Icon(Icons.add, size: 18),
                label: Text(l10n.addProductAction, style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
