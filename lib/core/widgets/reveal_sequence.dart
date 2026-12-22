import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'wipe_reveal.dart';

/// First-load reveal: children are wiped in from the top, in order, on one
/// controller. The whole sequence takes at most [total], however many
/// children there are, so the page is never held back by its own entrance.
///
/// Runs once when first shown; skipped entirely under reduced motion.
class RevealSequence extends StatefulWidget {
  const RevealSequence({
    super.key,
    required this.children,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
  });

  static const Duration total = Duration(milliseconds: 360);

  final List<Widget> children;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  State<RevealSequence> createState() => _RevealSequenceState();
}

class _RevealSequenceState extends State<RevealSequence>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: RevealSequence.total,
  );
  bool _started = false;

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

  Animation<double> _progressFor(int index) {
    final int total = RevealSequence.total.inMilliseconds;
    final int item = AppMotion.standard.inMilliseconds;
    // Long lists share the remaining time instead of running over it.
    final double step = math.min(
      AppMotion.stagger.inMilliseconds.toDouble(),
      (total - item) / math.max(1, widget.children.length - 1),
    );
    final double start = step * index;
    return _controller.drive(
      CurveTween(
        curve: Interval(
          start / total,
          math.min(1, (start + item) / total),
          curve: AppMotion.enter,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: widget.crossAxisAlignment,
      children: <Widget>[
        for (int i = 0; i < widget.children.length; i++)
          WipeTransition(progress: _progressFor(i), child: widget.children[i]),
      ],
    );
  }
}
