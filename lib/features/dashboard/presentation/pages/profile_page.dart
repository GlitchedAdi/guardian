import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../family/models/models.dart';
import '../../../family/providers/family_providers.dart';
import '../../../photos/presentation/guardian_photos.dart';
import '../widgets/dashboard_page_frame.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CameraPage — photos people chose to send. The guardian can only ask; the
// other person takes the photo, sees it, and decides. There is no remote or
// silent capture. One person: their photo leads. Several: a card each, one
// open at a time.
// ─────────────────────────────────────────────────────────────────────────────
class CameraPage extends ConsumerStatefulWidget {
  const CameraPage({super.key});

  static const String howItWorks =
      'They take it themselves and choose whether to send it. Only the latest one is kept.';

  @override
  ConsumerState<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends ConsumerState<CameraPage> {
  String? _openId;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<GuardianRelationship>> family = ref.watch(guardianRelationshipsProvider);
    final List<GuardianRelationship>? people = family.value;

    const Widget header = Padding(
      padding: EdgeInsets.only(bottom: AppSpacing.lg),
      child: PageHeader(title: 'Camera'),
    );
    final Widget howItWorks = Text(
      CameraPage.howItWorks,
      style: context.textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
    );
    if (people != null && people.length == 1) {
      return DashboardPageFrame(
        child: PersonPhoto(
          key: ValueKey<String>(people.single.id),
          connection: people.single,
          top: header,
          bottom: howItWorks,
        ),
      );
    }

    return DashboardPageFrame(
      child: DashboardScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            header,
            if (people == null && family.hasError)
              ErrorState(
                title: 'Couldn\'t load your family',
                message: 'Check your connection and try again.',
                onRetry: () => ref.invalidate(guardianRelationshipsProvider),
              )
            else if (people == null)
              Text('Loading…', style: context.textTheme.bodyLarge)
            else if (people.isEmpty)
              const EmptyState(
                compact: true,
                icon: Icons.photo_camera_outlined,
                title: 'No one to ask yet',
                message: 'You can ask for a photo once someone you protect is connected.',
              )
            else ...<Widget>[
              FocusStage(
                focused: _openId,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final GuardianRelationship r in people)
                      Padding(
                        key: ValueKey<String>(r.id),
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: FocusStageItem(
                          id: r.id,
                          child: PersonPhoto(
                            connection: r,
                            expanded: _openId == r.id,
                            onToggle: (bool open) => setState(() => _openId = open ? r.id : null),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              howItWorks,
            ],
          ],
        ),
      ),
    );
  }
}
