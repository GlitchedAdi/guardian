import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../dashboard/presentation/widgets/dashboard_page_frame.dart';
import '../../../family/models/models.dart';
import '../../../family/providers/family_providers.dart';
import '../../../photos/presentation/protected_photo_section.dart';
import '../../../sharing/sharing.dart';

/// Photos you choose to send, asked for or not, and the one each guardian has.
class ProtectedCameraPage extends ConsumerWidget {
  const ProtectedCameraPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<GuardianRelationship>> state = ref.watch(protectedByProvider);
    final List<GuardianRelationship>? guardians = state.value;

    final Widget header = Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: PageHeader(
        title: 'Camera',
        subtitle: guardians?.length == 1
            ? 'Send ${guardians!.single.otherPerson(guardians.single.protectedPersonUid)} a photo'
            : null,
      ),
    );
    if (guardians != null && guardians.length == 1) {
      return DashboardPageFrame(
        child: ProtectedPhotoSection(
          key: ValueKey<String>(guardians.single.id),
          connection: guardians.single,
          scope: PhotoScope.camera,
          pageHeader: header,
        ),
      );
    }

    return DashboardPageFrame(
      child: DashboardScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            header,
            if (guardians == null && state.hasError)
              ErrorState(
                title: 'Couldn\'t load your guardian',
                message: 'Check your connection and try again.',
                onRetry: () => ref.invalidate(myGuardianRelationshipProvider),
              )
            else if (guardians == null)
              Text('Loading…', style: context.textTheme.bodyLarge)
            else if (guardians.isEmpty)
              const EmptyState(
                compact: true,
                icon: Icons.photo_camera_outlined,
                title: 'No one to send a photo to',
                message: 'You can send your guardian a photo once you\'re connected.',
              )
            else
              for (final GuardianRelationship r in guardians)
                ProtectedPhotoSection(
                  key: ValueKey<String>(r.id),
                  connection: r,
                  named: true,
                  scope: PhotoScope.camera,
                ),
          ],
        ),
      ),
    );
  }
}
