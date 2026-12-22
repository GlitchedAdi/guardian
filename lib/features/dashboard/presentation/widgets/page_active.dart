import 'package:flutter/widgets.dart';

/// Whether a dashboard page is the one the person is actually on. The
/// dashboard keeps every page mounted, so "built" doesn't mean "seen": only
/// an active page may do things like mark messages as read.
class PageActive extends InheritedWidget {
  const PageActive({super.key, required this.active, required super.child});

  final bool active;

  /// True outside the dashboard, where a page is its own screen.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageActive>()?.active ?? true;

  @override
  bool updateShouldNotify(PageActive oldWidget) => active != oldWidget.active;
}
