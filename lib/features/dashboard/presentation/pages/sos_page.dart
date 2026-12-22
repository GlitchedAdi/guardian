import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../alerts/presentation/alert_composer.dart';
import '../../../family/models/models.dart';
import '../../../family/providers/family_providers.dart';
import '../widgets/dashboard_page_frame.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AlertPage — an urgent message to the people this guardian protects.
// ─────────────────────────────────────────────────────────────────────────────
class AlertPage extends ConsumerWidget {
  const AlertPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<GuardianRelationship>> family = ref.watch(guardianRelationshipsProvider);
    final List<GuardianRelationship>? people = family.value;

    if (people != null && people.isNotEmpty) {
      return DashboardPageFrame(
        child: AlertComposer(
          recipients: people,
          suggestions: const <String>['Call me now', 'Are you okay?', 'Come home now'],
          bottomClearance: DashboardLayout.floatingButtonClearance,
        ),
      );
    }

    return DashboardPageFrame(
      child: DashboardScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const PageHeader(title: 'Alert'),
            const SizedBox(height: AppSpacing.xl),
            if (people == null && family.hasError)
              ErrorState(
                title: 'Couldn\'t load who to alert',
                message: 'Check your connection and try again.',
                onRetry: () => ref.invalidate(guardianRelationshipsProvider),
              )
            else if (people == null)
              Text('Loading…', style: context.textTheme.bodyLarge)
            else
              const EmptyState(
                compact: true,
                icon: Icons.group_outlined,
                title: 'No one to alert yet',
                message: 'You can alert people once they are connected to you. In an emergency, call '
                    'your local emergency services.',
              ),
          ],
        ),
      ),
    );
  }
}
