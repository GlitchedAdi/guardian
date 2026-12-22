import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../family/models/models.dart';
import '../../family/providers/family_providers.dart';
import '../models/location_models.dart';
import '../providers/location_providers.dart';
import 'family_map.dart';
import 'family_map_screen.dart';
import 'location_text.dart';
import 'open_in_maps_button.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Location destination: a map of the latest location each person this
// guardian protects chose to share, then the people themselves. Choosing
// someone centres the map on them and opens their row; the others step back.
// Nothing is live; an outdated location says so in words.
// ─────────────────────────────────────────────────────────────────────────────
class FamilyLocationsList extends ConsumerStatefulWidget {
  const FamilyLocationsList({super.key});

  static const String intro =
      'Locations update about every 15 minutes, only while Guardian is open on '
      'their device.';

  @override
  ConsumerState<FamilyLocationsList> createState() => _FamilyLocationsListState();
}

class _FamilyLocationsListState extends ConsumerState<FamilyLocationsList> {
  String? _focusedId;

  void _choose(String id) => setState(() => _focusedId = _focusedId == id ? null : id);

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<GuardianRelationship>> family = ref.watch(guardianRelationshipsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const PageHeader(title: 'Location'),
        const SizedBox(height: AppSpacing.md),
        switch (family) {
          AsyncData(:final List<GuardianRelationship> value) when value.isEmpty => const EmptyState(
              compact: true,
              icon: Icons.location_off_outlined,
              title: 'No shared locations',
              message: 'A map appears here once the people you protect are connected and '
                  'choose to share.',
            ),
          AsyncData(:final List<GuardianRelationship> value) => _people(context, value),
          AsyncError() => ErrorState(
              title: 'Couldn\'t load shared locations',
              message: 'Check your connection and try again.',
              onRetry: () => ref.invalidate(guardianRelationshipsProvider),
            ),
          // Static (no endless spinner on a page that may not be in view).
          _ => Text('Loading shared locations…', style: context.textTheme.bodyLarge),
        },
      ],
    );
  }

  Widget _people(BuildContext context, List<GuardianRelationship> family) {
    final DateTime now = ref.watch(locationClockProvider)();
    final List<(GuardianRelationship, AsyncValue<ProtectedPersonLocationShare?>)> shares =
        <(GuardianRelationship, AsyncValue<ProtectedPersonLocationShare?>)>[
      for (final GuardianRelationship r in family)
        (r, ref.watch(protectedPersonShareProvider(r.id))),
    ];
    final List<MapPerson> located = <MapPerson>[
      for (final (GuardianRelationship r, AsyncValue<ProtectedPersonLocationShare?> share) in shares)
        if (share.value?.latest case final SharedLocation place?)
          MapPerson(id: r.id, name: r.otherPerson(r.guardianUid), place: place),
    ];
    final bool only = family.length == 1 && located.length == 1;
    final String? focusedId = only
        ? located.single.id
        : located.any((MapPerson p) => p.id == _focusedId)
            ? _focusedId
            : null;
    // What is left once one open row and the docked button have their room.
    final double mapHeight = (MediaQuery.sizeOf(context).height - 490).clamp(200, 320);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (located.isNotEmpty) ...<Widget>[
          SizedBox(
            height: mapHeight,
            child: Builder(
              builder: (BuildContext context) => FamilyMap.preview(
                people: located,
                focusedId: focusedId,
                onPersonTap: only || located.length == 1 ? null : _choose,
                onTap: () => FamilyMapScreen.open(
                  context,
                  FamilyMapScreen.family(focusedRelationshipId: focusedId),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        FocusStage(
          focused: only ? null : focusedId,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final (GuardianRelationship r, AsyncValue<ProtectedPersonLocationShare?> share)
                  in shares)
                Padding(
                  // Alone, the row starts open instead of growing and scrolling to itself.
                  key: ValueKey<(String, bool)>((r.id, only)),
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: FocusStageItem(
                    id: r.id,
                    child: _PersonRow(
                      name: r.otherPerson(r.guardianUid),
                      share: share,
                      now: now,
                      open: r.id == focusedId,
                      // Alone, they are always open: there is nothing to choose.
                      onTap: only || share.value?.latest == null ? null : () => _choose(r.id),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          FamilyLocationsList.intro,
          style: context.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.name,
    required this.share,
    required this.now,
    required this.open,
    required this.onTap,
  });

  final String name;
  final AsyncValue<ProtectedPersonLocationShare?> share;
  final DateTime now;
  final bool open;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final SharedLocation? latest = share.value?.latest;
    final String line = switch (share) {
      _ when latest != null => LocationText.lastLocation(latest, now),
      AsyncError() => 'Couldn\'t load their location.',
      AsyncData(value: null) => 'Location sharing is off.',
      AsyncData(:final value) when value?.pausedAt != null => LocationText.pausedWithout(value, now)!,
      AsyncData() => 'Location sharing is on. Waiting for the first location.',
      _ => 'Checking location…',
    };
    final bool old = latest != null && latest.isOld(now);
    final String? accuracy = latest == null ? null : LocationText.accuracy(latest);

    final Widget heading = Row(
      children: <Widget>[
        PersonAvatar(name: name, size: PersonAvatar.medium),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(name, style: textTheme.titleLarge),
              Text(
                line,
                style: textTheme.bodyLarge?.copyWith(
                  color: old ? AppColors.caution : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final VoidCallback? onTap = this.onTap;
    // The row grows, and then scrolls clear of the docked button.
    return ExpandableCard(
      expanded: open,
      onToggle: onTap == null ? null : (_) => onTap(),
      color: open ? AppColors.surfaceContainer : AppColors.surface,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      bodyPadding: const EdgeInsets.fromLTRB(
        AppSpacing.md, AppSpacing.xxs, AppSpacing.md, AppSpacing.md,
      ),
      header: onTap == null ? MergeSemantics(child: heading) : heading,
      body: latest == null
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (accuracy != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Text(accuracy, style: textTheme.bodyMedium),
                  ),
                OpenInMapsButton(place: latest, prominent: true),
              ],
            ),
    );
  }
}
