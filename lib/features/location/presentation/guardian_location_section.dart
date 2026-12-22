import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../family/models/models.dart';
import '../../family/providers/family_providers.dart';
import '../controllers/location_sharers.dart';
import '../models/location_models.dart';
import '../providers/guardian_sharing.dart';
import '../providers/location_providers.dart';
import '../providers/stopping_sharing.dart';
import '../repositories/location_repository.dart';
import 'location_text.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Sharing screen, for a guardian: their own location, for everyone they
// protect. The switch lives on this device only and is never stored where the
// protected person could read it; they keep the last location and aren't told
// its age or that it stopped. That is said here in full. Hidden when there is
// no one to share with. [GuardianLocationRunner] does the sending.
// ─────────────────────────────────────────────────────────────────────────────
class GuardianLocationSection extends ConsumerStatefulWidget {
  const GuardianLocationSection({super.key});

  /// Whoever the guardian protects, in a sentence.
  static String who(List<GuardianRelationship> family) => family.length == 1
      ? family.single.otherPerson(family.single.guardianUid)
      : 'the people you protect';

  static String explanation(String who) =>
      'While this is on, $who can see your location on a map. It updates about every 15 minutes '
      'while Guardian is open on this device, and reaches anyone else you start protecting.';

  /// What the other person is told, and what they aren't.
  static const String whatTheySee =
      'Next to it they always read: “${LocationText.fromGuardian}” They aren\'t told how old it is, '
      'or when you turn this off.';

  @override
  ConsumerState<GuardianLocationSection> createState() => _GuardianLocationSectionState();
}

class _GuardianLocationSectionState extends ConsumerState<GuardianLocationSection> {
  bool _changing = false;
  String? _problem;
  LocationAccess? _settingsFor;

  /// Turned on here, after this was last sent: the next one is news.
  bool _turnedOn = false;
  DateTime? _sentBefore;

  void _done({String? problem, LocationAccess? settingsFor}) {
    if (!mounted) return;
    setState(() {
      _changing = false;
      _problem = problem;
      _settingsFor = settingsFor;
    });
  }

  void _begin() => setState(() {
        _changing = true;
        _problem = null;
        _settingsFor = null;
      });

  Future<void> _set(String uid, List<String> ids, bool on) async {
    _begin();
    final GuardianSharing sharing = ref.read(guardianSharingProvider(uid).notifier);
    final GuardianLocationSharer sharer = ref.read(guardianLocationSharerProvider);
    if (!on) {
      _turnedOn = false;
      sharer.stop();
      _done(problem: await sharing.set(false) ? null : _notSaved);
      return;
    }
    LocationAccess access = LocationAccess.denied;
    try {
      access = await ref.read(deviceLocationSourceProvider).requestAccess();
    } catch (_) {
      // Said below, like a refusal.
    }
    if (!mounted) return;
    ref.invalidate(locationAccessProvider);
    if (access != LocationAccess.granted) {
      _done(
        problem: LocationText.failure(LocationException.forAccess(access)),
        settingsFor: access == LocationAccess.denied ? null : access,
      );
      return;
    }
    final StoppingSharing stopping = ref.read(stoppingSharingProvider.notifier);
    for (final String id in ids) {
      stopping.done(Shared.guardianLocation, id);
    }
    _turnedOn = true;
    _sentBefore = sharer.activity.value.lastSentAt;
    _done(problem: await sharing.set(true) ? null : 'Couldn\'t turn this on. Try again.');
  }

  static const String _notSaved =
      'It\'s off, but that couldn\'t be saved. Check it again when you next open Guardian.';

  Future<void> _remove(String uid, List<String> ids) async {
    _begin();
    _turnedOn = false;
    // Captured: it may finish long after this screen is gone.
    final StoppingSharing stopping = ref.read(stoppingSharingProvider.notifier);
    final LocationRepository repository = ref.read(locationRepositoryProvider);
    void done() {
      for (final String id in ids) {
        stopping.done(Shared.guardianLocation, id);
      }
    }

    for (final String id in ids) {
      stopping.start(Shared.guardianLocation, id);
    }
    // Off first, or the next update would put it back.
    ref.read(guardianLocationSharerProvider).stop();
    final bool saved = await ref.read(guardianSharingProvider(uid).notifier).set(false);
    String? problem = saved ? null : _notSaved;
    try {
      await repository.removeGuardianLocation(ids, onSettledLate: done);
      done();
    } catch (error) {
      if (error is! LocationException || error.failure != LocationFailure.network) {
        done();
        problem = 'Couldn\'t remove your location. Try again.';
      }
    }
    _done(problem: problem);
  }

  Future<void> _openSettings(LocationAccess access) async {
    final source = ref.read(deviceLocationSourceProvider);
    await (access == LocationAccess.servicesDisabled
        ? source.openLocationSettings()
        : source.openAppSettings());
  }

  @override
  Widget build(BuildContext context) {
    final List<GuardianRelationship> family =
        ref.watch(guardianRelationshipsProvider).value ?? const <GuardianRelationship>[];
    if (family.isEmpty) return const SizedBox.shrink();

    final String uid = family.first.guardianUid;
    final List<String> ids = <String>[for (final GuardianRelationship r in family) r.id];
    final String who = GuardianLocationSection.who(family);
    final AsyncValue<bool> choice = ref.watch(guardianSharingProvider(uid));
    final bool on = choice.value ?? false;
    final LocationAccess? access = ref.watch(locationAccessProvider).value;
    final DateTime now = ref.watch(locationClockProvider)();
    final Set<(Shared, String)> stopping = ref.watch(stoppingSharingProvider);
    final bool removing = ids.any((String id) => stopping.contains((Shared.guardianLocation, id)));

    // The same fix goes to everyone at once; the newest stored one is the last.
    SharedLocation? last;
    bool known = true;
    for (final String id in ids) {
      final AsyncValue<SharedLocation?> share = ref.watch(guardianSharedLocationProvider(id));
      known = known && share.hasValue;
      final SharedLocation? l = share.value;
      if (l != null && (last == null || l.recordedAt.isAfter(last.recordedAt))) last = l;
    }
    final TextTheme textTheme = context.textTheme;
    final TextStyle? quiet = textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary);

    // 48dp controls on every platform, as in the family panel.
    return Theme(
      data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        child: ValueListenableBuilder<SharingActivity>(
          valueListenable: ref.watch(guardianLocationSharerProvider).activity,
          builder: (BuildContext context, SharingActivity activity, _) {
            final DateTime? sent = activity.lastSentAt;
            final bool blocked = on && access != null && access != LocationAccess.granted;
            final String state = removing
                ? 'Removing. Your last location may still be seen until the server confirms this.'
                : !choice.hasValue
                    ? 'Checking whether this is on…'
                    : blocked
                        ? (access == LocationAccess.servicesDisabled
                            ? 'On, but location services are turned off on this device, so no location is being sent.'
                            : 'On, but Guardian isn\'t allowed to use your location, so none is being sent.')
                        : on
                            ? (last == null
                                ? 'On. Waiting for the first location.'
                                : 'On. Last sent ${LocationText.age(last.recordedAt, now)}.')
                            : last != null
                                ? 'Off. Your location from ${LocationText.age(last.recordedAt, now)} can still be seen.'
                                : known
                                    ? 'Off. Your location can\'t be seen.'
                                    : 'Off. Couldn\'t check yet whether an earlier location can still be seen.';
            final DateTime? unconfirmed = activity.unconfirmedFixAt;
            final bool confirmedSince =
                unconfirmed != null && last != null && !last.recordedAt.isBefore(unconfirmed);
            final String? problem = _problem ??
                (on && !blocked && activity.lastFailure != null && !confirmedSince
                    ? '${LocationText.failure(activity.lastFailure!)} Guardian will try again.'
                    : null);
            final LocationAccess? settingsFor = _settingsFor ?? (blocked ? access : null);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SectionHeader(title: 'Your location'),
                const SizedBox(height: AppSpacing.xs),
                // Null until the server has confirmed the first one sent.
                SuccessPulse(
                  trigger: _turnedOn && sent != null && sent != _sentBefore ? true : null,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Share my location', style: textTheme.titleMedium),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xxs),
                      child: Text(GuardianLocationSection.explanation(who), style: quiet),
                    ),
                    value: on,
                    onChanged: !choice.hasValue || _changing ? null : (bool v) => _set(uid, ids, v),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(GuardianLocationSection.whatTheySee, style: quiet),
                const SizedBox(height: AppSpacing.sm),
                // Its age changes each minute, which isn't worth announcing.
                Semantics(
                  liveRegion: last == null || removing,
                  child: Text(state, style: textTheme.bodyLarge),
                ),
                if (problem != null)
                  Semantics(liveRegion: true, child: Text(problem, style: textTheme.bodyLarge)),
                if (settingsFor != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: () => _openSettings(settingsFor),
                      child: Text(settingsFor == LocationAccess.servicesDisabled
                          ? 'Open location settings'
                          : 'Open app settings'),
                    ),
                  ),
                if (last != null && !removing)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: AppColors.error,
                      ),
                      onPressed: _changing ? null : () => _remove(uid, ids),
                      child: Text(on ? 'Turn off and remove my location' : 'Remove my location'),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Sends a guardian's own location to everyone they protect while they have
/// that on and Guardian is in the foreground. Renders nothing.
class GuardianLocationRunner extends ConsumerStatefulWidget {
  const GuardianLocationRunner({super.key});

  @override
  ConsumerState<GuardianLocationRunner> createState() => _GuardianLocationRunnerState();
}

class _GuardianLocationRunnerState extends ConsumerState<GuardianLocationRunner> {
  late final AppLifecycleListener _lifecycle;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => setState(() {
        _foreground = true;
        ref.invalidate(locationAccessProvider);
      }),
      onHide: () {
        _foreground = false;
        ref.read(guardianLocationSharerProvider).stop();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final GuardianLocationSharer sharer = ref.watch(guardianLocationSharerProvider); // Keeps it alive.
    final List<GuardianRelationship> family =
        ref.watch(guardianRelationshipsProvider).value ?? const <GuardianRelationship>[];
    final bool on = family.isNotEmpty &&
        (ref.watch(guardianSharingProvider(family.first.guardianUid)).value ?? false);
    final List<String> ids = <String>[
      if (on) for (final GuardianRelationship r in family) r.id,
    ]..sort();
    // After the frame: starting tells the switch, which may be building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _foreground ? sharer.start(ids) : sharer.stop();
    });
    return const SizedBox.shrink();
  }
}
