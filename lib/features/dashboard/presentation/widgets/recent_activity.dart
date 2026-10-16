import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RecentActivity — Guardian Home.
// No activity data source exists yet, so this shows an honest empty state
// instead of sample events.
// ─────────────────────────────────────────────────────────────────────────────
class RecentActivity extends StatelessWidget {
  const RecentActivity({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: 'Recent activity'),
        SizedBox(height: AppSpacing.sm),
        EmptyState(
          compact: true,
          icon: Icons.history_rounded,
          title: 'No activity yet',
          message:
              'Arrivals, departures and other updates will appear here once '
              'Guardian supports them.',
        ),
      ],
    );
  }
}
