import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../../core/theme/theme.dart';

/// Shared layout values for pages hosted by HaloShell.
class DashboardLayout {
  const DashboardLayout._();

  /// The docked Guardian button's touch target, and its distance from the
  /// bottom of the screen.
  static const double floatingButtonSize = 92;
  static const double floatingButtonBottom = 32;

  /// Space the docked Guardian button occupies above the bottom of the screen,
  /// plus a gap.
  static const double floatingButtonClearance =
      floatingButtonBottom + floatingButtonSize + 12;

  /// Content stops growing past this width on tablets and desktop windows.
  static const double maxContentWidth = 640;

  static const double gutter = AppSpacing.xl;

  /// Standard scroll padding for a dashboard page.
  static const EdgeInsets scrollPadding = EdgeInsets.fromLTRB(
    gutter,
    gutter,
    gutter,
    floatingButtonClearance,
  );
}

/// The scrolling content of a dashboard page. Anything that scrolls itself
/// into view (a card that just opened, the text being typed) stops above the
/// docked Guardian button instead of under it.
class DashboardScrollView extends StatelessWidget {
  const DashboardScrollView({
    super.key,
    required this.child,
    this.padding = DashboardLayout.scrollPadding,
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: padding,
        // A short page gives and springs back too, instead of feeling stuck.
        physics: const AlwaysScrollableScrollPhysics(),
        child: _ClearOfButton(child: child),
      );
}

class _ClearOfButton extends SingleChildRenderObjectWidget {
  const _ClearOfButton({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderClearOfButton();
}

class _RenderClearOfButton extends RenderProxyBox {
  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {
    final Rect target = rect ?? (descendant ?? this).paintBounds;
    // Only as much room as there is: its top matters more.
    final double free =
        (RenderAbstractViewport.maybeOf(this)?.paintBounds.height ?? 0) - target.height;
    super.showOnScreen(
      descendant: descendant,
      rect: Rect.fromLTRB(
        target.left,
        target.top,
        target.right,
        target.bottom + math.max(0, math.min(DashboardLayout.floatingButtonClearance, free)),
      ),
      duration: duration,
      curve: curve,
    );
  }
}

/// Frame for every dashboard page: background, top safe area, and a centred
/// column capped at [DashboardLayout.maxContentWidth]. The bottom safe area is
/// handled by [DashboardLayout.floatingButtonClearance], which is measured
/// from the bottom of the screen like the docked button itself.
class DashboardPageFrame extends StatelessWidget {
  const DashboardPageFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: DashboardLayout.maxContentWidth,
            ),
            child: SizedBox(width: double.infinity, child: child),
          ),
        ),
      ),
    );
  }
}
