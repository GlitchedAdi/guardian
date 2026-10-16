import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// Draws the 2px Guardian-blue keyboard focus ring around [child], offset by a
/// small gap so it stays visible on filled surfaces (a ring drawn on the edge
/// of a blue button would disappear into it).
///
/// The ring shows only while something inside [child] has focus *and* the
/// app is in keyboard (traditional) highlight mode, so touch users never see
/// it. It is painted outside the child's bounds and does not change layout.
class FocusRing extends StatefulWidget {
  const FocusRing({
    super.key,
    required this.child,
    this.borderRadius = AppBorderRadius.control,
  });

  final Widget child;

  /// Radius of the child's shape; the ring follows it at the offset.
  final BorderRadius borderRadius;

  /// Space between the child's edge and the ring.
  static const double gap = 2;

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing> {
  bool _hasFocus = false;
  FocusHighlightMode _mode = FocusManager.instance.highlightMode;

  bool get _visible =>
      _hasFocus && _mode == FocusHighlightMode.traditional;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_onHighlightModeChanged);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onHighlightModeChanged);
    super.dispose();
  }

  void _onHighlightModeChanged(FocusHighlightMode mode) {
    if (mounted && mode != _mode) setState(() => _mode = mode);
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      // Observes focus of descendants only; never takes focus itself.
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (bool hasFocus) {
        if (hasFocus != _hasFocus) setState(() => _hasFocus = hasFocus);
      },
      child: CustomPaint(
        foregroundPainter: FocusRingPainter(
          visible: _visible,
          borderRadius: widget.borderRadius,
        ),
        child: widget.child,
      ),
    );
  }
}

/// Paints the offset focus ring. Public so tests can check [visible].
class FocusRingPainter extends CustomPainter {
  const FocusRingPainter({required this.visible, required this.borderRadius});

  final bool visible;
  final BorderRadius borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (!visible) return;
    const double width = AppColors.focusRingWidth;
    const double inflate = FocusRing.gap + width / 2;
    final RRect ring = borderRadius
        .toRRect(Offset.zero & size)
        .inflate(inflate);
    canvas.drawRRect(
      ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = AppColors.focus,
    );
  }

  @override
  bool shouldRepaint(FocusRingPainter oldDelegate) =>
      oldDelegate.visible != visible ||
      oldDelegate.borderRadius != borderRadius;
}
