import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/features/settings_profile/widgets/onboarding/biometric_wheel_picker.dart';

/// Second step in the onboarding flow: Biometric Parameters (Mifflin-St Jeor).
class OnboardingBiometricsStep extends StatefulWidget {
  final String gender;
  final int age;
  final double height;
  final double weight;
  final void Function({String? gender, int? age, double? height, double? weight}) onChanged;

  const OnboardingBiometricsStep({
    super.key,
    required this.gender,
    required this.age,
    required this.height,
    required this.weight,
    required this.onChanged,
  });

  @override
  State<OnboardingBiometricsStep> createState() => _OnboardingBiometricsStepState();
}

class _OnboardingBiometricsStepState extends State<OnboardingBiometricsStep> {
  late final TextEditingController _ageController;
  late final TextEditingController _heightController;
  late final TextEditingController _weightController;

  static String _formatNum(double val) => (val % 1 == 0) ? val.toInt().toString() : val.toString();

  @override
  void initState() {
    super.initState();
    _ageController = TextEditingController(text: widget.age > 0 ? widget.age.toString() : '');
    _heightController = TextEditingController(text: widget.height > 0 ? _formatNum(widget.height) : '');
    _weightController = TextEditingController(text: widget.weight > 0 ? _formatNum(widget.weight) : '');
  }

  @override
  void didUpdateWidget(covariant OnboardingBiometricsStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    final parsedAge = int.tryParse(_ageController.text.trim());
    if (widget.age > 0 && parsedAge != widget.age) _ageController.text = widget.age.toString();
    final parsedHeight = double.tryParse(_heightController.text.trim().replaceAll(',', '.'));
    if (widget.height > 0 && parsedHeight != widget.height) _heightController.text = _formatNum(widget.height);
    final parsedWeight = double.tryParse(_weightController.text.trim().replaceAll(',', '.'));
    if (widget.weight > 0 && parsedWeight != widget.weight) _weightController.text = _formatNum(widget.weight);
  }

  @override
  void dispose() {
    _ageController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  void _onAgeChanged(String val) {
    final parsed = int.tryParse(val.trim());
    widget.onChanged(age: (parsed != null && parsed >= 10 && parsed <= 120) ? parsed : 0);
  }

  void _onHeightChanged(String val) {
    final parsed = double.tryParse(val.trim().replaceAll(',', '.'));
    widget.onChanged(height: (parsed != null && parsed >= 80 && parsed <= 250) ? parsed : 0.0);
  }

  void _onWeightChanged(String val) {
    final parsed = double.tryParse(val.trim().replaceAll(',', '.'));
    widget.onChanged(weight: (parsed != null && parsed >= 30 && parsed <= 300) ? parsed : 0.0);
  }

  Future<void> _pickAge(AppLocalizations l10n) async {
    final picked = await BiometricWheelPicker.show(
      context,
      title: l10n.wheelPickerAgeTitle,
      unit: l10n.yearsSuffix,
      minValue: 10,
      maxValue: 120,
      initialValue: widget.age > 0 ? widget.age : 25,
    );
    if (picked == null || !mounted) return;
    final age = picked.round();
    _ageController.text = age.toString();
    widget.onChanged(age: age);
  }

  Future<void> _pickHeight(AppLocalizations l10n) async {
    final picked = await BiometricWheelPicker.show(
      context,
      title: l10n.wheelPickerHeightTitle,
      unit: 'cm',
      minValue: 80,
      maxValue: 250,
      initialValue: widget.height > 0 ? widget.height : 170,
    );
    if (picked == null || !mounted) return;
    final height = picked.roundToDouble();
    _heightController.text = _formatNum(height);
    widget.onChanged(height: height);
  }

  Future<void> _pickWeight(AppLocalizations l10n) async {
    final picked = await BiometricWheelPicker.show(
      context,
      title: l10n.wheelPickerWeightTitle,
      unit: 'kg',
      minValue: 30,
      maxValue: 300,
      step: 0.5,
      fractionDigits: 1,
      initialValue: widget.weight > 0 ? widget.weight : 70,
    );
    if (picked == null || !mounted) return;
    _weightController.text = _formatNum(picked);
    widget.onChanged(weight: picked);
  }

  @override
  Widget build(BuildContext context) {
    final isMale = widget.gender == 'male';
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 10),
          Text(l10n.biometricsTitle, textAlign: TextAlign.center, style: AppTypography.display(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.textPrimary(context), letterSpacing: -0.5)),
          const SizedBox(height: 8),
          Text(l10n.biometricsSubtitle, textAlign: TextAlign.center, style: AppTypography.body(fontSize: 13, color: AppColors.textSecondary(context))),
          const SizedBox(height: 24),
          VeCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.biologicalSexHeader, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: AppColors.textSecondary(context))),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _buildGenderOption(context, label: l10n.genderMale, icon: Icons.male_rounded, isSelected: isMale, onTap: () => widget.onChanged(gender: 'male'))),
                    const SizedBox(width: 12),
                    Expanded(child: _buildGenderOption(context, label: l10n.genderFemale, icon: Icons.female_rounded, isSelected: !isMale, onTap: () => widget.onChanged(gender: 'female'))),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          VeCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.bodyDataTitle, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: AppColors.textSecondary(context))),
                const SizedBox(height: 16),
                _buildNumericField(context, controller: _ageController, label: l10n.age, suffix: l10n.yearsSuffix, hintText: l10n.exampleAge25, icon: Icons.cake_outlined, onChanged: _onAgeChanged, onPickWheel: () => _pickAge(l10n), wheelTooltip: l10n.wheelPickerOpenHint, keyboardType: TextInputType.number),
                const SizedBox(height: 14),
                _buildNumericField(context, controller: _heightController, label: l10n.statureLabel, suffix: 'cm', hintText: l10n.exampleHeight175, icon: Icons.height_rounded, onChanged: _onHeightChanged, onPickWheel: () => _pickHeight(l10n), wheelTooltip: l10n.wheelPickerOpenHint, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
                const SizedBox(height: 14),
                _buildNumericField(context, controller: _weightController, label: l10n.currentWeightLabel, suffix: 'kg', hintText: l10n.exampleWeight75, icon: Icons.monitor_weight_outlined, onChanged: _onWeightChanged, onPickWheel: () => _pickWeight(l10n), wheelTooltip: l10n.wheelPickerOpenHint, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGenderOption(BuildContext context, {required String label, required IconData icon, required bool isSelected, required VoidCallback onTap}) {
    final activeFg = AppColors.textForAccent(context, AppColors.primary);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary.withValues(alpha: 0.15) : AppColors.surfaceSubtle(context),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isSelected ? AppColors.primary : AppColors.border(context), width: isSelected ? 1.5 : 1.0),
        ),
        child: Column(
          children: [
            Icon(icon, size: 26, color: isSelected ? activeFg : AppColors.textSecondary(context)),
            const SizedBox(height: 6),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.display(fontSize: 14, fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500, color: isSelected ? activeFg : AppColors.textPrimary(context))),
          ],
        ),
      ),
    );
  }

  Widget _buildNumericField(
    BuildContext context, {
    required TextEditingController controller,
    required String label,
    required String suffix,
    String? hintText,
    required IconData icon,
    required ValueChanged<String> onChanged,
    required VoidCallback onPickWheel,
    required String wheelTooltip,
    required TextInputType keyboardType,
  }) {
    final borderStyle = OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: AppColors.border(context)));
    final accentFg = AppColors.textForAccent(context, AppColors.primary);
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, size: 17, color: accentFg),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 4,
          child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary(context))),
        ),
        const SizedBox(width: 6),
        Expanded(
          flex: 5,
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            textAlign: TextAlign.center,
            style: AppTypography.numeric(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary(context)),
            onChanged: onChanged,
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: AppTypography.numeric(fontSize: 15, fontWeight: FontWeight.w400, color: AppColors.textMuted(context)),
              suffixText: suffix,
              suffixStyle: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.textSecondary(context)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              filled: true,
              fillColor: AppColors.surfaceSubtle(context),
              border: borderStyle,
              enabledBorder: borderStyle,
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
            ),
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          onPressed: onPickWheel,
          tooltip: '$wheelTooltip: $label',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surfaceSubtle(context),
            side: BorderSide(color: AppColors.border(context)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          icon: Icon(Icons.unfold_more_rounded, size: 18, color: accentFg),
        ),
      ],
    );
  }
}
