import 'package:material_ui/material_ui.dart';

/// Microinteraction widget providing elastic scale feedback on tap press.
class VeBounceable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scaleFactor;
  final Duration duration;
  final Curve curve;
  final HitTestBehavior behavior;

  const VeBounceable({
    super.key,
    required this.child,
    this.onTap,
    this.scaleFactor = 0.96,
    this.duration = const Duration(milliseconds: 110),
    this.curve = Curves.easeInOut,
    this.behavior = HitTestBehavior.opaque,
  });

  @override
  State<VeBounceable> createState() => _VeBounceableState();
}

class _VeBounceableState extends State<VeBounceable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      reverseDuration: widget.duration,
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: widget.scaleFactor,
    ).animate(CurvedAnimation(parent: _controller, curve: widget.curve));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    if (widget.onTap != null && !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward();
    }
  }

  void _onTapUp(TapUpDetails details) {
    if (widget.onTap != null) {
      if (MediaQuery.disableAnimationsOf(context)) {
        if (_controller.value != 0.0) _controller.reset();
      } else {
        _controller.reverse();
      }
      widget.onTap!();
    }
  }

  void _onTapCancel() {
    if (widget.onTap != null) {
      if (MediaQuery.disableAnimationsOf(context)) {
        if (_controller.value != 0.0) _controller.reset();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isInteractive = widget.onTap != null;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: isInteractive,
      enabled: isInteractive,
      onTap: isInteractive ? widget.onTap : null,
      child: MouseRegion(
        cursor: isInteractive ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: widget.behavior,
          excludeFromSemantics: true,
          onTapDown: _onTapDown,
          onTapUp: _onTapUp,
          onTapCancel: _onTapCancel,
          child: disableAnimations
              ? widget.child
              : AnimatedBuilder(
                  animation: _scaleAnimation,
                  builder: (context, child) => Transform.scale(
                    scale: _scaleAnimation.value,
                    child: child,
                  ),
                  child: widget.child,
                ),
        ),
      ),
    );
  }
}
