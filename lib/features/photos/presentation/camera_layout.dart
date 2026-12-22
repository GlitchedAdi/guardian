import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../dashboard/presentation/widgets/dashboard_page_frame.dart';

/// A camera page about one person: [content] scrolls, and [actions] stay just
/// above the docked Guardian button, under the thumb. Where that would leave
/// no room for the content (a phone on its side, or several actions in very
/// large text), they follow the content instead.
class CameraLayout extends StatelessWidget {
  const CameraLayout({super.key, required this.content, required this.actions});

  final List<Widget> content;
  final List<Widget> actions;

  static const double _roomForPinned = 480;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints space) {
        final bool largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
        if (space.maxHeight < _roomForPinned || (largeText && actions.length > 1)) {
          return DashboardScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[...content, const SizedBox(height: AppSpacing.md), ...actions],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  DashboardLayout.gutter,
                  DashboardLayout.gutter,
                  DashboardLayout.gutter,
                  AppSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: content,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                DashboardLayout.gutter,
                AppSpacing.xs,
                DashboardLayout.gutter,
                DashboardLayout.floatingButtonClearance,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: actions,
              ),
            ),
          ],
        );
      },
    );
  }
}
