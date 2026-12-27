import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/ai/ai_fallback_reason.dart';
import 'package:food_tracker/core/services/ai/decision_gate_reason.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Renders self-validation chips displaying the AI model's estimated confidence
/// percentage, caloric error margin, and active model telemetry.
class MealAiValidationChips extends StatelessWidget {
  final int? confidencePercentage;
  final int? calorieErrorMargin;
  final bool isPartial;
  final String? modelUsed;
  final bool isFallback;
  final String? fallbackReason;
  final String? thinkingLevel;
  final bool decisionGateFailOpen;
  final String? decisionGateReason;
  final String? decisionGateFallbackLabel;

  const MealAiValidationChips({
    super.key,
    this.confidencePercentage,
    this.calorieErrorMargin,
    this.isPartial = false,
    this.modelUsed,
    this.isFallback = false,
    this.fallbackReason,
    this.thinkingLevel,
    this.decisionGateFailOpen = false,
    this.decisionGateReason,
    this.decisionGateFallbackLabel,
  });

  Color _resolveConfidenceColor(int percentage) {
    if (percentage >= 85) {
      return AppColors.success;
    }
    if (percentage >= 70) {
      return AppColors.carbs;
    }
    return AppColors.caloriesFlame;
  }

  String _formatTelemetry(AppLocalizations l10n) {
    final raw = (modelUsed ?? '').replaceAll('models/', '');
    if (raw.isEmpty) {
      return '';
    }

    const knownNames = <String, String>{
      'gemini-2.5-flash': 'Gemini 2.5 Flash',
      'gemini-2.5-pro': 'Gemini 2.5 Pro',
      'gemini-3.5-flash-lite': 'Gemini 3.5 Flash-Lite',
      'gemini-3.6-flash': 'Gemini 3.6 Flash',
      'gemini-3.1-pro': 'Gemini 3.1 Pro',
      'gemini-3.1-pro-preview': 'Gemini 3.1 Pro',
      'gemini-3.8-flash': 'Gemini 3.8 Flash',
      'gemini-4-flash': 'Gemini 4 Flash',
      'gemini-4-pro': 'Gemini 4 Pro',
    };

    String formatSegment(String seg) =>
        knownNames[seg.toLowerCase()] ??
        seg
            .split('-')
            .map((p) => p.isEmpty
                ? ''
                : (p.toLowerCase() == 'gpt'
                    ? 'GPT'
                    : '${p[0].toUpperCase()}${p.substring(1)}'))
            .join(' ');

    String name;
    final directKnown = knownNames[raw.toLowerCase()];
    if (directKnown != null) {
      name = directKnown;
    } else if (raw.contains('/')) {
      final parts = raw.split('/').where((p) => p.trim().isNotEmpty).toList();
      if (parts.length >= 2) {
        final providerSeg = parts.first.toLowerCase() == 'openai'
            ? 'OpenAI'
            : formatSegment(parts.first);
        final modelSeg = formatSegment(parts.skip(1).join(' '));
        name = '$providerSeg · $modelSeg';
      } else {
        name = formatSegment(parts.isNotEmpty ? parts.first : raw);
      }
    } else {
      name = formatSegment(raw);
    }

    final base = isFallback ? l10n.aiFallbackLabel(name) : name;
    final normLevel = thinkingLevel?.toUpperCase().trim();
    if (normLevel != null && normLevel.isNotEmpty && normLevel != 'OFF') {
      final effort = switch (normLevel) {
        'XHIGH' => l10n.aiEffortVeryHigh,
        'HIGH' => l10n.aiEffortHigh,
        'LOW' => l10n.aiEffortLow,
        'MINIMAL' => l10n.aiEffortMinimal,
        'AUTO' => l10n.aiEffortAuto,
        _ => l10n.aiEffortMedium,
      };
      return l10n.aiEffortBadge(base, effort);
    }
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final hasTelemetry = modelUsed != null && modelUsed!.isNotEmpty;
    final hasMargin = calorieErrorMargin != null && calorieErrorMargin! > 0;
    if (confidencePercentage == null &&
        !hasMargin &&
        !isPartial &&
        !hasTelemetry &&
        !decisionGateFailOpen) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context);
    final isDark = AppColors.isDark(context);
    final isEn = (Localizations.maybeLocaleOf(context)?.languageCode ?? 'es')
        .toLowerCase()
        .startsWith('en');
    final formattedFallbackReason =
        AiFallbackReason.formatForDisplay(fallbackReason, isEn: isEn);
    final fallbackTooltip = (isFallback &&
            formattedFallbackReason != null &&
            formattedFallbackReason.isNotEmpty)
        ? '${l10n.aiFallbackModelTooltip} ($formattedFallbackReason)'
        : l10n.aiFallbackModelTooltip;
    final trimmedGateReason =
        DecisionGateReason.formatForDisplay(decisionGateReason, isEn: isEn);
    final gateTooltip = (trimmedGateReason != null && trimmedGateReason.isNotEmpty)
        ? (isEn ? 'Pre-gate skipped: $trimmedGateReason' : 'Gate omitido: $trimmedGateReason')
        : (isEn
            ? 'Pre-gate unavailable; standard level used.'
            : 'Gate no disponible; se usó nivel estándar.');

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (hasTelemetry)
          _buildChip(
            icon: isFallback ? Icons.alt_route_rounded : Icons.auto_awesome,
            label: _formatTelemetry(l10n),
            tooltip: isFallback ? fallbackTooltip : l10n.aiActiveModelTooltip,
            color: isFallback ? AppColors.caloriesFlame : AppColors.aiText(context),
            backgroundColor: isFallback
                ? AppColors.caloriesFlame.withValues(alpha: isDark ? 0.14 : 0.08)
                : AppColors.aiSurface(context),
            borderColor: isFallback
                ? AppColors.caloriesFlame.withValues(alpha: isDark ? 0.35 : 0.22)
                : AppColors.aiBorder(context),
          ),
        if (isPartial)
          _buildChip(
            icon: Icons.warning_amber_rounded,
            label: l10n.aiPartialAnalysis,
            tooltip: l10n.aiPartialTooltip,
            color: AppColors.caloriesFlame,
            backgroundColor: AppColors.caloriesFlame.withValues(alpha: isDark ? 0.14 : 0.08),
            borderColor: AppColors.caloriesFlame.withValues(alpha: isDark ? 0.35 : 0.22),
          ),
        if (confidencePercentage != null)
          _buildChip(
            icon: Icons.verified_outlined,
            label: l10n.confidenceCertaintyLabel('$confidencePercentage'),
            tooltip: l10n.visualConfidenceTooltip('$confidencePercentage'),
            color: _resolveConfidenceColor(confidencePercentage!),
            backgroundColor:
                _resolveConfidenceColor(confidencePercentage!).withValues(alpha: isDark ? 0.14 : 0.08),
            borderColor:
                _resolveConfidenceColor(confidencePercentage!).withValues(alpha: isDark ? 0.35 : 0.22),
          ),
        if (hasMargin)
          _buildChip(
            icon: Icons.tune,
            label: '±$calorieErrorMargin kcal',
            tooltip: l10n.calorieErrorMarginTooltip('$calorieErrorMargin'),
            color: AppColors.portion,
            backgroundColor: AppColors.portion.withValues(alpha: isDark ? 0.14 : 0.08),
            borderColor: AppColors.portion.withValues(alpha: isDark ? 0.35 : 0.22),
          ),
        if (decisionGateFailOpen)
          _buildChip(
            icon: Icons.info_outline_rounded,
            label: decisionGateFallbackLabel ?? (isEn ? 'AUTO → fallback' : 'Gate omitido'),
            tooltip: gateTooltip,
            color: AppColors.textSecondary(context),
            backgroundColor: AppColors.surfaceSubtle(context),
            borderColor: AppColors.border(context),
          ),
      ],
    );
  }

  Widget _buildChip({
    required IconData icon,
    required String label,
    required String tooltip,
    required Color color,
    required Color backgroundColor,
    required Color borderColor,
  }) {
    return Tooltip(
      message: tooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: AppTypography.body(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                  letterSpacing: 0.1,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
