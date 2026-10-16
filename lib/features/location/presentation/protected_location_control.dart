import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../controllers/location_sharers.dart';
import '../models/location_models.dart';
import '../providers/location_providers.dart';
import 'location_text.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Protected person: location sharing consent and its honest state.
// Two separate things are shown separately: their choice (the switch, stored
// as the consent document) and whether this device can actually provide a
// location (OS permission / services). "On" never implies "sent": only a fix
// the server confirmed storing is shown as sent (see LocationRepository).
// ─────────────────────────────────────────────────────────────────────────────
class ProtectedLocationControl extends ConsumerStatefulWidget {
  const ProtectedLocationControl({super.key, required this.relationshipId});

  final String relationshipId;

  static const String explanation =
      'Your guardian can receive your location about every 15 minutes while '
      'Guardian is open on this device. You can stop sharing at any time.';

  @override
  ConsumerState<ProtectedLocationControl> createState() => _ProtectedLocationControlState();
}

class _ProtectedLocationControlState extends ConsumerState<ProtectedLocationControl> {
  bool _changing = false;
  LocationFailure? _problem;

  Future<void> _turnOn() async {
    setState(() {
      _changing = true;
      _problem = null;
    });
    try {
      final LocationAccess access = await ref.read(deviceLocationSourceProvider).requestAccess();
      ref.invalidate(locationAccessProvider);
      if (access != LocationAccess.granted) {
        _done(LocationException.forAccess(access));
        return;
      }
      await ref.read(locationRepositoryProvider).enableProtectedPersonSharing(widget.relationshipId);
      _done(null);
    } on LocationException catch (error) {
      _done(error.failure);
    } catch (_) {
      _done(LocationFailure.writeFailed);
    }
  }

  Future<void> _turnOff() async {
    setState(() {
      _changing = true;
      _problem = null;
    });
    // Stop attempting first, so nothing more is sent once "off" is chosen.
    ref.read(protectedPersonLocationSharerProvider).stop();
    try {
      await ref.read(locationRepositoryProvider).disableProtectedPersonSharing(widget.relationshipId);
      _done(null);
    } on LocationException catch (error) {
      _done(error.failure);
    } catch (_) {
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
    final ProtectedPersonLocationSharer sharer = ref.watch(protectedPersonLocationSharerProvider);
    final DateTime now = ref.watch(locationClockProvider)();

    final bool known = share.hasValue;
    final bool on = share.value != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // One control: label, explanation and switch read together.
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Location sharing', style: textTheme.titleMedium),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xxs),
            child: Text(
              ProtectedLocationControl.explanation,
              style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
          ),
          value: on,
          onChanged: !known || _changing ? null : (bool value) => value ? _turnOn() : _turnOff(),
        ),
        const SizedBox(height: AppSpacing.sm),
        ValueListenableBuilder<SharingActivity>(
          valueListenable: sharer.activity,
          builder: (BuildContext context, SharingActivity activity, _) => _StatusLines(
            known: known,
            share: share.value,
            access: access,
            activity: activity,
            problem: _problem,
            now: now,
            onOpenSettings: _openSettings,
          ),
        ),
      ],
    );
  }
}

class _StatusLines extends StatelessWidget {
  const _StatusLines({
    required this.known,
    required this.share,
    required this.access,
    required this.activity,
    required this.problem,
    required this.now,
    required this.onOpenSettings,
  });

  final bool known;
  final ProtectedPersonLocationShare? share;
  final LocationAccess? access;
  final SharingActivity activity;
  final LocationFailure? problem;
  final DateTime now;
  final Future<void> Function(LocationAccess access) onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final List<String> lines = <String>[];
    LocationAccess? settingsFor;

    if (!known) {
      lines.add('Checking whether location sharing is on…');
    } else if (share == null) {
      lines.add('Off. Your guardian can\'t see your location.');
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
        lines.add('On. Last location update was ${LocationText.age(latest.recordedAt, now)}.');
      } else {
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
    final LocationFailure? choiceProblem = problem;
    if (choiceProblem != null) {
      lines.add(LocationText.failure(choiceProblem));
      if (choiceProblem == LocationFailure.permissionDeniedForever) {
        settingsFor = LocationAccess.deniedForever;
      } else if (choiceProblem == LocationFailure.servicesDisabled) {
        settingsFor = LocationAccess.servicesDisabled;
      }
    }

    final textTheme = context.textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Announced when it changes; text, never colour alone.
        Semantics(
          liveRegion: true,
          child: Text(lines.join('\n'), style: textTheme.bodyLarge),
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
    // Start or stop whenever the consent document appears or disappears.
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
    final bool on = ref.read(protectedPersonShareProvider(widget.relationshipId)).value != null;
    final ProtectedPersonLocationSharer sharer = ref.read(protectedPersonLocationSharerProvider);
    if (on && _foreground) {
      sharer.start(widget.relationshipId);
    } else {
      sharer.stop();
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
