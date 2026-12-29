import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';
import 'package:food_tracker/core/ui/components/ve_loading_ring.dart';
import 'package:food_tracker/features/dashboard/widgets/voice/waveform_painter.dart';

/// Top drag handle and lavender header row for [WavelogsBottomSheet].
class WavelogsSheetHeader extends StatelessWidget {
  final String title;
  final String closeTooltip;
  final VoidCallback onClose;

  const WavelogsSheetHeader({
    super.key,
    required this.title,
    required this.closeTooltip,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final aiText = AppColors.aiText(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border(context),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.aiSurface(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.aiBorder(context)),
              ),
              child: Icon(Icons.mic_none, color: aiText, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.display(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary(context),
                ),
              ),
            ),
            SizedBox(
              width: 48,
              height: 48,
              child: IconButton(
                icon: const Icon(Icons.close),
                tooltip: closeTooltip,
                onPressed: onClose,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Lavender status card displaying the live chronometer, waveform bars, and
/// an optional honest fallback notice when native capture is unavailable.
class WavelogsWaveformCard extends StatelessWidget {
  final String statusText;
  final String? elapsedLabel;
  final ValueListenable<Duration>? elapsedListenable;
  final String Function(Duration)? elapsedFormatter;
  final bool isRecording;
  final List<double>? samples;
  final ValueListenable<List<double>>? samplesListenable;
  final String? fallbackNotice;

  const WavelogsWaveformCard({
    super.key,
    required this.statusText,
    this.elapsedLabel,
    this.elapsedListenable,
    this.elapsedFormatter,
    required this.isRecording,
    this.samples,
    this.samplesListenable,
    this.fallbackNotice,
  });

  @override
  Widget build(BuildContext context) {
    final aiText = AppColors.aiText(context);
    final chronoStyle = AppTypography.numeric(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: isRecording ? aiText : AppColors.textPrimary(context),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.aiSurface(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.aiBorder(context)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      statusText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isRecording
                            ? aiText
                            : AppColors.textSecondary(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (elapsedListenable != null)
                    ValueListenableBuilder<Duration>(
                      valueListenable: elapsedListenable!,
                      builder: (_, value, __) => Text(
                        (elapsedFormatter ?? (d) => '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}')(value),
                        key: const Key('wavelogs_chronometer'),
                        style: chronoStyle,
                      ),
                    )
                  else
                    Text(
                      elapsedLabel ?? '00:00',
                      key: const Key('wavelogs_chronometer'),
                      style: chronoStyle,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (samplesListenable != null)
                ValueListenableBuilder<List<double>>(
                  valueListenable: samplesListenable!,
                  builder: (_, current, __) => WavelogsWaveform(
                    samples: current,
                    isActive: isRecording,
                    semanticLabel: statusText,
                    height: 48,
                  ),
                )
              else
                WavelogsWaveform(
                  samples: samples ?? const <double>[],
                  isActive: isRecording,
                  semanticLabel: statusText,
                  height: 48,
                ),
            ],
          ),
        ),
        if (fallbackNotice != null) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 16,
                color: AppColors.textSecondary(context),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  fallbackNotice!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(
                    fontSize: 11,
                    color: AppColors.textSecondary(context),
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Primary record/stop toggle pill button.
class WavelogsRecordButton extends StatelessWidget {
  final bool isRecording;
  final bool isProcessing;
  final String label;
  final VoidCallback onPressed;

  const WavelogsRecordButton({
    super.key,
    required this.isRecording,
    required this.isProcessing,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final color = isRecording ? AppColors.primary : AppColors.aiText(context);
    return SizedBox(
      height: 48,
      child: OutlinedButton.icon(
        key: const Key('wavelogs_record_toggle_button'),
        onPressed: isProcessing ? null : onPressed,
        icon: Icon(isRecording ? Icons.stop_rounded : Icons.mic_none_rounded, size: 20),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: isRecording ? AppColors.primary : AppColors.aiBorder(context)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}

/// Bottom cancel and AI analyze action bar.
class WavelogsActionBar extends StatelessWidget {
  final String cancelLabel;
  final String analyzeLabel;
  final bool isProcessing;
  final VoidCallback onCancel;
  final VoidCallback onAnalyze;

  const WavelogsActionBar({
    super.key,
    required this.cancelLabel,
    required this.analyzeLabel,
    required this.isProcessing,
    required this.onCancel,
    required this.onAnalyze,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        TextButton(
          onPressed: onCancel,
          style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
          child: Text(
            cancelLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.body(color: AppColors.textSecondary(context)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ElevatedButton(
            onPressed: isProcessing ? null : onAnalyze,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 48),
              backgroundColor: AppColors.aiFill,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: isProcessing
                ? const VeLoadingRing(size: 18, strokeWidth: 2.2, color: Colors.white)
                : Text(
                    analyzeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(fontWeight: FontWeight.w700, color: Colors.white),
                  ),
          ),
        ),
      ],
    );
  }
}
