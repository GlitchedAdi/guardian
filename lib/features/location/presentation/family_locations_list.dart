import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../family/models/models.dart';
import '../../family/presentation/family_page.dart';
import '../../family/providers/family_providers.dart';
import '../models/location_models.dart';
import '../providers/location_providers.dart';
import 'location_text.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Location destination: for each person this guardian protects, the latest
// location they chose to share and its age, or why there is none. Nothing is
// live; an outdated location says so in words.
// ─────────────────────────────────────────────────────────────────────────────
class FamilyLocationsList extends ConsumerWidget {
  const FamilyLocationsList({super.key});

  static const String intro =
      'The latest location each person chose to share, and when. Locations '
      'update about every 15 minutes, only while Guardian is open on their '
      'device.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<GuardianRelationship>> family = ref.watch(guardianRelationshipsProvider);

    final Widget content = switch (family) {
      AsyncData(:final List<GuardianRelationship> value) when value.isEmpty => const EmptyState(
          compact: true,
          icon: Icons.location_off_outlined,
          title: 'No shared locations',
          message: 'Locations appear here once the people you protect are connected and '
              'choose to share.',
        ),
      AsyncData(:final List<GuardianRelationship> value) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int i = 0; i < value.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: AppSpacing.md),
              _PersonLocation(relationship: value[i]),
            ],
          ],
        ),
      AsyncError() => ErrorState(
          title: 'Couldn\'t load shared locations',
          message: 'Check your connection and try again.',
          onRetry: () => ref.invalidate(guardianRelationshipsProvider),
        ),
      // Static (no endless spinner on a page that may not be in view).
      _ => Text('Loading shared locations…', style: context.textTheme.bodyLarge),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const PageHeader(title: 'Location', subtitle: 'Latest shared locations'),
        const SizedBox(height: AppSpacing.sm),
        Text(intro, style: context.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary)),
        const SizedBox(height: AppSpacing.xl),
        content,
      ],
    );
  }
}

class _PersonLocation extends ConsumerWidget {
  const _PersonLocation({required this.relationship});

  final GuardianRelationship relationship;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<ProtectedPersonLocationShare?> share =
        ref.watch(protectedPersonShareProvider(relationship.id));
    final DateTime now = ref.watch(locationClockProvider)();
    final String? shared = relationship.protectedPersonDisplayName?.trim();
    final String who = shared == null || shared.isEmpty
        ? (relationship.role == RelationshipRole.other
            ? 'Protected person'
            : relationshipRoleLabel(relationship.role))
        : shared;

    final SharedLocation? latest = share.value?.latest;
    final bool stale = latest != null && latest.isStale(now);
    final List<String> lines = switch (share) {
      AsyncData(value: null) => <String>['Location sharing is off.'],
      AsyncData(value: ProtectedPersonLocationShare(latest: null)) => <String>[
          'Location sharing is on. Waiting for the first location.',
        ],
      AsyncData() when latest != null => <String>[
          stale
              ? 'Outdated: last location ${LocationText.age(latest.recordedAt, now)}.'
              : 'Last location ${LocationText.age(latest.recordedAt, now)}.',
          LocationText.place(latest),
        ],
      AsyncError() => <String>['Couldn\'t load their location.'],
      _ => <String>['Checking location…'],
    };

    final textTheme = context.textTheme;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppBorderRadius.card,
          border: Border.all(color: stale ? AppColors.caution : AppColors.borderSubtle),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ExcludeSemantics(
              child: Icon(
                latest == null ? Icons.location_off_outlined : Icons.place_outlined,
                size: 22,
                color: stale || latest == null ? AppColors.textSecondary : AppColors.primary,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              // One paragraph per person: who, then their location state.
              child: Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    TextSpan(text: who, style: textTheme.titleMedium),
                    for (final String line in lines)
                      TextSpan(text: '\n$line', style: textTheme.bodyMedium),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
