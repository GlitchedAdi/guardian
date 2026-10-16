import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// First-load reveal: children fade and rise in order on one controller,
/// each on its own [Interval] (a single timeline, not chained delays).
///
/// Runs once when first shown; skipped entirely under reduced motion.
class RevealSequence extends StatefulWidget {
  const RevealSequence({
    super.key,
    required this.children,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
  });

  final List<Widget> children;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  State<RevealSequence> createState() => _RevealSequenceState();
}

class _RevealSequenceState extends State<RevealSequence>
    with SingleTickerProviderStateMixin {
  static const double _rise = 12;

  late final AnimationController _controller;
  bool _started = false;

  int get _count => widget.children.length;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.emphasized + AppMotion.stagger * (_count - 1),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.reduced(context)) {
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

  Animation<double> _intervalFor(int index) {
    final double total = _controller.duration!.inMilliseconds.toDouble();
    final double start = AppMotion.stagger.inMilliseconds * index / total;
    final double end =
        (AppMotion.stagger.inMilliseconds * index +
                AppMotion.emphasized.inMilliseconds) /
            total;
    return CurvedAnimation(
      parent: _controller,
      curve: Interval(start, end.clamp(0.0, 1.0), curve: AppMotion.enter),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: widget.crossAxisAlignment,
      children: <Widget>[
        for (int i = 0; i < _count; i++)
          _RevealItem(animation: _intervalFor(i), child: widget.children[i]),
      ],
    );
  }
}

class _RevealItem extends StatelessWidget {
  const _RevealItem({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (BuildContext context, Widget? child) {
        return Opacity(
          opacity: animation.value,
          child: Transform.translate(
            offset: Offset(0, (1 - animation.value) * _RevealSequenceState._rise),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
