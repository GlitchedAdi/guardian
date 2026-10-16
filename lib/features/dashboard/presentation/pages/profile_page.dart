import 'package:flutter/material.dart';

import '../widgets/dashboard_page_frame.dart';
import '../widgets/feature_unavailable_page.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CameraPage — Remote camera. Not built yet; shows an honest state.
// ─────────────────────────────────────────────────────────────────────────────
class CameraPage extends StatelessWidget {
  const CameraPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const DashboardPageFrame(
      child: FeatureUnavailablePage(
        title: 'Camera',
        subtitle: 'Remote snapshot',
        icon: Icons.videocam_off_outlined,
        unavailableTitle: 'Remote camera isn\'t available yet',
        unavailableMessage: 'This feature is still being built.',
      ),
    );
  }
}
