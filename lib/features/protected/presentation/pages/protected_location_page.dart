import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../dashboard/presentation/widgets/dashboard_page_frame.dart';
import '../../../family/models/models.dart';
import '../../../family/providers/family_providers.dart';
import '../../../location/models/location_models.dart';
import '../../../location/presentation/family_map.dart';
import '../../../location/presentation/family_map_screen.dart';
import '../../../location/presentation/location_text.dart';
import '../../../location/presentation/person_map_preview.dart';
import '../../../location/providers/location_providers.dart';
import '../../../sharing/sharing.dart';

// ─────────────────────────────────────────────────────────────────────────────
// The last location each guardian shared and, as "You", exactly the location
// of yours that they can see. A guardian's is never dated or called paused:
// that is theirs to know. What you share is changed in Settings > Sharing only.
// ─────────────────────────────────────────────────────────────────────────────
class ProtectedLocationPage extends ConsumerWidget {
  const ProtectedLocationPage({super.key});

  static const String _me = 'me';

  /// Two pins further apart than this don't fit on a phone-sized map.
  static const double _tooFarMetres = 2000000;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<GuardianRelationship>> state = ref.watch(protectedByProvider);
    final List<GuardianRelationship>? guardians = state.value;

    return DashboardPageFrame(
      child: DashboardScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const PageHeader(title: 'Location'),
            const SizedBox(height: AppSpacing.md),
            if (guardians == null && state.hasError)
              ErrorState(
                title: 'Couldn\'t load shared locations',
                message: 'Check your connection and try again.',
                onRetry: () => ref.invalidate(myGuardianRelationshipProvider),
              )
            else if (guardians == null)
              Text('Loading shared locations…', style: context.textTheme.bodyLarge)
            else if (guardians.isEmpty)
              const EmptyState(
                compact: true,
                icon: Icons.location_off_outlined,
                title: 'No shared locations',
                message: 'A map appears here once you\'re connected with a guardian and one of you '
                    'shares a location.',
              )
            else
              ..._places(context, ref, guardians),
          ],
        ),
      ),
    );
  }

  List<Widget> _places(BuildContext context, WidgetRef ref, List<GuardianRelationship> guardians) {
    final DateTime now = ref.watch(locationClockProvider)();
    final Map<GuardianRelationship, AsyncValue<SharedLocation?>> theirs =
        <GuardianRelationship, AsyncValue<SharedLocation?>>{
      for (final GuardianRelationship r in guardians) r: ref.watch(guardianSharedLocationProvider(r.id)),
    };
    // The same fix goes to everyone it is shared with; the newest is shown.
    SharedLocation? mine;
    for (final GuardianRelationship r in guardians) {
      final SharedLocation? at = ref.watch(protectedPersonShareProvider(r.id)).value?.latest;
      if (at != null && (mine == null || at.recordedAt.isAfter(mine.recordedAt))) mine = at;
    }
    final Map<String, MapPerson> located = <String, MapPerson>{
      for (final MapEntry<GuardianRelationship, AsyncValue<SharedLocation?>> e in theirs.entries)
        if (e.value.value case final SharedLocation place?)
          e.key.id: MapPerson(
            id: e.key.id,
            name: e.key.otherPerson(e.key.protectedPersonUid),
            place: place,
            fromGuardian: true,
          ),
    };
    // Too far apart to see both: theirs is what the map is for.
    final bool tooFar = mine != null &&
        located.values.any((MapPerson p) =>
            const Distance().as(LengthUnit.Meter, p.point, LatLng(mine!.latitude, mine.longitude)) >
            _tooFarMetres);
    void open(BuildContext from, String id) {
      final MapPerson? person = located[id];
      if (person == null) return;
      FamilyMapScreen.open(from, FamilyMapScreen.guardian(relationshipId: id, name: person.name));
    }

    return <Widget>[
      if (located.isNotEmpty || mine != null) ...<Widget>[
        SizedBox(
          // So that what follows ends above the docked button.
          height: (MediaQuery.sizeOf(context).height - 580).clamp(200, 320),
          child: Builder(
            builder: (BuildContext context) => FamilyMap.preview(
              people: <MapPerson>[
                ...located.values,
                if (mine != null)
                  MapPerson(
                    id: _me,
                    name: 'You',
                    avatarName: guardians.first.otherPersonName(guardians.first.guardianUid),
                    place: mine,
                  ),
              ],
              focusedId: tooFar ? located.keys.first : null,
              onPersonTap: located.length > 1 ? (String id) => open(context, id) : null,
              onTap: located.isEmpty ? null : () => open(context, located.keys.first),
              tapHint: 'see where ${located.values.firstOrNull?.name ?? 'they'} shared from',
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      for (final MapEntry<GuardianRelationship, AsyncValue<SharedLocation?>> e in theirs.entries)
        _GuardianPlace(connection: e.key, place: e.value),
      const SizedBox(height: AppSpacing.md),
      _YourLocation(guardians: guardians, latest: mine, now: now),
    ];
  }
}

class _GuardianPlace extends StatelessWidget {
  const _GuardianPlace({required this.connection, required this.place});

  final GuardianRelationship connection;
  final AsyncValue<SharedLocation?> place;

  @override
  Widget build(BuildContext context) {
    final String who = connection.otherPerson(connection.protectedPersonUid);
    final SharedLocation? at = place.value;
    final String line = at != null
        ? LocationText.fromGuardian
        : place.hasError
            ? PersonMapPreview.errorMessage(who)
            : place.hasValue
                ? 'Hasn\'t shared their location.'
                : 'Checking location…';
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            PersonAvatar(name: connection.otherPersonName(connection.protectedPersonUid)),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(who, style: context.textTheme.titleLarge),
                  Text(
                    line,
                    style: context.textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Who can see where you are.
class _YourLocation extends ConsumerWidget {
  const _YourLocation({required this.guardians, required this.latest, required this.now});

  final List<GuardianRelationship> guardians;
  final SharedLocation? latest;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<String> seeing = <String>[];
    final List<String> paused = <String>[];
    bool known = true;
    bool failed = false;
    bool stopping = false;
    for (final GuardianRelationship r in guardians) {
      final SharingNow sharing = ref.watch(sharingWithProvider(r.id));
      if (sharing.on.contains(SharedThing.location)) seeing.add(r.otherPerson(r.protectedPersonUid));
      if (sharing.locationPaused) paused.add(r.otherPerson(r.protectedPersonUid));
      stopping = stopping || sharing.stopping.contains(SharedThing.location);
      final AsyncValue<Object?> share = ref.watch(protectedPersonShareProvider(r.id));
      known = known && share.hasValue;
      failed = failed || (share.hasError && !share.hasValue);
    }
    final String who = guardians.length == 1
        ? guardians.single.otherPerson(guardians.single.protectedPersonUid)
        : 'your guardians';
    final List<String> facts = <String>[
      if (seeing.isNotEmpty)
        latest == null
            ? 'Shared with ${seeing.join(' and ')}. Waiting for the first location.'
            : '${seeing.join(' and ')} can see where you were ${LocationText.age(latest!.recordedAt, now)}.',
      if (paused.isNotEmpty)
        latest == null
            ? 'Paused. ${paused.join(' and ')} can see when you paused.'
            : 'Paused. ${paused.join(' and ')} can still see your last location and when you paused.',
    ];
    final String line = facts.isNotEmpty
        ? facts.join(' ')
        : stopping
            ? 'Turning off. Your last location may still be seen until the server confirms this.'
            : failed
                ? 'Couldn\'t check whether you\'re sharing it.'
                : known
                    ? 'You\'re not sharing it with $who.'
                    : 'Checking whether location sharing is on…';

    return GuardianCard(
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('Your location', style: context.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.xxs),
            Text(line, style: context.textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}
