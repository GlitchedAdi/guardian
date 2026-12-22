import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../controllers/location_sharers.dart';
import '../models/location_models.dart';
import '../providers/location_providers.dart';
import '../providers/stopping_sharing.dart';
import '../repositories/location_repository.dart';
import 'location_text.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Protected person: location sharing consent and its honest state.
// Turning the switch off pauses: the guardian keeps the last location and sees
// when it was paused, which is said before and after. Removing it is separate.
// Two separate things are shown separately: their choice (the switch, stored
// as the consent document) and whether this device can actually provide a
// location (OS permission / services). "On" never implies "sent": only a fix
// the server confirmed storing is shown as sent (see LocationRepository).
// ─────────────────────────────────────────────────────────────────────────────
class ProtectedLocationControl extends ConsumerStatefulWidget {
  const ProtectedLocationControl({super.key, required this.relationshipId, required this.who, this.onResumed});

  final String relationshipId;

  /// The server confirmed the end of a pause.
  final VoidCallback? onResumed;

  /// The guardian this is about, by name.
  final String who;

  /// Shown before turning it on: this is what they agree to.
  static String explanation(String who) =>
      '$who can receive your location about every 15 minutes while '
      'Guardian is open on this device. You can pause at any time: $who then '
      'keeps your last location and sees when you paused, until you remove it.';

  @override
  ConsumerState<ProtectedLocationControl> createState() => _ProtectedLocationControlState();
}

/// What was asked for last, so that a failure says what didn't happen.
enum _Change { resume, pause, remove }

class _ProtectedLocationControlState extends ConsumerState<ProtectedLocationControl> {
  bool _changing = false;
  _Change _asked = _Change.resume;
  LocationFailure? _problem;

  void _begin(_Change change) => setState(() {
        _changing = true;
        _asked = change;
        _problem = null;
      });

  Future<void> _turnOn({required bool paused}) async {
    _begin(_Change.resume);
    ref.read(stoppingSharingProvider.notifier).done(Shared.location, widget.relationshipId);
    try {
      final LocationAccess access = await ref.read(deviceLocationSourceProvider).requestAccess();
      if (!mounted) return;
      ref.invalidate(locationAccessProvider);
      if (access != LocationAccess.granted) {
        _done(LocationException.forAccess(access));
        return;
      }
      final LocationRepository repository = ref.read(locationRepositoryProvider);
      await (paused
          ? repository.resumeProtectedPersonSharing(widget.relationshipId)
          : repository.enableProtectedPersonSharing(widget.relationshipId));
      _done(null);
      if (paused && mounted) widget.onResumed?.call();
    } on LocationException catch (error) {
      _done(error.failure);
    } catch (_) {
      _done(LocationFailure.writeFailed);
    }
  }

  Future<void> _pause() async {
    _begin(_Change.pause);
    // Stop attempting first, so nothing more is sent once "off" is chosen.
    ref.read(protectedPersonLocationSharerProvider(widget.relationshipId)).stop();
    try {
      await ref.read(locationRepositoryProvider).pauseProtectedPersonSharing(widget.relationshipId);
      _done(null);
    } on LocationException catch (error) {
      _done(error.failure);
    } catch (_) {
      _done(LocationFailure.writeFailed);
    }
  }

  Future<void> _remove() async {
    _begin(_Change.remove);
    // Captured: it may finish long after this screen is gone.
    final StoppingSharing stopping = ref.read(stoppingSharingProvider.notifier)
      ..start(Shared.location, widget.relationshipId);
    void done() => stopping.done(Shared.location, widget.relationshipId);
    ref.read(protectedPersonLocationSharerProvider(widget.relationshipId)).stop();
    try {
      await ref.read(locationRepositoryProvider).disableProtectedPersonSharing(
            widget.relationshipId,
            onSettledLate: done,
          );
      done();
      _done(null);
    } on LocationException catch (error) {
      if (error.failure != LocationFailure.network) done();
      _done(error.failure);
    } catch (_) {
      done();
      _done(LocationFailure.writeFailed);
    }
  }

  void _done(LocationFailure? problem) {
    if (!mounted) return;
    setState(() {
      _changing = false;
      _problem = problem;
    });
  }

  /// Null once what was asked for shows anyway.
  String? _problemLine(ProtectedPersonLocationShare? share, {required bool stopping}) {
    final LocationFailure? problem = _problem;
    if (problem == null) return null;
    return switch (_asked) {
      _Change.pause => share == null || share.paused
          ? null
          : 'Couldn\'t pause, so ${widget.who} may still get your location. Try again, or remove '
              'your location.',
      _Change.remove => share == null ? null : 'Couldn\'t remove your location. Try again.',
      _Change.resume => stopping && share == null ? null : LocationText.failure(problem),
    };
  }

  Future<void> _openSettings(LocationAccess access) async {
    final source = ref.read(deviceLocationSourceProvider);
    await (access == LocationAccess.servicesDisabled
        ? source.openLocationSettings()
        : source.openAppSettings());
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final AsyncValue<ProtectedPersonLocationShare?> share =
        ref.watch(protectedPersonShareProvider(widget.relationshipId));
    final LocationAccess? access = ref.watch(locationAccessProvider).value;
    final ProtectedPersonLocationSharer sharer =
        ref.watch(protectedPersonLocationSharerProvider(widget.relationshipId));
    final DateTime now = ref.watch(locationClockProvider)();

    final bool known = share.hasValue;
    final bool paused = share.value?.paused ?? false;
    final bool on = share.value != null && !paused;
    final bool stopping = ref
        .watch(stoppingSharingProvider)
        .contains((Shared.location, widget.relationshipId));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // One control: label, explanation and switch read together.
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Location sharing', style: textTheme.titleMedium),
          subtitle: on
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xxs),
                  child: Text(
                    ProtectedLocationControl.explanation(widget.who),
                    style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
                  ),
                ),
          value: on,
          onChanged: !known || _changing ? null : (bool value) => value ? _turnOn(paused: paused) : _pause(),
        ),
        const SizedBox(height: AppSpacing.sm),
        ValueListenableBuilder<SharingActivity>(
          valueListenable: sharer.activity,
          builder: (BuildContext context, SharingActivity activity, _) => _StatusLines(
            who: widget.who,
            known: known,
            share: share.value,
            access: access,
            activity: activity,
            stopping: stopping,
            problem: _problemLine(share.value, stopping: stopping),
            settingsFor: switch (_problem) {
              LocationFailure.permissionDeniedForever => LocationAccess.deniedForever,
              LocationFailure.servicesDisabled => LocationAccess.servicesDisabled,
              _ => null,
            },
            now: now,
            onOpenSettings: _openSettings,
          ),
        ),
        // Also when pausing fails: a way to stop that doesn't depend on it.
        if (paused || (on && _asked == _Change.pause && _problem != null))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.standard,
                minimumSize: const Size(48, 48),
                foregroundColor: AppColors.error,
              ),
              onPressed: _changing ? null : _remove,
              child: const Text('Remove my last location'),
            ),
          ),
      ],
    );
  }
}

class _StatusLines extends StatelessWidget {
  const _StatusLines({
    required this.who,
    required this.known,
    required this.share,
    required this.access,
    required this.activity,
    required this.stopping,
    required this.problem,
    required this.settingsFor,
    required this.now,
    required this.onOpenSettings,
  });

  final String who;
  final bool known;
  final ProtectedPersonLocationShare? share;
  final LocationAccess? access;
  final SharingActivity activity;
  final bool stopping;
  final String? problem;

  /// Where the problem can be solved.
  final LocationAccess? settingsFor;
  final DateTime now;
  final Future<void> Function(LocationAccess access) onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final List<String> lines = <String>[];
    // Its age changes each minute, which isn't worth announcing.
    bool ages = false;
    LocationAccess? settingsFor = this.settingsFor;

    if (!known) {
      lines.add('Checking whether location sharing is on…');
    } else if (share == null) {
      lines.add(stopping
          ? 'Removing. $who may still see your last location until the server confirms this.'
          : 'Off. $who can\'t see your location.');
    } else if (share!.pausing) {
      lines.add('Pausing. Nothing more is sent, but $who may not see that you paused until the '
          'server confirms this.');
    } else if (share!.paused) {
      lines.add(share!.latest == null
          ? 'Paused. $who can see when you paused.'
          : 'Paused. $who can still see your last location and when you paused.');
    } else {
      final SharedLocation? latest = share!.latest;
      if (access != null && access != LocationAccess.granted) {
        lines.add(access == LocationAccess.servicesDisabled
            ? 'On, but location services are turned off on this device, so no location is being sent.'
            : 'On, but location access is required for Guardian to receive your location.');
        settingsFor = access;
      } else if (latest == null) {
        lines.add('On. Waiting for the first location update.');
      } else if (latest.isStale(now)) {
        ages = true;
        lines.add('On. Last location update was ${LocationText.age(latest.recordedAt, now)}.');
      } else {
        ages = true;
        lines.add('On. Last sent ${LocationText.age(latest.recordedAt, now)}.');
      }
      final LocationFailure? failed = activity.lastFailure;
      // A write that wasn't confirmed in time can still be stored later; once
      // the server confirms that fix (or a newer one), the failure is over.
      final DateTime? unconfirmed = activity.unconfirmedFixAt;
      final bool confirmedSince =
          unconfirmed != null && latest != null && !latest.recordedAt.isBefore(unconfirmed);
      if (failed != null && settingsFor == null && !confirmedSince) {
        lines.add('${LocationText.failure(failed)} Guardian will try again.');
      }
    }
    if (problem case final String problem?) lines.add(problem);

    final textTheme = context.textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Announced when it changes; text, never colour alone.
        Semantics(liveRegion: !ages, child: Text(lines.first, style: textTheme.bodyLarge)),
        if (lines.length > 1)
          Semantics(
            liveRegion: true,
            child: Text(lines.skip(1).join('\n'), style: textTheme.bodyLarge),
          ),
        if (settingsFor != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: TextButton(
              style: TextButton.styleFrom(visualDensity: VisualDensity.standard),
              onPressed: () => onOpenSettings(settingsFor!),
              child: Text(settingsFor == LocationAccess.servicesDisabled
                  ? 'Open location settings'
                  : 'Open app settings'),
            ),
          ),
      ],
    );
  }
}

/// Runs the protected person's periodic sharing while sharing is on and the
/// app is in the foreground; stops it otherwise. Renders nothing.
class ProtectedLocationRunner extends ConsumerStatefulWidget {
  const ProtectedLocationRunner({super.key, required this.relationshipId});

  final String relationshipId;

  @override
  ConsumerState<ProtectedLocationRunner> createState() => _ProtectedLocationRunnerState();
}

class _ProtectedLocationRunnerState extends ConsumerState<ProtectedLocationRunner> {
  late final AppLifecycleListener _lifecycle;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _foreground = true;
        // Permission may have changed in system settings.
        ref.invalidate(locationAccessProvider);
        _sync();
      },
      onHide: () {
        _foreground = false;
        _sync();
      },
    );
    // Start or stop whenever sharing is turned on, paused or removed.
    ref.listenManual<AsyncValue<ProtectedPersonLocationShare?>>(
      protectedPersonShareProvider(widget.relationshipId),
      (_, _) => scheduleMicrotask(_sync),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _sync() {
    if (!mounted) return;
    final ProtectedPersonLocationShare? share =
        ref.read(protectedPersonShareProvider(widget.relationshipId)).value;
    // A pause counts from the moment it is chosen, also after a restart.
    final bool on = share != null && !share.paused;
    final ProtectedPersonLocationSharer sharer =
        ref.read(protectedPersonLocationSharerProvider(widget.relationshipId));
    if (on && _foreground) {
      sharer.start(widget.relationshipId);
    } else {
      sharer.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(protectedPersonLocationSharerProvider(widget.relationshipId)); // Keeps it alive.
    return const SizedBox.shrink();
  }
}
