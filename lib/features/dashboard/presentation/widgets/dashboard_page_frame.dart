import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

/// Shared layout values for pages hosted by DashboardScreen.
class DashboardLayout {
  const DashboardLayout._();

  /// Space the docked Guardian button occupies above the bottom of the screen,
  /// plus a gap. Mirrors DashboardScreen (bottom: 32) and
  /// GuardianFloatingButton (76 + 16 = 92 footprint); keep these in sync.
  static const double floatingButtonClearance = 32 + 92 + 12;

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
