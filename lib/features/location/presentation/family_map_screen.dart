import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../family/models/models.dart';
import '../../family/providers/family_providers.dart';
import '../models/location_models.dart';
import '../providers/location_providers.dart';
import 'family_map.dart';
import 'location_text.dart';
import 'open_in_maps_button.dart';
import 'person_map_preview.dart';

// ─────────────────────────────────────────────────────────────────────────────
// The full map. It follows the shared locations while open: if someone removes
// theirs, their pin goes and the panel says so. Open it with [open], which
// grows it out of the small map that was tapped.
// ─────────────────────────────────────────────────────────────────────────────
class FamilyMapScreen extends ConsumerStatefulWidget {
  /// Everyone this guardian protects who shares a location.
  const FamilyMapScreen.family({super.key, this.focusedRelationshipId})
      : _guardianName = null;

  /// The location a guardian shared with the protected person.
  const FamilyMapScreen.guardian({super.key, required String relationshipId, required String name})
      : focusedRelationshipId = relationshipId,
        _guardianName = name;

  final String? focusedRelationshipId;
  final String? _guardianName;

  static const String nobodyMessage = 'Nobody is sharing a location right now.';

  /// [from] is the context of the map being tapped.
  static Future<void> open(BuildContext from, FamilyMapScreen screen) {
    final RenderObject? box = from.findRenderObject();
    final NavigatorState navigator = Navigator.of(from);
    final RenderObject? page = navigator.context.findRenderObject();
    final Rect? rect = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero, ancestor: page) & box.size
        : null;
    return navigator.push(_GrowRoute(
      from: rect,
      duration: AppMotion.of(from, AppMotion.emphasized),
      exit: AppMotion.of(from, AppMotion.emphasizedExit),
      screen: screen,
    ));
  }

  @override
  ConsumerState<FamilyMapScreen> createState() => _FamilyMapScreenState();
}

class _FamilyMapScreenState extends ConsumerState<FamilyMapScreen> {
  late String? _focusedId = widget.focusedRelationshipId;

  @override
  Widget build(BuildContext context) {
    final DateTime now = ref.watch(locationClockProvider)();
    final (List<MapPerson> people, String? missing) = _people(now);

    final MapPerson? focused = people.length == 1 && _focusedId == null
        ? people.single
        : people.where((MapPerson p) => p.id == _focusedId).firstOrNull;

    final Widget map = people.isEmpty
        ? const SizedBox.expand()
        : FamilyMap(
            people: people,
            focusedId: focused?.id,
            onPersonTap: (String id) => setState(() => _focusedId = id),
          );
    final Widget panel = _Panel(
      people: people,
      focused: focused,
      missing: missing,
      now: now,
      onPick: (String? id) => setState(() => _focusedId = id),
    );

    return Theme(
      // 48dp controls on every platform.
      data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
      child: Scaffold(
        body: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) {
            final bool sideways = box.maxWidth > box.maxHeight && box.maxWidth >= 560;
            final Widget mapArea = Stack(
              children: <Widget>[
                Positioned.fill(child: map),
                SafeArea(
                  child: Padding(
                    padding: AppSpacing.md.allInsets,
                    child: IconButton(
                      tooltip: 'Close map',
                      onPressed: () => Navigator.of(context).maybePop(),
                      iconSize: 24,
                      style: IconButton.styleFrom(
                        fixedSize: const Size(52, 52),
                        backgroundColor: AppColors.surfaceContainerHigh,
                        foregroundColor: AppColors.textPrimary,
                      ),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  ),
                ),
              ],
            );
            // The panel sits beside the map, never over it, and scrolls when
            // large text needs more than its share.
            if (sideways) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(child: mapArea),
                  SizedBox(
                    width: (box.maxWidth * 0.4).clamp(240, 380),
                    child: SafeArea(left: false, child: SingleChildScrollView(child: panel)),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(child: mapArea),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.5),
                  child: SafeArea(top: false, child: SingleChildScrollView(child: panel)),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Who has a pin, and why the person asked for has none.
  (List<MapPerson>, String?) _people(DateTime now) {
    final String? guardian = widget._guardianName;
    if (guardian != null) {
      final String id = widget.focusedRelationshipId!;
      final AsyncValue<SharedLocation?> location = ref.watch(guardianSharedLocationProvider(id));
      final SharedLocation? place = location.value;
      if (place != null) {
        return (<MapPerson>[MapPerson(id: id, name: guardian, place: place, fromGuardian: true)], null);
      }
      return (
        const <MapPerson>[],
        location.hasError
            ? PersonMapPreview.errorMessage(guardian)
            : GuardianMapPreview.notSharedMessage(guardian),
      );
    }

    String? missing;
    final List<MapPerson> people = <MapPerson>[];
    for (final GuardianRelationship r
        in ref.watch(guardianRelationshipsProvider).value ?? const <GuardianRelationship>[]) {
      final AsyncValue<ProtectedPersonLocationShare?> share =
          ref.watch(protectedPersonShareProvider(r.id));
      final String name = r.otherPerson(r.guardianUid);
      final SharedLocation? place = share.value?.latest;
      if (place != null) {
        people.add(MapPerson(id: r.id, name: name, place: place));
      } else if (r.id == _focusedId) {
        missing = share.hasError
            ? PersonMapPreview.errorMessage(name)
            : share.value == null
                ? PersonMapPreview.offMessage(name)
                : LocationText.pausedWithout(share.value, now) ?? PersonMapPreview.waitingMessage(name);
      }
    }
    return (people, missing ?? (people.isEmpty ? FamilyMapScreen.nobodyMessage : null));
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.people,
    required this.focused,
    required this.missing,
    required this.now,
    required this.onPick,
  });

  final List<MapPerson> people;
  final MapPerson? focused;
  final String? missing;
  final DateTime now;
  final ValueChanged<String?> onPick;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final MapPerson? person = focused;
    // How near the pin they were says nothing about where they are now.
    final String? accuracy =
        person == null || person.fromGuardian ? null : LocationText.accuracy(person.place);

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (person == null)
            Semantics(
              liveRegion: true,
              child: Text(
                missing ?? 'Choose someone to see their last location.',
                style: textTheme.titleMedium,
              ),
            )
          else ...<Widget>[
            Text(person.name, style: textTheme.headlineMedium),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              person.line(now),
              style: textTheme.bodyLarge?.copyWith(
                color: person.isOld(now) ? AppColors.caution : AppColors.textPrimary,
              ),
            ),
            if (accuracy != null)
              Text(
                accuracy,
                style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
              ),
          ],
          if (people.length > 1) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                for (final MapPerson p in people)
                  _Face(
                    person: p,
                    selected: p.id == person?.id,
                    // Choosing them again shows everyone.
                    onTap: () => onPick(p.id == person?.id ? null : p.id),
                  ),
              ],
            ),
          ],
          if (person != null) ...<Widget>[
            const SizedBox(height: AppSpacing.lg),
            OpenInMapsButton(place: person.place, prominent: true),
          ],
        ],
      ),
    );
  }
}

class _Face extends StatelessWidget {
  const _Face({required this.person, required this.selected, required this.onTap});

  final MapPerson person;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: person.name,
      excludeSemantics: true,
      onTap: onTap,
      child: FocusRing(
        child: InkWell(
          borderRadius: AppBorderRadius.control,
          onTap: onTap,
          child: SizedBox(
            // Room for the name, which wraps rather than being cut.
            width: MediaQuery.textScalerOf(context).scale(76),
            child: Column(
              children: <Widget>[
                AnimatedContainer(
                  duration: AppMotion.of(context, AppMotion.standard),
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? AppColors.primary : Colors.transparent,
                      width: 3,
                    ),
                  ),
                  child: PersonAvatar(name: person.avatarName ?? person.name, size: 46),
                ),
                Text(
                  person.name,
                  textAlign: TextAlign.center,
                  style: context.textTheme.bodyMedium?.copyWith(
                    height: 1.25,
                    color: selected ? AppColors.textPrimary : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Wipes the full map open from the small one's place on the page.
class _GrowRoute extends PageRouteBuilder<void> {
  _GrowRoute({
    required Rect? from,
    required Duration duration,
    required Duration exit,
    required FamilyMapScreen screen,
  }) : super(
          transitionDuration: duration,
          reverseTransitionDuration: exit,
          pageBuilder: (_, _, _) => screen,
          transitionsBuilder: (_, Animation<double> animation, _, Widget child) {
            final Animation<double> grown = CurvedAnimation(
              parent: animation,
              curve: AppMotion.enter,
              reverseCurve: AppMotion.exit.flipped,
            );
            return AnimatedBuilder(
              animation: grown,
              child: child,
              builder: (BuildContext context, Widget? child) => ClipPath(
                clipper: from == null || grown.value == 1 ? null : _GrowClipper(from, grown.value),
                clipBehavior: from == null || grown.value == 1 ? Clip.none : Clip.antiAlias,
                child: child,
              ),
            );
          },
        );
}

class _GrowClipper extends CustomClipper<Path> {
  const _GrowClipper(this.from, this.t);

  final Rect from;
  final double t;

  @override
  Path getClip(Size size) => Path()
    ..addRRect(RRect.fromRectAndRadius(
      Rect.lerp(from, Offset.zero & size, t)!,
      Radius.circular(AppBorderRadius.radiusCard * (1 - t)),
    ));

  @override
  bool shouldReclip(_GrowClipper old) => old.t != t || old.from != from;
}
