import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/theme.dart';

/// Confirms a success on the thing that succeeded: one small scale pulse, a
/// ring that expands and fades, and a haptic tap.
///
/// It plays when [trigger] changes to a value that is neither null nor false,
/// so a `bool` flag or the id of the last thing sent both work. It never plays
/// on first build, and going back to null or false is silent. Change the
/// trigger only once the server has confirmed; the pulse means "done".
///
/// Under reduced motion only the haptic remains. The pulse is not announced:
/// pair it with visible text. The ring paints outside the child without
/// changing layout, so leave about 12 of free space around it.
class SuccessPulse extends StatefulWidget {
  const SuccessPulse({
    super.key,
    required this.trigger,
    required this.child,
    this.color = AppColors.safe,
    this.borderRadius = AppBorderRadius.control,
    this.haptic = true,
  });

  final Object? trigger;
  final Widget child;

  /// Ring colour.
  final Color color;

  /// The child's shape; use [AppBorderRadius.pill] for a circle.
  final BorderRadius borderRadius;
  final bool haptic;

  @override
  State<SuccessPulse> createState() => _SuccessPulseState();
}

class _SuccessPulseState extends State<SuccessPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.pulse,
  );

  late final Animation<double> _scale =
      TweenSequence<double>(<TweenSequenceItem<double>>[
        TweenSequenceItem<double>(
          tween: Tween<double>(begin: 1, end: 1.035)
              .chain(CurveTween(curve: AppMotion.enter)),
          weight: 35,
        ),
        TweenSequenceItem<double>(
          tween: Tween<double>(begin: 1.035, end: 1)
              .chain(CurveTween(curve: AppMotion.change)),
          weight: 65,
        ),
      ]).animate(_controller);

  @override
  void didUpdateWidget(SuccessPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    final Object? trigger = widget.trigger;
    if (trigger == oldWidget.trigger || trigger == null || trigger == false) {
      return;
    }
    if (widget.haptic) HapticFeedback.mediumImpact();
    if (!AppMotion.reduced(context)) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: SuccessRingPainter(
        progress: _controller,
        color: widget.color,
        borderRadius: widget.borderRadius,
      ),
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}

/// Paints the expanding ring. Public so tests can read [progress].
class SuccessRingPainter extends CustomPainter {
  SuccessRingPainter({
    required this.progress,
    required this.color,
    required this.borderRadius,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final BorderRadius borderRadius;

  static const double _reach = 14;

  @override
  void paint(Canvas canvas, Size size) {
    if (!progress.isAnimating) return;
    final double t = AppMotion.enter.transform(progress.value);
    canvas.drawRRect(
      borderRadius.toRRect(Offset.zero & size).inflate(2 + _reach * t),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 - 2 * t
        ..color = color.withValues(alpha: 1 - progress.value),
    );
  }

  @override
  bool shouldRepaint(SuccessRingPainter old) =>
      old.color != color ||
      old.borderRadius != borderRadius ||
      old.progress != progress;
}
