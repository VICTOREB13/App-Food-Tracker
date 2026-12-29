import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/database/database_service.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/ui/components/ve_dialog_header.dart';
import 'package:food_tracker/core/utils/number_parser.dart';
import 'package:food_tracker/features/biometrics_weight/biometrics_weight.controller.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'quick_weight_adjuster_row.dart';

/// Standalone modal dialog to record a daily weight entry with validation.
Future<void> showQuickWeightEntryDialog(BuildContext context, {double? initialWeight}) =>
    showDialog<void>(context: context, barrierDismissible: true, builder: (_) => QuickWeightEntryDialog(initialWeight: initialWeight));

class QuickWeightEntryDialog extends StatefulWidget {
  final double? initialWeight;

  const QuickWeightEntryDialog({super.key, this.initialWeight});

  @override
  State<QuickWeightEntryDialog> createState() => _QuickWeightEntryDialogState();
}

class _QuickWeightEntryDialogState extends State<QuickWeightEntryDialog> {
  late final TextEditingController _weightController;
  late final TextEditingController _notesController;
  DateTime _selectedDate = DateTime.now();
  String? _errorMessage;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final initVal = (widget.initialWeight != null && widget.initialWeight! > 0)
        ? (widget.initialWeight! % 1 == 0 ? widget.initialWeight!.toInt().toString() : widget.initialWeight!.toString())
        : '';
    _weightController = TextEditingController(text: initVal);
    _notesController = TextEditingController();
  }

  @override
  void dispose() {
    _weightController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _adjustWeight(double delta) {
    final current = parseLocalizedDouble(_weightController.text) ?? 70.0;
    final next = (current + delta).clamp(20.0, 350.0);
    _weightController.text = (next % 1 == 0) ? next.toInt().toString() : next.toStringAsFixed(1);
    if (_errorMessage != null) setState(() => _errorMessage = null);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
      builder: (ctx, child) {
        final scheme = AppColors.isDark(ctx)
            ? ColorScheme.dark(primary: AppColors.primary, onPrimary: Colors.white, surface: AppColors.surface(ctx), onSurface: AppColors.textPrimary(ctx))
            : ColorScheme.light(primary: AppColors.primaryFill, onPrimary: Colors.white, surface: AppColors.surface(ctx), onSurface: AppColors.textPrimary(ctx));
        return Theme(data: Theme.of(ctx).copyWith(colorScheme: scheme), child: child!);
      },
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = DateTime(picked.year, picked.month, picked.day, _selectedDate.hour, _selectedDate.minute));
    }
  }

  Future<void> _handleSave() async {
    final weight = parseLocalizedDouble(_weightController.text);
    final l10n = AppLocalizations.of(context);
    if (weight == null || weight < 20.0 || weight > 350.0) {
      setState(() => _errorMessage = l10n.weightRangeError);
      return;
    }
    setState(() { _errorMessage = null; _isSaving = true; });
    try {
      final notes = _notesController.text.trim().isNotEmpty ? _notesController.text.trim() : null;
      final biometrics = resolveService<BiometricsWeightController>(() => BiometricsWeightController.instance);
      await biometrics.recordWeight(weight, notes: notes, date: _selectedDate);
      try {
        final profile = await resolveService<DatabaseService>(() => DatabaseService.instance).getUserProfile();
        if (profile != null) {
          final settings = resolveService<SettingsProfileController>(() => SettingsProfileController.instance);
          await settings.refreshDailyGoals(profile.dailyGoals);
          settings.notifyProfileUpdated();
        }
      } catch (_) {}
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(l10n.weightLoggedSuccess(weight % 1 == 0 ? weight.toInt().toString() : weight.toString())),
        duration: const Duration(seconds: 2),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() { _errorMessage = l10n.weightLogError(e.toString()); _isSaving = false; });
    }
  }

  Widget _label(String text, BuildContext ctx) => Text(text,
      style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: AppColors.textSecondary(ctx)));

  InputBorder _border(Color c, [double w = 1.0]) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));

  InputDecoration _fieldDec({required Color bg, required Color border, String? hint, TextStyle? hintStyle, String? suffix}) => InputDecoration(
        hintText: hint,
        hintStyle: hintStyle,
        suffixText: suffix,
        suffixStyle: AppTypography.body(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary(context)),
        filled: true,
        fillColor: bg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: _border(border),
        enabledBorder: _border(border),
        focusedBorder: _border(AppColors.primaryFill, 1.5),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final borderColor = AppColors.border(context);
    final fieldBg = AppColors.surfaceSubtle(context);
    final primaryFg = AppColors.textForAccent(context, AppColors.primary);
    final dateStr = '${_selectedDate.day.toString().padLeft(2, '0')}/${_selectedDate.month.toString().padLeft(2, '0')}/${_selectedDate.year}';

    return VeDialogSurface(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              VeDialogHeader(
                title: l10n.recordWeight,
                subtitle: l10n.weightTrackingSubtitle,
                icon: Icons.monitor_weight_outlined,
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 18),
              _label(l10n.bodyWeightHeader, context),
              const SizedBox(height: 6),
              TextField(
                controller: _weightController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: AppTypography.numeric(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.textPrimary(context)),
                decoration: _fieldDec(bg: fieldBg, border: borderColor, hint: l10n.exampleWeightHint, hintStyle: AppTypography.numeric(fontSize: 22, fontWeight: FontWeight.w400, color: AppColors.textMuted(context)), suffix: 'kg'),
              ),
              const SizedBox(height: 8),
              QuickWeightAdjusterRow(onAdjust: _adjustWeight),
              const SizedBox(height: 14),
              _label(l10n.recordDateHeader, context),
              const SizedBox(height: 6),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(color: fieldBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: borderColor)),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Expanded(child: Row(children: [
                        Icon(Icons.calendar_today_outlined, size: 16, color: primaryFg),
                        const SizedBox(width: 8),
                        Flexible(child: Text(dateStr, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.numeric(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.textPrimary(context)))),
                      ])),
                      const SizedBox(width: 8),
                      Text(l10n.changeAction, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600, color: primaryFg)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _label(l10n.notesOptionalHeader, context),
              const SizedBox(height: 6),
              TextField(
                controller: _notesController,
                maxLines: 2,
                style: AppTypography.body(fontSize: 13, color: AppColors.textPrimary(context)),
                decoration: _fieldDec(bg: fieldBg, border: borderColor, hint: l10n.exampleNotesHint, hintStyle: AppTypography.body(fontSize: 13, color: AppColors.textMuted(context))),
              ),
              if (_errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.primary.withValues(alpha: 0.3))),
                    child: Row(children: [
                      Icon(Icons.error_outline, color: primaryFg, size: 16),
                      const SizedBox(width: 6),
                      Expanded(child: Text(_errorMessage!, style: AppTypography.body(fontSize: 12, color: primaryFg, fontWeight: FontWeight.w500))),
                    ]),
                  ),
                ),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(child: OutlinedButton(
                  onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(vertical: 12), side: BorderSide(color: borderColor), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(l10n.cancel, maxLines: 1, style: AppTypography.body(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary(context)))),
                )),
                const SizedBox(width: 12),
                Expanded(child: ElevatedButton(
                  onPressed: _isSaving ? null : _handleSave,
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryFill, foregroundColor: Colors.white, minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: _isSaving
                      ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : FittedBox(fit: BoxFit.scaleDown, child: Text(l10n.save, maxLines: 1, style: AppTypography.body(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white))),
                )),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
