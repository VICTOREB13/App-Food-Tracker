import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/features/food_entry/models/food_item.dart';
import 'package:food_tracker/features/food_entry/services/atwater_validator.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_ai_validation_chips.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_reasoning_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';

/// Parsed AI telemetry and Decision Gate metadata stored inside `aiBreakdownJson`.
class MealTelemetry {
  final String? modelUsed;
  final bool isFallback;
  final String? thinkingLevel;
  final String? reasoning;
  final bool decisionGateFailOpen;
  final String? decisionGateReason;

  const MealTelemetry({
    this.modelUsed,
    this.isFallback = false,
    this.thinkingLevel,
    this.reasoning,
    this.decisionGateFailOpen = false,
    this.decisionGateReason,
  });

  static String? _cleanJsonObject(String raw) {
    var c = raw.trim();
    if (c.isEmpty) return null;
    final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)\s*```').firstMatch(c);
    if (fence != null) c = fence.group(1)!.trim();
    final start = c.indexOf('{');
    final end = c.lastIndexOf('}');
    if (start != -1 && end > start) c = c.substring(start, end + 1).trim();
    return c;
  }

  static String? _nonEmpty(Object? value) {
    final text = value?.toString().trim();
    return (text != null && text.isNotEmpty) ? text : null;
  }

  /// Safely parses model, reasoning, and Decision Gate fields from raw JSON.
  static MealTelemetry parse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const MealTelemetry();
    try {
      final cleaned = _cleanJsonObject(raw);
      if (cleaned == null) return const MealTelemetry();
      final decoded = json.decode(cleaned);
      if (decoded is! Map<String, dynamic>) return const MealTelemetry();

      var reasoning = _nonEmpty(decoded['razonamiento_volumetrico'] ?? decoded['reasoning']);
      var gateFailOpen = decoded['decision_gate_fail_open'] == true ||
          decoded['decisionGateFailOpen'] == true;
      var gateReason = _nonEmpty(decoded['decision_gate_reason'] ?? decoded['decisionGateReason']);

      final nestedRaw = decoded['rawJson']?.toString();
      if (nestedRaw != null && (reasoning == null || !gateFailOpen || gateReason == null)) {
        final nestedCleaned = _cleanJsonObject(nestedRaw);
        if (nestedCleaned != null) {
          try {
            final nested = json.decode(nestedCleaned);
            if (nested is Map<String, dynamic>) {
              reasoning ??= _nonEmpty(nested['razonamiento_volumetrico'] ?? nested['reasoning']);
              if (!gateFailOpen) {
                gateFailOpen = nested['decision_gate_fail_open'] == true ||
                    nested['decisionGateFailOpen'] == true;
              }
              gateReason ??=
                  _nonEmpty(nested['decision_gate_reason'] ?? nested['decisionGateReason']);
            }
          } catch (_) {}
        }
      }

      return MealTelemetry(
        modelUsed: _nonEmpty(decoded['model_used'] ?? decoded['modelUsed']),
        isFallback: decoded['is_fallback'] == true || decoded['isFallback'] == true,
        thinkingLevel: _nonEmpty(decoded['thinking_level'] ?? decoded['thinkingLevel']),
        reasoning: reasoning,
        decisionGateFailOpen: gateFailOpen,
        decisionGateReason: gateReason,
      );
    } catch (_) {
      return const MealTelemetry();
    }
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
    final showCard = hasReasoning || hasMargin || atwaterWarnings.isNotEmpty || decisionGateFailOpen;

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
              atwaterWarnings: atwaterWarnings,
              titleOverride: l10n.aiVolumetricReasoningTitle,
              atwaterTitleOverride: l10n.aiAtwaterWarningTitle,
            ),
          ),
      ],
    );
  }
}
