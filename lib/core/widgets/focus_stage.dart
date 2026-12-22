import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// Puts one item in the light and turns the others down.
///
/// Wrap a page section in a [FocusStage] and each sibling in a
/// [FocusStageItem]. While [focused] equals one item's id, every other item
/// dims and settles back; null means nothing is singled out.
///
/// Dimmed items keep working, so another one can be opened directly, and stay
/// available to a screen reader. One that takes keyboard focus is shown at
/// full strength. Leave anything urgent (an alert) outside an item.
class FocusStage extends InheritedWidget {
  const FocusStage({super.key, required this.focused, required super.child});

  final Object? focused;

  static Object? _focusedOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FocusStage>()?.focused;

  @override
  bool updateShouldNotify(FocusStage oldWidget) => oldWidget.focused != focused;
}

class FocusStageItem extends StatefulWidget {
  const FocusStageItem({super.key, required this.id, required this.child});

  final Object id;
  final Widget child;

  /// Main text stays readable at this strength.
  static const double dimmedOpacity = 0.5;

  @override
  State<FocusStageItem> createState() => _FocusStageItemState();
}

class _FocusStageItemState extends State<FocusStageItem> {
  bool _hasFocus = false;

  @override
  Widget build(BuildContext context) {
    final Object? focused = FocusStage._focusedOf(context);
    final bool dimmed =
        focused != null &&
        focused != widget.id &&
        !_hasFocus &&
        !MediaQuery.highContrastOf(context);
    final Duration duration = AppMotion.of(context, AppMotion.standard);

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (bool value) => setState(() => _hasFocus = value),
      child: AnimatedOpacity(
        opacity: dimmed ? FocusStageItem.dimmedOpacity : 1,
        duration: duration,
        curve: AppMotion.change,
        child: AnimatedScale(
          scale: dimmed ? 0.98 : 1,
          duration: duration,
          curve: AppMotion.change,
          child: widget.child,
        ),
      ),
    );
  }
}
