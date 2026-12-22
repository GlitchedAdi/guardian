import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// Uncovers [child] once, with a moving edge, when it first appears. For
/// things that arrive: a result, a new card, a pin's details.
///
/// The child has its full size from the first frame, so nothing around it
/// moves. Instant under reduced motion. Set [animate] to false for something
/// people see many times a day, such as each message in a conversation.
class WipeReveal extends StatefulWidget {
  const WipeReveal({
    super.key,
    required this.child,
    this.direction = AxisDirection.down,
    this.delay = Duration.zero,
    this.animate = true,
  });

  final Widget child;

  /// Where the edge travels to; `down` uncovers from the top.
  final AxisDirection direction;

  /// Keep it short: delay plus the wipe should stay within 400 ms.
  final Duration delay;
  final bool animate;

  @override
  State<WipeReveal> createState() => _WipeRevealState();
}

class _WipeRevealState extends State<WipeReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.delay + AppMotion.standard,
  );
  late final Animation<double> _progress = _controller.drive(
    CurveTween(
      curve: Interval(
        widget.delay.inMicroseconds / _controller.duration!.inMicroseconds,
        1,
        curve: AppMotion.enter,
      ),
    ),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!widget.animate || AppMotion.reduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WipeTransition(
    progress: _progress,
    direction: widget.direction,
    child: widget.child,
  );
}

/// The wipe itself, driven by [progress] from 0 (hidden) to 1 (all visible).
class WipeTransition extends StatelessWidget {
  const WipeTransition({
    super.key,
    required this.progress,
    required this.child,
    this.direction = AxisDirection.down,
  });

  final Animation<double> progress;
  final Widget child;
  final AxisDirection direction;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      child: child,
      builder: (BuildContext context, Widget? child) => ClipRect(
        clipper: _WipeClipper(progress.value, direction),
        // No clip once done, so focus rings and shadows can paint outside.
        clipBehavior: progress.value >= 1 ? Clip.none : Clip.hardEdge,
        child: child,
      ),
    );
  }
}

class _WipeClipper extends CustomClipper<Rect> {
  const _WipeClipper(this.progress, this.direction);

  final double progress;
  final AxisDirection direction;

  @override
  Rect getClip(Size size) {
    final double w = size.width * progress;
    final double h = size.height * progress;
    return switch (direction) {
      AxisDirection.down => Rect.fromLTWH(0, 0, size.width, h),
      AxisDirection.up => Rect.fromLTWH(0, size.height - h, size.width, h),
      AxisDirection.right => Rect.fromLTWH(0, 0, w, size.height),
      AxisDirection.left => Rect.fromLTWH(size.width - w, 0, w, size.height),
    };
  }

  @override
  bool shouldReclip(_WipeClipper old) =>
      old.progress != progress || old.direction != direction;
}
