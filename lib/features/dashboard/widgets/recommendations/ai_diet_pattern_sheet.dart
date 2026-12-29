import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/interfaces/diet_advisor_service_interface.dart';
import 'package:food_tracker/core/models/diet_pattern_insight.dart';
import 'package:food_tracker/core/services/ai/diet_advisor_service.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_ai_insight_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Modal sheet displaying AI-driven longitudinal diet pattern diagnosis.
class AiDietPatternSheet extends StatefulWidget {
  final int initialDays;
  final IDietAdvisorService? service;

  const AiDietPatternSheet({super.key, this.initialDays = 7, this.service});

  static Future<void> show(BuildContext context, {int initialDays = 7, IDietAdvisorService? service}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => FractionallySizedBox(heightFactor: 0.90, child: AiDietPatternSheet(initialDays: initialDays, service: service)),
    );
  }

  @override
  State<AiDietPatternSheet> createState() => _AiDietPatternSheetState();
}

class _AiDietPatternSheetState extends State<AiDietPatternSheet> {
  late int _selectedDays;
  DietPatternInsight? _insight;
  bool _isLoading = true;
  bool _isRefreshing = false;
  bool _isPersonalizedAi = false;

  @override
  void initState() {
    super.initState();
    _selectedDays = widget.initialDays;
    _loadInsight();
  }

  Future<void> _loadInsight({bool forceRefresh = false, bool useLlm = false}) async {
    if (_insight == null || _selectedDays != _insight!.daysAnalyzed) {
      setState(() => _isLoading = true);
    } else {
      setState(() => _isRefreshing = true);
    }
    try {
      final s = widget.service ??
          resolveService<IDietAdvisorService>(() => DietAdvisorService.instance);
      final DietPatternInsight res;
      if (!useLlm && s is DietAdvisorService) {
        res = await s.getLocalDietPatternInsights(days: _selectedDays);
      } else {
        res = await s.getDietPatternInsights(days: _selectedDays, forceRefresh: forceRefresh);
      }
      if (mounted) {
        setState(() {
          _insight = res;
          _isLoading = false;
          _isRefreshing = false;
          _isPersonalizedAi = useLlm || s is! DietAdvisorService;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() { _insight ??= DietPatternInsight.fallback(days: _selectedDays); _isLoading = false; _isRefreshing = false; });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final aiText = AppColors.aiText(context);

    return SafeArea(
      top: false,
      child: Column(
        children: [
          const SizedBox(height: 10),
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.border(context), borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, size: 20, color: aiText),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.aiHabitsDiagnosisTitle, style: AppTypography.display(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary(context)), maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (_isRefreshing)
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.aiAccent))
                else
                  IconButton(icon: const Icon(Icons.refresh, size: 20), tooltip: l10n.aiRefreshAuditTooltip, onPressed: () => _loadInsight(forceRefresh: true, useLlm: _isPersonalizedAi)),
                IconButton(icon: const Icon(Icons.close, size: 20), tooltip: l10n.closeAction, onPressed: () => Navigator.of(context).pop()),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Row(
              children: [
                Text(l10n.aiPeriodLabel, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary(context))),
                const SizedBox(width: 8),
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _buildPeriodChip(7, l10n.periodDays('7')),
                      _buildPeriodChip(14, l10n.periodDays('14')),
                      _buildPeriodChip(30, l10n.periodDays('30')),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          const Divider(height: 1),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.aiAccent))
                : _insight == null
                    ? Center(child: Text(l10n.aiInsufficientData, style: AppTypography.body(fontSize: 13, color: AppColors.textSecondary(context))))
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildHeroCard(context, l10n),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _buildBentoCard(l10n.aiFatCardTitle, _insight!.fatInsight, AppColors.fat, Icons.opacity)),
                                const SizedBox(width: 10),
                                Expanded(child: _buildBentoCard(l10n.aiProteinCardTitle, _insight!.proteinInsight, AppColors.protein, Icons.fitness_center)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _buildBentoCard(l10n.aiFiberCardTitle, _insight!.fiberInsight, AppColors.carbs, Icons.eco_rounded)),
                                const SizedBox(width: 10),
                                Expanded(child: _buildBentoCard(l10n.aiSodiumCardTitle, _insight!.sodiumInsight, AppColors.caloriesFlame, Icons.shield_outlined)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            VeAiInsightCard(
                              padding: const EdgeInsets.all(14),
                              borderRadius: 16,
                              leadingIcon: Icons.front_hand_outlined,
                              title: l10n.aiHandMenuTitle,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(l10n.aiHandMenuSubtitle, style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context))),
                                  const SizedBox(height: 6),
                                  ..._buildBulletItems(_insight!.visualHandMenu, aiText),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            _buildSwapsCard(l10n),
                            if (!_isPersonalizedAi) ...[
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  key: const Key('diet_advisor_llm_button'),
                                  onPressed: _isRefreshing ? null : () => _loadInsight(forceRefresh: true, useLlm: true),
                                  icon: const Icon(Icons.auto_awesome, size: 18),
                                  label: Text(l10n.aiPersonalizedSummaryAction),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: aiText,
                                    side: const BorderSide(color: AppColors.aiAccent),
                                    minimumSize: const Size.fromHeight(44),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodChip(int days, String label) {
    final isSelected = _selectedDays == days;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) {
        if (_selectedDays != days) { setState(() => _selectedDays = days); _loadInsight(); }
      },
      selectedColor: AppColors.aiAccent,
      backgroundColor: AppColors.surfaceSubtle(context),
      labelStyle: AppTypography.body(fontSize: 11, fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500, color: isSelected ? Colors.white : AppColors.textSecondary(context)),
      side: BorderSide(color: isSelected ? AppColors.aiAccent : AppColors.border(context)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      visualDensity: VisualDensity.compact,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
    );
  }

  Widget _buildHeroCard(BuildContext context, AppLocalizations l10n) {
    return VeAiInsightCard(
      padding: const EdgeInsets.all(14),
      borderRadius: 16,
      leadingIcon: Icons.psychology_outlined,
      title: l10n.aiSummaryHeader,
      trailing: Text(
        _isPersonalizedAi ? l10n.periodDays('${_insight!.daysAnalyzed}') : l10n.aiLocalDiagnosisBadge,
        style: AppTypography.numeric(fontSize: 11, color: AppColors.textMuted(context)),
      ),
      child: Text(_insight!.generalSummary, style: AppTypography.body(fontSize: 12, height: 1.4, color: AppColors.textPrimary(context), fontWeight: FontWeight.w500)),
    );
  }

  Widget _buildBentoCard(String title, String content, Color color, IconData icon) {
    final isDark = AppColors.isDark(context);
    final labelColor = AppColors.textForAccent(context, color);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.surfaceSubtle(context), borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withValues(alpha: isDark ? 0.30 : 0.22))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 15, color: labelColor),
            const SizedBox(width: 6),
            Expanded(child: Text(title, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w700, color: labelColor, letterSpacing: 0.2))),
          ]),
          const SizedBox(height: 6),
          Text(content, style: AppTypography.body(fontSize: 11, height: 1.35, color: AppColors.textPrimary(context))),
        ],
      ),
    );
  }

  Widget _buildSwapsCard(AppLocalizations l10n) {
    final isDark = AppColors.isDark(context);
    final labelColor = AppColors.textForAccent(context, AppColors.protein);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.surfaceSubtle(context), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.protein.withValues(alpha: isDark ? 0.30 : 0.22))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.swap_horiz_rounded, size: 15, color: labelColor),
            const SizedBox(width: 6),
            Expanded(child: Text(l10n.aiSwapsTitle, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w700, color: labelColor, letterSpacing: 0.2))),
          ]),
          const SizedBox(height: 2),
          Text(l10n.aiSwapsSubtitle, style: AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context))),
          const SizedBox(height: 6),
          ..._buildBulletItems(_insight!.suggestedSwaps, labelColor),
        ],
      ),
    );
  }

  List<Widget> _buildBulletItems(List<String> items, Color dotColor) {
    return items.map((it) => Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(margin: const EdgeInsets.only(top: 5, right: 8), width: 5, height: 5, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
          Expanded(child: Text(it, style: AppTypography.body(fontSize: 11, height: 1.35, color: AppColors.textPrimary(context)))),
        ],
      ),
    )).toList();
  }
}
