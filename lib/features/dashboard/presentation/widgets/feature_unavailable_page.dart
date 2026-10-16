import 'package:flutter/material.dart';

import '../../../../core/widgets/widgets.dart';
import 'dashboard_page_frame.dart';

/// Page body for a dashboard destination that isn't built yet: the normal
/// page header, then one centred, honest "not available yet" state.
class FeatureUnavailablePage extends StatelessWidget {
  const FeatureUnavailablePage({
    super.key,
    required this.title,
    this.subtitle,
    required this.icon,
    required this.unavailableTitle,
    required this.unavailableMessage,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final String unavailableTitle;
  final String unavailableMessage;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DashboardLayout.gutter,
        DashboardLayout.gutter,
        DashboardLayout.gutter,
        DashboardLayout.floatingButtonClearance,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(title: title, subtitle: subtitle),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: EmptyState(
                  icon: icon,
                  title: unavailableTitle,
                  message: unavailableMessage,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
