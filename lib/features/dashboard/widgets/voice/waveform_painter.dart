import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

/// Paints symmetric pill-shaped rounded vertical waveform bars.
class WaveformPainter extends CustomPainter {
  final List<double> samples;
  final Color activeColor;
  final Color idleColor;
  final bool isActive;
  final bool calmStatic;

  const WaveformPainter({
    required this.samples,
    required this.activeColor,
    required this.idleColor,
    required this.isActive,
    this.calmStatic = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || samples.isEmpty) return;

    final barCount = samples.length;
    final slotWidth = size.width / barCount;
    final barWidth = math.min(4.0, math.max(2.0, slotWidth * 0.52));
    final minHeight = math.min(6.0, size.height);
    final maxHeight = math.max(minHeight, size.height - 4.0);
    final centerY = size.height / 2;
    final radius = Radius.circular(barWidth / 2);

    final paint = Paint()
      ..color = isActive ? activeColor : idleColor.withValues(alpha: 0.45)
      ..style = PaintingStyle.fill;

    for (int i = 0; i < barCount; i++) {
      final raw = calmStatic
          ? (isActive ? 0.28 + (i % 3) * 0.12 : 0.12)
          : samples[i].clamp(0.0, 1.0);
      final barHeight = minHeight + (raw * (maxHeight - minHeight));
      final centerX = (i + 0.5) * slotWidth;
      final rect = Rect.fromCenter(
        center: Offset(centerX, centerY),
        width: barWidth,
        height: barHeight,
      );
      canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), paint);
    }
  }

  @override
  bool shouldRepaint(covariant WaveformPainter oldDelegate) {
    if (oldDelegate.isActive != isActive ||
        oldDelegate.calmStatic != calmStatic ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.idleColor != idleColor ||
        oldDelegate.samples.length != samples.length) {
      return true;
    }
    if (calmStatic) return false;
    for (int i = 0; i < samples.length; i++) {
      if ((oldDelegate.samples[i] - samples[i]).abs() > 0.005) return true;
    }
    return false;
  }
}

/// Accessible, repaint-isolated waveform strip that honors `disableAnimations`.
class WavelogsWaveform extends StatelessWidget {
  final List<double> samples;
  final bool isActive;
  final String semanticLabel;
  final double height;

  const WavelogsWaveform({
    super.key,
    required this.samples,
    required this.isActive,
    required this.semanticLabel,
    this.height = 52.0,
  });

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: semanticLabel,
      child: RepaintBoundary(
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: CustomPaint(
            painter: WaveformPainter(
              samples: samples,
              activeColor: AppColors.aiAccent,
              idleColor: AppColors.textMuted(context),
              isActive: isActive,
              calmStatic: disableAnimations,
            ),
          ),
        ),
      ),
    );
  }
}
