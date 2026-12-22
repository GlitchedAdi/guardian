import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../models/location_models.dart';
import '../providers/location_providers.dart';
import 'family_map.dart';
import 'family_map_screen.dart';
import 'location_text.dart';

/// Where one protected person was last, for a guardian's home card: a small
/// map that opens the full one, or a sentence saying why there is no map. The
/// pin has no label: say their name and the location's age next to it.
class PersonMapPreview extends ConsumerWidget {
  const PersonMapPreview({
    super.key,
    required this.relationshipId,
    required this.name,
    this.height = defaultHeight,
  });

  static const double defaultHeight = 200;

  final String relationshipId;

  /// What to call them, e.g. `relationship.otherPerson(myUid)`.
  final String name;
  final double height;

  static String offMessage(String name) => '$name isn\'t sharing their location.';
  static String waitingMessage(String name) => 'Waiting for $name\'s first location.';
  static String errorMessage(String name) => 'Couldn\'t load $name\'s location.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<ProtectedPersonLocationShare?> share =
        ref.watch(protectedPersonShareProvider(relationshipId));
    return _MapOrWords(
      id: relationshipId,
      name: name,
      height: height,
      place: share.value?.latest,
      loading: share.isLoading && !share.hasValue,
      words: share.hasError
          ? errorMessage(name)
          : share.value == null
              ? offMessage(name)
              : LocationText.pausedWithout(share.value, ref.watch(locationClockProvider)()) ??
                  waitingMessage(name),
      screen: FamilyMapScreen.family(focusedRelationshipId: relationshipId),
    );
  }
}

/// The last location a guardian shared, for the protected person. The map
/// doesn't say how old it is ([LocationText.fromGuardian]).
class GuardianMapPreview extends ConsumerWidget {
  const GuardianMapPreview({
    super.key,
    required this.relationshipId,
    required this.name,
    this.height = PersonMapPreview.defaultHeight,
    this.hideWhenNotShared = false,
  });

  final String relationshipId;
  final String name;
  final double height;

  /// Takes no space until the guardian has shared a location.
  final bool hideWhenNotShared;

  static String notSharedMessage(String name) => '$name hasn\'t shared their location.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<SharedLocation?> location =
        ref.watch(guardianSharedLocationProvider(relationshipId));
    if (hideWhenNotShared && location.value == null) return const SizedBox.shrink();
    return _MapOrWords(
      id: relationshipId,
      name: name,
      height: height,
      place: location.value,
      fromGuardian: true,
      loading: location.isLoading && !location.hasValue,
      words: location.hasError ? PersonMapPreview.errorMessage(name) : notSharedMessage(name),
      screen: FamilyMapScreen.guardian(relationshipId: relationshipId, name: name),
    );
  }
}

class _MapOrWords extends StatelessWidget {
  const _MapOrWords({
    required this.id,
    required this.name,
    required this.height,
    required this.place,
    required this.loading,
    required this.words,
    required this.screen,
    this.fromGuardian = false,
  });

  final String id;
  final String name;
  final double height;
  final SharedLocation? place;
  final bool loading;
  final String words;
  final FamilyMapScreen screen;
  final bool fromGuardian;

  @override
  Widget build(BuildContext context) {
    final SharedLocation? place = this.place;
    if (place != null) {
      return SizedBox(
        height: height,
        child: FamilyMap.preview(
          people: <MapPerson>[
            MapPerson(id: id, name: name, place: place, fromGuardian: fromGuardian),
          ],
          onTap: () => FamilyMapScreen.open(context, screen),
        ),
      );
    }
    final Widget text = Text(
      loading ? 'Checking location…' : words,
      style: context.textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
    );
    if (!loading) return text;
    // Holds the map's space, so the page doesn't jump when it arrives.
    return Container(
      height: height,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: AppBorderRadius.card,
      ),
      child: text,
    );
  }
}
