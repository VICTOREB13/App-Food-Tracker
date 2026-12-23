import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/ai/decision_gate_reason.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/features/food_entry/services/atwater_validator.dart';

/// Collapsible Bento card surfacing AI volumetric reasoning, calorie margin,
/// Decision Gate fallback notices, and advisory Atwater calorie warnings.
class MealReasoningCard extends StatefulWidget {
  final String? reasoning;
  final int? calorieErrorMargin;
  final bool decisionGateFailOpen;
  final String? decisionGateReason;
  final List<AtwaterCheckResult> atwaterWarnings;
  final bool initiallyExpanded;
  final String? titleOverride;
  final String? atwaterTitleOverride;
  final String? gateNoticeOverride;

  const MealReasoningCard({
    super.key,
    this.reasoning,
    this.calorieErrorMargin,
    this.decisionGateFailOpen = false,
    this.decisionGateReason,
    this.atwaterWarnings = const [],
    this.initiallyExpanded = false,
    this.titleOverride,
    this.atwaterTitleOverride,
    this.gateNoticeOverride,
  });

  @override
  State<MealReasoningCard> createState() => _MealReasoningCardState();
}

class _MealReasoningCardState extends State<MealReasoningCard> {
  late bool _isExpanded;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initiallyExpanded;
  }

  void _toggle() => setState(() => _isExpanded = !_isExpanded);

  @override
  Widget build(BuildContext context) {
    final trimmedReasoning = widget.reasoning?.trim() ?? '';
    final hasReasoning = trimmedReasoning.isNotEmpty;
    final hasMargin = widget.calorieErrorMargin != null && widget.calorieErrorMargin! > 0;
    final hasAtwater = widget.atwaterWarnings.isNotEmpty;
    final hasGateFallback = widget.decisionGateFailOpen;
    if (!hasReasoning && !hasMargin && !hasAtwater && !hasGateFallback) return const SizedBox.shrink();

    final isEn = (Localizations.maybeLocaleOf(context)?.languageCode ?? 'es').toLowerCase().startsWith('en');
    final aiText = AppColors.aiText(context), aiBorder = AppColors.aiBorder(context);
    final title = widget.titleOverride ?? (isEn ? 'AI reasoning' : 'Razonamiento IA');
    final warnColor = AppColors.isDark(context) ? AppColors.carbs : const Color(0xFF92400E);

    return VeCard(
      padding: EdgeInsets.zero,
      backgroundColor: AppColors.aiSurface(context),
      borderColor: aiBorder,
      enableShadow: false,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppColors.cardRadius - 1),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(title, isEn, aiText, warnColor, hasAtwater, hasMargin),
            AnimatedCrossFade(
              firstChild: const SizedBox.shrink(),
              secondChild: ExcludeFocus(
                key: const Key('reasoning_details_exclude_focus'),
                excluding: !_isExpanded,
                child: _buildBody(
                  context, isEn, aiBorder, warnColor,
                  trimmedReasoning, hasReasoning, hasMargin, hasGateFallback, hasAtwater,
                ),
              ),
              crossFadeState: _isExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 200),
              sizeCurve: Curves.easeOutCubic,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    String title, bool isEn, Color aiText, Color warnColor, bool hasAtwater, bool hasMargin,
  ) {
    final semanticLabel = hasAtwater
        ? '$title, ${isEn ? 'calorie warning' : 'revisar calorías'}'
        : (hasMargin && !_isExpanded ? '$title, ±${widget.calorieErrorMargin} kcal' : title);
    return Semantics(
      button: true,
      expanded: _isExpanded,
      excludeSemantics: true,
      label: semanticLabel,
      onTap: _toggle,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _toggle,
          splashColor: AppColors.aiAccent.withValues(alpha: 0.14),
          highlightColor: AppColors.aiAccent.withValues(alpha: 0.06),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.psychology_outlined, size: 18, color: aiText),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: AppTypography.body(fontSize: 13, fontWeight: FontWeight.w700, color: aiText, letterSpacing: 0.2),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (hasAtwater) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.warning_amber_rounded, size: 16, color: warnColor),
                  ] else if (hasMargin && !_isExpanded) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '±${widget.calorieErrorMargin} kcal',
                        style: AppTypography.numeric(fontSize: 11, fontWeight: FontWeight.w600, color: aiText),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: _isExpanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.expand_more_rounded, size: 20, color: aiText),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, bool isEn, Color aiBorder, Color warnColor,
    String trimmedReasoning, bool hasReasoning, bool hasMargin,
    bool hasGateFallback, bool hasAtwater,
  ) {
    final textPrimary = AppColors.textPrimary(context);
    final textSecondary = AppColors.textSecondary(context);
    final isDark = AppColors.isDark(context);
    final trimmedGateReason =
        DecisionGateReason.formatForDisplay(widget.decisionGateReason, isEn: isEn) ?? '';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 1, thickness: 1, color: aiBorder),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasMargin)
                Wrap(
                  spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(Icons.tune, size: 14, color: AppColors.textForAccent(context, AppColors.portion)),
                    Text(
                      isEn ? 'Estimated margin: ±${widget.calorieErrorMargin} kcal' : 'Margen estimado: ±${widget.calorieErrorMargin} kcal',
                      style: AppTypography.numeric(fontSize: 12, fontWeight: FontWeight.w600, color: textSecondary),
                    ),
                  ],
                ),
              if (hasMargin && (hasGateFallback || hasReasoning || hasAtwater)) const SizedBox(height: 8),
              if (hasGateFallback) ...[
                _buildGateNotice(context, isEn, textSecondary, trimmedGateReason),
                if (hasReasoning || hasAtwater) const SizedBox(height: 8),
              ],
              if (hasReasoning) ...[
                Text(trimmedReasoning, style: AppTypography.body(fontSize: 13, height: 1.45, color: textPrimary)),
                if (hasAtwater) const SizedBox(height: 10),
              ],
              if (hasAtwater) _buildAtwaterSection(isEn, isDark, warnColor, textPrimary, textSecondary),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGateNotice(
    BuildContext context, bool isEn, Color textSecondary, String trimmedReason,
  ) {
    final notice = widget.gateNoticeOverride ??
        (isEn ? 'Pre-gate skipped: default analysis used.' : 'Gate omitido: se usó análisis estándar.');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Icons.info_outline_rounded, size: 15, color: textSecondary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  notice,
                  style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w600, color: textSecondary),
                ),
                if (trimmedReason.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(trimmedReason, style: AppTypography.body(fontSize: 11, color: textSecondary)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAtwaterSection(
    bool isEn, bool isDark, Color warnColor, Color textPrimary, Color textSecondary,
  ) {
    final header = widget.atwaterTitleOverride ??
        (isEn ? 'Check calories (Atwater)' : 'Revisar calorías (Atwater)');
    final footnote = isEn
        ? 'Advisory only. Your meal is saved unchanged.'
        : 'Aviso informativo. La comida se guarda sin cambios.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.carbs.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.carbs.withValues(alpha: isDark ? 0.35 : 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 15, color: warnColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  header,
                  style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.w700, color: warnColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final w in widget.atwaterWarnings)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                isEn
                    ? '${w.itemName}: ${w.reportedCalories.round()} kcal vs ${w.expectedCalories.round()} kcal expected'
                    : '${w.itemName}: ${w.reportedCalories.round()} kcal vs ${w.expectedCalories.round()} kcal estimadas',
                style: AppTypography.body(fontSize: 12, color: textPrimary),
              ),
            ),
          const SizedBox(height: 2),
          Text(footnote, style: AppTypography.body(fontSize: 11, color: textSecondary)),
        ],
      ),
    );
  }
}
