import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:food_tracker/core/di/service_registry.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_card.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'fasting_tracker.controller.dart';
import 'fasting_tracker.model.dart';
import 'widgets/fasting_session_dialogs.dart';
import 'widgets/fasting_ticks_dial.dart';

/// Bento Card displaying intermittent fasting progress, ketosis phases,
/// and interactive session controls (< 300 LoC budget).
class FastingTrackerView extends StatefulWidget {
  final FastingTrackerController? controller;

  const FastingTrackerView({super.key, this.controller});

  @override
  State<FastingTrackerView> createState() => _FastingTrackerViewState();
}

class _FastingTrackerViewState extends State<FastingTrackerView> {
  late final FastingTrackerController _controller;
  FastingProtocol _selectedProtocol = FastingProtocol.sixteenEight;
  bool _isManuallyExpanded = false;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ??
        resolveService<FastingTrackerController>(() => FastingTrackerController.instance);
    _controller.loadActiveFast();
  }

  Future<void> _showStartFastDialog() async {
    final protocol = await showStartFastingDialog(context, initialProtocol: _selectedProtocol);
    if (protocol == null || !mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _selectedProtocol = protocol;
      _isManuallyExpanded = true;
    });
    _controller.startFast(protocol: protocol);
  }

  Future<void> _confirmStopFast() async {
    final confirmed = await showConfirmStopFastingDialog(
      context,
      formattedDuration: _controller.fastingDurationFormatted,
    );
    if (confirmed != true || !mounted) return;
    HapticFeedback.mediumImpact();
    setState(() => _isManuallyExpanded = false);
    _controller.stopActiveFast();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => AnimatedSize(
        duration: disableAnim ? Duration.zero : const Duration(milliseconds: 240),
        curve: Curves.easeInOut,
        child: (_controller.isFastingActive || _isManuallyExpanded)
            ? _buildExpandedCard(context, _controller.isFastingActive)
            : _buildCompactCard(context),
      ),
    );
  }

  Widget _buildCompactCard(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final accentText = AppColors.textForAccent(context, AppColors.primary);
    return VeCard(
      key: const Key('fasting_bento_compact_pill'),
      onTap: () => setState(() => _isManuallyExpanded = true),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.timer_outlined, size: 16, color: accentText),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.fasting.toUpperCase(), style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: AppColors.textSecondary(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 1),
                Text(l10n.noActiveFast, style: AppTypography.body(fontSize: 11, color: AppColors.textMuted(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            key: const Key('fasting_compact_start_button'),
            onTap: _showStartFastDialog,
            borderRadius: BorderRadius.circular(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l10n.startAction, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.bold, color: accentText)),
                      const SizedBox(width: 2),
                      Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: accentText),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpandedCard(BuildContext context, bool isActive) {
    final l10n = AppLocalizations.of(context);
    final progress = _controller.progressRatio;
    final isGoalReached = progress >= 1.0;
    final accent = isGoalReached ? AppColors.success : AppColors.primary;
    final accentText = AppColors.textForAccent(context, accent);
    final primaryText = AppColors.textForAccent(context, AppColors.primary);
    final statusLabel = isActive ? (isGoalReached ? l10n.goalReached : l10n.inProgress) : l10n.noActiveFastTitle;
    final dialSemantics = isActive
        ? '${l10n.fasting}, $statusLabel, ${_controller.fastingDurationFormatted}'
        : '${l10n.fasting}, $statusLabel';
    final subtitleText = isActive
        ? (isGoalReached
            ? l10n.goalExceededPercent('${(progress * 100).toInt()}')
            : l10n.remainingFastDuration(_controller.remainingDurationFormatted, '${_controller.targetHours.toInt()}'))
        : l10n.fastingStartTrackingPrompt;

    return VeCard(
      padding: const EdgeInsets.all(16),
      borderColor: isActive ? accent.withValues(alpha: 0.4) : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(context, l10n, isActive, primaryText, accent, accentText, statusLabel),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Semantics(
                label: dialSemantics,
                excludeSemantics: true,
                child: RepaintBoundary(
                  child: FastingTicksDial(
                    size: 56, progress: isActive ? progress : 0.0, activeColor: accent,
                    trackColor: AppColors.border(context).withValues(alpha: 0.55), isActive: isActive,
                    icon: isActive ? Icons.timer_outlined : Icons.hourglass_empty_rounded,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(isActive ? _controller.fastingDurationFormatted : l10n.noActiveFastTitle, style: AppTypography.numeric(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary(context))),
                    const SizedBox(height: 2),
                    Text(subtitleText, style: isActive ? AppTypography.numeric(fontSize: 11, color: AppColors.textSecondary(context)) : AppTypography.body(fontSize: 11, color: AppColors.textSecondary(context)), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isActive ? AppColors.surface(context) : AppColors.primaryFill,
                  foregroundColor: isActive ? primaryText : Colors.white,
                  side: isActive ? BorderSide(color: primaryText, width: 1.2) : BorderSide.none,
                  elevation: 0,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: isActive ? _confirmStopFast : _showStartFastDialog,
                child: Text(isActive ? l10n.finish : l10n.startAction, style: AppTypography.body(fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context, AppLocalizations l10n, bool isActive,
    Color primaryText, Color accent, Color accentText, String statusLabel,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Wrap(
            spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.timer_outlined, size: 14, color: isActive ? primaryText : AppColors.textSecondary(context)),
                  const SizedBox(width: 6),
                  Flexible(child: Text(l10n.fasting.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: isActive ? primaryText : AppColors.textSecondary(context)))),
                ],
              ),
              if (isActive) ...[
                _buildBadge(statusLabel, accent.withValues(alpha: 0.12), accentText, FontWeight.bold),
                _buildBadge(_controller.ketosisPhase.localizedLabel(l10n), AppColors.primary.withValues(alpha: 0.08), AppColors.textSecondary(context), FontWeight.w600),
              ],
            ],
          ),
        ),
        if (!isActive && _isManuallyExpanded)
          InkWell(
            onTap: () => setState(() => _isManuallyExpanded = false),
            borderRadius: BorderRadius.circular(6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l10n.collapseAction, style: AppTypography.body(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textMuted(context))),
                    const SizedBox(width: 2),
                    Icon(Icons.keyboard_arrow_up_rounded, size: 16, color: AppColors.textMuted(context)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBadge(String text, Color bg, Color fg, FontWeight weight) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: AppTypography.body(fontSize: 11, fontWeight: weight, color: fg)),
    );
  }
}
