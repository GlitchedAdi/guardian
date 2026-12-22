import 'package:flutter/material.dart';

import '../../../alerts/presentation/protected_alert_screen.dart';
import '../../../dashboard/presentation/widgets/dashboard_page_frame.dart';

/// Alerting everyone who protects you.
class ProtectedAlertPage extends StatelessWidget {
  const ProtectedAlertPage({super.key});

  @override
  Widget build(BuildContext context) => const DashboardPageFrame(
        child: ProtectedAlertForm(bottomClearance: DashboardLayout.floatingButtonClearance),
      );
}
