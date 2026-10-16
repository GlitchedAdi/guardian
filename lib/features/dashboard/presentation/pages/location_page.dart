import 'package:flutter/material.dart';

import '../../../location/presentation/family_locations_list.dart';
import '../widgets/dashboard_page_frame.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LocationPage — the latest location each protected person chose to share,
// each with its age. Not real-time: nothing here is live.
// ─────────────────────────────────────────────────────────────────────────────
class LocationPage extends StatelessWidget {
  const LocationPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const DashboardPageFrame(
      child: SingleChildScrollView(
        padding: DashboardLayout.scrollPadding,
        child: FamilyLocationsList(),
      ),
    );
  }
}
