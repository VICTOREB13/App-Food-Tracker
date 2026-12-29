import 'package:food_tracker/core/di/service_registry.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/features/settings_profile/models/user_profile.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.controller.dart';
import 'package:food_tracker/features/biometrics_weight/biometrics_weight.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

/// Bottom sheet for inspecting and customizing the Master Prompt with Dark Bento summary.
class MasterPromptBottomSheet extends StatefulWidget {
  final UserProfile profile;
  final ValueChanged<String> onSaved;

  const MasterPromptBottomSheet({super.key, required this.profile, required this.onSaved});

  static Future<void> show(BuildContext context, {required UserProfile profile, required ValueChanged<String> onSaved}) =>
      showModalBottomSheet<void>(
        context: context, isScrollControlled: true, backgroundColor: AppColors.surface(context),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => FractionallySizedBox(heightFactor: 0.88, child: MasterPromptBottomSheet(profile: profile, onSaved: onSaved)),
      );

  @override
  State<MasterPromptBottomSheet> createState() => _MasterPromptBottomSheetState();
}

class _MasterPromptBottomSheetState extends State<MasterPromptBottomSheet> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late TextEditingController _promptController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    final lang = resolveService<SettingsProfileController>(() => SettingsProfileController.instance)
            .currentLocale
            ?.languageCode ??
        'es';
    _promptController = TextEditingController(
      text: widget.profile.masterPrompt ?? MetabolicCalculator.generateMasterPrompt(widget.profile, language: lang),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _promptController.dispose();
    super.dispose();
  }

  String _localizedActivity(AppLocalizations l10n, String raw) => switch (MetabolicCalculator.normalizeActivityLevel(raw)) {
        'very_active' => l10n.activityVeryActive,
        'moderate' => l10n.activityModerate,
        'light' => l10n.activityLight,
        _ => l10n.activitySedentary,
      };

  String _localizedGoal(AppLocalizations l10n, String raw) => switch (MetabolicCalculator.normalizeBodyGoal(raw)) {
        'fat_loss' => l10n.goalFatLossTitle,
        'muscle_gain' => l10n.goalMuscleGainTitle,
        _ => l10n.normocaloric,
      };

  void _copyToClipboard(BuildContext context) {
    HapticFeedback.selectionClick();
    Clipboard.setData(ClipboardData(text: _promptController.text));
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(l10n.promptCopiedToClipboard), backgroundColor: AppColors.primary, duration: const Duration(seconds: 2),
    ));
  }

  void _restoreDefault(BuildContext context) {
    HapticFeedback.selectionClick();
    final l10n = AppLocalizations.of(context);
    final lang = Localizations.maybeLocaleOf(context)?.languageCode ?? 'es';
    setState(() => _promptController.text = MetabolicCalculator.generateMasterPrompt(widget.profile, language: lang));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(l10n.promptResetSuccess), backgroundColor: AppColors.carbs, duration: const Duration(seconds: 2),
    ));
  }

  void _savePrompt() {
    HapticFeedback.selectionClick();
    widget.onSaved(_promptController.text.trim());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        const SizedBox(height: 10),
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.border(context), borderRadius: BorderRadius.circular(2)))),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            const Icon(Icons.psychology_outlined, size: 22, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(l10n.masterPromptTitle, style: AppTypography.display(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary(context)))),
            IconButton(icon: const Icon(Icons.copy_rounded, size: 19), tooltip: l10n.copyPromptAction, onPressed: () => _copyToClipboard(context)),
            IconButton(icon: const Icon(Icons.close, size: 20), tooltip: l10n.closeAction, onPressed: () => Navigator.of(context).pop()),
          ]),
        ),
        TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primary, labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary(context),
          labelStyle: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w600),
          tabs: [Tab(text: l10n.promptTabSummary), Tab(text: l10n.promptTabEditor)],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [_buildBentoSummaryTab(context, l10n), _buildEditorTab(context, l10n)],
          ),
        ),
      ],
    );
  }

  Widget _buildBentoSummaryTab(BuildContext context, AppLocalizations l10n) {
    final p = widget.profile;
    final genderStr = MetabolicCalculator.normalizeGender(p.gender) == 'female' ? l10n.genderFemale : l10n.genderMale;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: _buildBentoCard(
              context, title: l10n.promptCardBiometrics, primaryValue: '${p.weight.toStringAsFixed(1)} kg',
              subtitle: l10n.promptBiometricsSubtitle('${p.age}', genderStr, '${p.height.toInt()}', '${p.bmr.round()}'),
              accentColor: AppColors.protein,
            )),
            const SizedBox(width: 10),
            Expanded(child: _buildBentoCard(
              context, title: l10n.promptCardTdee, primaryValue: '${p.tdee.round()} kcal',
              subtitle: l10n.promptTdeeSubtitle(_localizedActivity(l10n, p.activityLevel), '${p.estimatedSteps}'),
              accentColor: AppColors.primary,
            )),
          ]),
          const SizedBox(height: 10),
          _buildBentoCard(
            context, title: l10n.promptCardCalorieBudget, primaryValue: '${p.targetCalories.round()} kcal',
            subtitle: l10n.promptGoalSubtitle(_localizedGoal(l10n, p.bodyGoal)), accentColor: AppColors.calories,
          ),
          const SizedBox(height: 10),
          _buildMacrosCard(context, l10n),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Text(
              l10n.promptActiveHeader,
              style: AppTypography.body(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textSecondary(context), letterSpacing: 0.4),
              maxLines: 1, overflow: TextOverflow.ellipsis,
            )),
            TextButton.icon(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 8)),
              onPressed: () => _copyToClipboard(context),
              icon: const Icon(Icons.copy_rounded, size: 14),
              label: Text(l10n.promptCopyShort, style: const TextStyle(fontSize: 11)),
            ),
          ]),
          const SizedBox(height: 6),
          Container(
            width: double.infinity, padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.surfaceSubtle(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border(context))),
            child: SelectableText(_promptController.text, style: AppTypography.mono(fontSize: 11.5, height: 1.5, color: AppColors.textPrimary(context))),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildBentoCard(BuildContext context, {required String title, required String primaryValue, required String subtitle, required Color accentColor}) {
    final isDark = AppColors.isDark(context);
    final fgAccent = AppColors.textForAccent(context, accentColor);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle(context), borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accentColor.withValues(alpha: isDark ? 0.30 : 0.20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 10, fontWeight: FontWeight.w700, color: fgAccent, letterSpacing: 0.4)),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(primaryValue, style: AppTypography.display(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary(context)))),
          const SizedBox(height: 3),
          Text(subtitle, style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context), height: 1.3)),
        ],
      ),
    );
  }

  Widget _buildMacrosCard(BuildContext context, AppLocalizations l10n) {
    final p = widget.profile;
    final isDark = AppColors.isDark(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.surfaceSubtle(context), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border(context))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.macroDistributionTitle.toUpperCase(), style: AppTypography.body(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textSecondary(context), letterSpacing: 0.4)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _buildMacroMiniChip(l10n.protein, '${p.targetProtein.round()}g', AppColors.protein, isDark)),
            const SizedBox(width: 8),
            Expanded(child: _buildMacroMiniChip(l10n.promptCarbsShort, '${p.targetCarbs.round()}g', AppColors.carbs, isDark)),
            const SizedBox(width: 8),
            Expanded(child: _buildMacroMiniChip(l10n.fat, '${p.targetFat.round()}g', AppColors.fat, isDark)),
          ]),
        ],
      ),
    );
  }

  Widget _buildMacroMiniChip(String label, String value, Color color, bool isDark) {
    final fg = AppColors.textForAccent(context, color);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.14 : 0.08), borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: isDark ? 0.35 : 0.22)),
      ),
      child: Column(
        children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: AppTypography.body(fontSize: 10, fontWeight: FontWeight.w600, color: fg))),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: AppTypography.display(fontSize: 15, fontWeight: FontWeight.w700, color: fg))),
        ],
      ),
    );
  }

  Widget _buildEditorTab(BuildContext context, AppLocalizations l10n) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(children: [
          Expanded(
            child: TextFormField(
              controller: _promptController, maxLines: null, expands: true, textAlignVertical: TextAlignVertical.top,
              style: AppTypography.mono(fontSize: 12, height: 1.45, color: AppColors.textPrimary(context)),
              decoration: InputDecoration(
                filled: true, fillColor: AppColors.surfaceSubtle(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppColors.border(context))),
                hintText: l10n.aiVisionPromptHint,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _restoreDefault(context),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: AppColors.border(context)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                icon: const Icon(Icons.restart_alt, size: 16),
                label: Text(l10n.restoreDefaultPromptAction, style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _savePrompt,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFB91C1C), foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                icon: const Icon(Icons.save_outlined, size: 16),
                label: Text(l10n.savePromptAction, style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ),
          ]),
        ]),
      );
}
