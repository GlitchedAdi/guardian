import 'package:flutter/material.dart';

/// Rubber-band scrolling on every platform: past the edge a list resists and
/// springs back instead of stopping dead.
///
/// Installed once, on `MaterialApp(scrollBehavior:)`. A list shorter than its
/// viewport still doesn't move; give the page's main scroll view
/// `AlwaysScrollableScrollPhysics()` if it should. A list that passes its own
/// `ClampingScrollPhysics` opts out.
class GuardianScrollBehavior extends MaterialScrollBehavior {
  const GuardianScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: RangeMaintainingScrollPhysics());

  /// The bounce is the feedback; Android's stretch would double it.
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
