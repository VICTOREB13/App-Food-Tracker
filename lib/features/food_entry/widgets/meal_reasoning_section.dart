import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/models/meal_breakdown_codec.dart';
import 'package:food_tracker/features/food_entry/services/atwater_validator.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_ai_validation_chips.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_reasoning_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Parsed AI telemetry and Decision Gate metadata stored inside `aiBreakdownJson`.
class MealTelemetry {
  final String? modelUsed;
  final bool isFallback;
  final String? fallbackReason;
  final String? thinkingLevel;
  final String? reasoning;
  final bool decisionGateFailOpen;
  final String? decisionGateReason;

  const MealTelemetry({
    this.modelUsed,
    this.isFallback = false,
    this.fallbackReason,
    this.thinkingLevel,
    this.reasoning,
    this.decisionGateFailOpen = false,
    this.decisionGateReason,
  });

  /// Safely parses model, reasoning, and Decision Gate fields via [MealBreakdownCodec].
  static MealTelemetry parse(String? raw) {
    final t = MealBreakdownCodec.parseTelemetry(raw);
    return MealTelemetry(
      modelUsed: t.modelUsed,
      isFallback: t.isFallback,
      fallbackReason: t.fallbackReason,
      thinkingLevel: t.thinkingLevel,
      reasoning: t.reasoning,
      decisionGateFailOpen: t.decisionGateFailOpen,
      decisionGateReason: t.decisionGateReason,
    );
  }
}

/// Composes validation telemetry chips and the collapsible reasoning/Atwater card.
class MealReasoningSection extends StatelessWidget {
  final List<FoodItem> items;
  final int? confidencePercentage;
  final int? calorieErrorMargin;
  final bool isPartial;
  final String? modelUsed;
  final bool isFallback;
  final String? fallbackReason;
  final String? thinkingLevel;
  final String? reasoning;
  final bool decisionGateFailOpen;
  final String? decisionGateReason;

  const MealReasoningSection({
    super.key,
    required this.items,
    this.confidencePercentage,
    this.calorieErrorMargin,
    this.isPartial = false,
    this.modelUsed,
    this.isFallback = false,
    this.fallbackReason,
    this.thinkingLevel,
    this.reasoning,
    this.decisionGateFailOpen = false,
    this.decisionGateReason,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final atwaterWarnings = AtwaterValidator.validateItems(items);
    final hasReasoning = reasoning?.trim().isNotEmpty ?? false;
    final hasMargin = calorieErrorMargin != null && calorieErrorMargin! > 0;
    final hasFallbackReason = fallbackReason?.trim().isNotEmpty ?? false;
    final showCard = hasReasoning ||
        hasMargin ||
        atwaterWarnings.isNotEmpty ||
        decisionGateFailOpen ||
        hasFallbackReason;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MealAiValidationChips(
          confidencePercentage: confidencePercentage,
          calorieErrorMargin: calorieErrorMargin,
          isPartial: isPartial,
          modelUsed: modelUsed,
          isFallback: isFallback,
          fallbackReason: fallbackReason,
          thinkingLevel: thinkingLevel,
          decisionGateFailOpen: decisionGateFailOpen,
          decisionGateReason: decisionGateReason,
          decisionGateFallbackLabel: l10n.aiDecisionGateFallbackChip,
        ),
        if (showCard)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: MealReasoningCard(
              reasoning: reasoning,
              calorieErrorMargin: calorieErrorMargin,
              decisionGateFailOpen: decisionGateFailOpen,
              decisionGateReason: decisionGateReason,
              fallbackReason: fallbackReason,
              atwaterWarnings: atwaterWarnings,
              titleOverride: l10n.aiVolumetricReasoningTitle,
              atwaterTitleOverride: l10n.aiAtwaterWarningTitle,
              gateNoticeOverride: l10n.aiDecisionGateNotice,
            ),
          ),
      ],
    );
  }
}
