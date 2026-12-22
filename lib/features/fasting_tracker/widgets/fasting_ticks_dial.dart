import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

/// Compact radial fasting dial rendering 24 clock ticks, an inner progress arc,
/// and a centered status icon.
class FastingTicksDial extends StatelessWidget {
  final double size;
  final double progress;
  final Color activeColor;
  final Color trackColor;
  final IconData icon;
  final bool isActive;

  const FastingTicksDial({
    super.key,
    this.size = 56,
    required this.progress,
    required this.activeColor,
    required this.trackColor,
    required this.icon,
    this.isActive = true,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        size: Size(size, size),
        painter: FastingTicksPainter(
          progress: progress,
          activeColor: activeColor,
          trackColor: trackColor,
          isActive: isActive,
        ),
        child: Center(
          child: Icon(
            icon,
            size: size * 0.36,
            color: isActive ? activeColor : AppColors.textMuted(context),
          ),
        ),
      ),
    );
  }
}

/// CustomPainter for the 24-tick perimeter dial and subtle inner progress arc.
class FastingTicksPainter extends CustomPainter {
  static const int tickCount = 24;

  final double progress;
  final Color activeColor;
  final Color trackColor;
  final bool isActive;

  const FastingTicksPainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
    this.isActive = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = math.min(size.width, size.height) / 2;
    if (maxRadius <= 0) return;

    final clamped =
        isActive ? (progress.isFinite ? progress.clamp(0.0, 1.0) : 0.0) : 0.0;
    final activeTicks = isActive ? (clamped * tickCount).round() : 0;

    final outerRadius = math.max(0.0, maxRadius - 1.0);
    final cardinalLength = math.min(6.0, outerRadius * 0.22);
    final minorLength = math.min(3.5, outerRadius * 0.13);
    const arcStrokeWidth = 2.5;
    final innerArcRadius = outerRadius - cardinalLength - 3.5;

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < tickCount; i++) {
      final isCardinal = i % 6 == 0;
      final angle = -math.pi / 2 + (i * 2 * math.pi / tickCount);
      final cosA = math.cos(angle);
      final sinA = math.sin(angle);
      final innerR = outerRadius - (isCardinal ? cardinalLength : minorLength);
      final paint = (i < activeTicks ? activePaint : trackPaint)
        ..strokeWidth = isCardinal ? 2.0 : 1.2;

      canvas.drawLine(
        Offset(center.dx + cosA * innerR, center.dy + sinA * innerR),
        Offset(center.dx + cosA * outerRadius, center.dy + sinA * outerRadius),
        paint,
      );
    }

    if (innerArcRadius > 0) {
      final innerTrackPaint = Paint()
        ..color = trackColor.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = arcStrokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawCircle(center, innerArcRadius, innerTrackPaint);

      if (clamped > 0) {
        final arcPaint = Paint()
          ..color = activeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = arcStrokeWidth
          ..strokeCap = StrokeCap.round;
        final rect = Rect.fromCircle(center: center, radius: innerArcRadius);
        canvas.drawArc(
          rect,
          -math.pi / 2,
          clamped * 2 * math.pi,
          false,
          arcPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant FastingTicksPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.isActive != isActive;
  }
}
