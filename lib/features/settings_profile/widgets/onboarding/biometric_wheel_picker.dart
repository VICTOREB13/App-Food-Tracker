import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPicker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Haptic wheel picker modal for age, height, and weight biometric inputs.
class BiometricWheelPicker extends StatefulWidget {
  final String title, unit, confirmLabel, cancelLabel;
  final num minValue, maxValue, step, initialValue;
  final int fractionDigits;
  final ValueChanged<double> onConfirmed;
  final VoidCallback onCancel;

  const BiometricWheelPicker({
    super.key,
    required this.title,
    required this.unit,
    required this.minValue,
    required this.maxValue,
    this.step = 1,
    required this.initialValue,
    this.fractionDigits = 0,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.onConfirmed,
    required this.onCancel,
  });

  static Future<double?> show(
    BuildContext context, {
    required String title,
    required String unit,
    required num minValue,
    required num maxValue,
    num step = 1,
    required num initialValue,
    int fractionDigits = 0,
  }) {
    return showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final l10n = AppLocalizations.of(sheetContext);
        return Container(
          decoration: BoxDecoration(
            color: AppColors.surface(sheetContext),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: AppColors.border(sheetContext)),
          ),
          child: SafeArea(
            top: false,
            child: BiometricWheelPicker(
              title: title,
              unit: unit,
              minValue: minValue,
              maxValue: maxValue,
              step: step,
              initialValue: initialValue,
              fractionDigits: fractionDigits,
              confirmLabel: l10n.confirm,
              cancelLabel: l10n.cancel,
              onConfirmed: (val) => Navigator.of(sheetContext).pop(val),
              onCancel: () => Navigator.of(sheetContext).pop(),
            ),
          ),
        );
      },
    );
  }

  @override
  State<BiometricWheelPicker> createState() => _BiometricWheelPickerState();
}

class _BiometricWheelPickerState extends State<BiometricWheelPicker> {
  late final FixedExtentScrollController _scrollController;
  late final int _itemCount;
  late int _selectedIndex;

  @override
  void initState() {
    super.initState();
    final span = ((widget.maxValue - widget.minValue) / widget.step).round();
    _itemCount = span < 0 ? 1 : span + 1;
    final rawIndex = ((widget.initialValue - widget.minValue) / widget.step).round();
    _selectedIndex = rawIndex.clamp(0, _itemCount - 1);
    _scrollController = FixedExtentScrollController(initialItem: _selectedIndex);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  double _valueAt(int index) {
    final clamped = (widget.minValue + (index * widget.step)).clamp(widget.minValue, widget.maxValue).toDouble();
    return widget.fractionDigits == 0 ? clamped.roundToDouble() : double.parse(clamped.toStringAsFixed(widget.fractionDigits));
  }

  @override
  Widget build(BuildContext context) {
    final primaryText = AppColors.textForAccent(context, AppColors.primary);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border(context), borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.display(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary(context)))),
              const SizedBox(width: 8),
              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: AppColors.surfaceSubtle(context), borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.border(context))), child: Text(widget.unit, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w700, color: primaryText))),
            ],
          ),
          const SizedBox(height: 12),
          Semantics(
            label: '${widget.title} (${widget.unit})',
            container: true,
            child: SizedBox(
              height: 184,
              child: CupertinoPicker.builder(
                scrollController: _scrollController,
                itemExtent: 40,
                childCount: _itemCount,
                selectionOverlay: Container(margin: const EdgeInsets.symmetric(horizontal: 12), decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)))),
                onSelectedItemChanged: (index) { HapticFeedback.selectionClick(); setState(() => _selectedIndex = index); },
                itemBuilder: (ctx, index) {
                  if (index < 0 || index >= _itemCount) return null;
                  final isSelected = index == _selectedIndex;
                  final label = '${_valueAt(index).toStringAsFixed(widget.fractionDigits)} ${widget.unit}';
                  return Center(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.numeric(fontSize: isSelected ? 20 : 16, fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500, color: isSelected ? AppColors.textPrimary(ctx) : AppColors.textSecondary(ctx))));
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: OutlinedButton(onPressed: widget.onCancel, style: OutlinedButton.styleFrom(foregroundColor: AppColors.textSecondary(context), side: BorderSide(color: AppColors.border(context)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), padding: const EdgeInsets.symmetric(vertical: 12)), child: Text(widget.cancelLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 14, fontWeight: FontWeight.w600)))),
              const SizedBox(width: 12),
              Expanded(child: ElevatedButton(onPressed: () => widget.onConfirmed(_valueAt(_selectedIndex)), style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), padding: const EdgeInsets.symmetric(vertical: 12)), child: Text(widget.confirmLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.display(fontSize: 14, fontWeight: FontWeight.w700)))),
            ],
          ),
        ],
      ),
    );
  }
}
