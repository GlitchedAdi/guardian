import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../battery/battery.dart';
import '../family/models/models.dart';
import '../family/providers/family_providers.dart';
import '../location/models/location_models.dart';
import '../location/providers/location_providers.dart';
import '../location/providers/stopping_sharing.dart';
import '../photos/photos.dart';

// ─────────────────────────────────────────────────────────────────────────────
// What the signed-in person shares with their guardians right now, in one
// sentence. The controls are on SharingScreen; this is what every other screen
// uses to keep them aware of it.
// ─────────────────────────────────────────────────────────────────────────────

enum SharedThing {
  location('location'),
  battery('battery'),
  photo('a photo');

  const SharedThing(this.label);

  final String label;
}

@immutable
class SharingNow {
  const SharingNow({
    this.on = const <SharedThing>{},
    this.locationPaused = false,
    this.stopping = const <SharedThing>{},
    this.loading = false,
    this.unknown = false,
    this.onlyWith,
  });

  /// Someone may see these.
  final Set<SharedThing> on;

  /// Location is paused for someone, who keeps the last one and sees when.
  /// False while anyone else still gets it.
  final bool locationPaused;

  /// Turned off, paused or removed here, but not confirmed: someone may still
  /// see these.
  final Set<SharedThing> stopping;

  /// Not everything has been read yet: "nothing" can't be claimed.
  final bool loading;

  /// Something couldn't be loaded, so there may be more.
  final bool unknown;

  /// The one guardian who sees any of it, when there are others who don't.
  final String? onlyWith;

  /// Null when nothing is shared, or nothing is known yet.
  String? get line {
    final String who = onlyWith == null ? '' : ' with $onlyWith';
    final List<String> parts = <String>[
      if (on.isNotEmpty) 'Sharing ${_list(on)}$who',
      if (locationPaused) 'Location paused${on.isEmpty ? who : ''}',
      if (stopping.isNotEmpty)
        'Turning off ${_list(stopping)}${on.isEmpty && !locationPaused ? who : ''}',
    ];
    if (parts.isEmpty) return unknown ? 'Couldn\'t check what you\'re sharing' : null;
    if (unknown) parts.add('Couldn\'t check the rest');
    return parts.join('. ');
  }

  static String _list(Set<SharedThing> things) {
    final List<String> words = <String>[
      for (final SharedThing t in SharedThing.values)
        if (things.contains(t)) t.label,
    ];
    if (words.length == 1) return words.single;
    return '${words.take(words.length - 1).join(', ')} and ${words.last}';
  }
}

/// Everyone who protects the signed-in person, the first to connect first.
final protectedByProvider =
    Provider.autoDispose<AsyncValue<List<GuardianRelationship>>>((ref) {
  final AsyncValue<GuardianRelationship?> first = ref.watch(myGuardianRelationshipProvider);
  final List<GuardianRelationship> all =
      ref.watch(myGuardiansProvider).value ?? const <GuardianRelationship>[];
  if (!first.hasValue) {
    return first.hasError
        ? AsyncError<List<GuardianRelationship>>(first.error!, first.stackTrace!)
        : const AsyncLoading<List<GuardianRelationship>>();
  }
  final GuardianRelationship? r = first.value;
  return AsyncData<List<GuardianRelationship>>(<GuardianRelationship>[
    ?r,
    if (r != null)
      for (final GuardianRelationship other in all)
        if (other.id != r.id) other,
  ]);
});

/// What one guardian can see right now.
final sharingWithProvider =
    Provider.autoDispose.family<SharingNow, String>((ref, String relationshipId) {
  final Set<(Shared, String)> stopping = ref.watch(stoppingSharingProvider);
  final AsyncValue<ProtectedPersonLocationShare?> location = ref.watch(protectedPersonShareProvider(relationshipId));
  final ProtectedPersonLocationShare? place = location.value;
  final AsyncValue<Object?> battery = ref.watch(batteryShareProvider(relationshipId));
  final AsyncValue<Object?> photo = ref.watch(latestPhotoProvider(relationshipId));
  return SharingNow(
    on: <SharedThing>{
      if (place != null && !place.paused) SharedThing.location,
      if (battery.value != null) SharedThing.battery,
      if (photo.value != null) SharedThing.photo,
    },
    locationPaused: place?.pausedAt != null,
    stopping: <SharedThing>{
      if (place == null ? stopping.contains((Shared.location, relationshipId)) : place.pausing)
        SharedThing.location,
      if (battery.value == null && stopping.contains((Shared.battery, relationshipId)))
        SharedThing.battery,
    },
    loading: <AsyncValue<Object?>>[location, battery, photo]
        .any((AsyncValue<Object?> share) => !share.hasValue && !share.hasError),
    unknown: <AsyncValue<Object?>>[location, battery, photo]
        .any((AsyncValue<Object?> share) => share.hasError && !share.hasValue),
  );
});

/// What any guardian can see right now.
final sharingNowProvider = Provider.autoDispose<SharingNow>((ref) {
  final List<GuardianRelationship> guardians =
      ref.watch(protectedByProvider).value ?? const <GuardianRelationship>[];
  final Map<GuardianRelationship, SharingNow> each = <GuardianRelationship, SharingNow>{
    for (final GuardianRelationship r in guardians) r: ref.watch(sharingWithProvider(r.id)),
  };
  final Set<SharedThing> on = <SharedThing>{for (final SharingNow s in each.values) ...s.on};
  final List<GuardianRelationship> seeing = <GuardianRelationship>[
    for (final MapEntry<GuardianRelationship, SharingNow> e in each.entries)
      if (e.value.on.isNotEmpty || e.value.locationPaused || e.value.stopping.isNotEmpty) e.key,
  ];
  return SharingNow(
    on: on,
    locationPaused: !on.contains(SharedThing.location) &&
        each.values.any((SharingNow s) => s.locationPaused),
    // Off for one guardian while another still gets it is simply still on.
    stopping: <SharedThing>{for (final SharingNow s in each.values) ...s.stopping}.difference(on),
    loading: each.values.any((SharingNow s) => s.loading),
    unknown: each.values.any((SharingNow s) => s.unknown),
    onlyWith: guardians.length > 1 && seeing.length == 1
        ? seeing.single.otherPerson(seeing.single.protectedPersonUid)
        : null,
  );
});
