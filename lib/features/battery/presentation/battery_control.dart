import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../location/presentation/location_text.dart';
import '../../location/providers/location_providers.dart';
import '../../location/providers/stopping_sharing.dart';
import '../../family/services/confirmed_write.dart';
import '../battery.dart';

/// Protected person: whether one guardian sees their battery level.
class BatteryControl extends ConsumerStatefulWidget {
  const BatteryControl({super.key, required this.relationshipId, required this.who, this.onTurnedOn});

  final String relationshipId;

  /// The guardian's name.
  final String who;

  /// The server confirmed turning it on.
  final VoidCallback? onTurnedOn;

  /// What turning it on means. Shown until it is on.
  static String explanation(String who) =>
      '$who can see how charged this device is, so silence is easier to understand.';

  @override
  ConsumerState<BatteryControl> createState() => _BatteryControlState();
}

class _BatteryControlState extends ConsumerState<BatteryControl> {
  bool _changing = false;
  bool _failed = false;

  Future<void> _set(bool on) async {
    setState(() {
      _changing = true;
      _failed = false;
    });
    final String id = widget.relationshipId;
    // Captured: it may finish long after this screen is gone.
    final StoppingSharing stopping = ref.read(stoppingSharingProvider.notifier);
    void done() => stopping.done(Shared.battery, id);
    on ? done() : stopping.start(Shared.battery, id);
    final BatteryRepository repository = ref.read(batteryRepositoryProvider);
    if (!on) ref.read(batterySharerProvider(widget.relationshipId)).stop();
    bool failed = false;
    try {
      await (on ? repository.enable(id) : repository.disable(id, onSettledLate: done));
      done();
    } on WriteException catch (error) {
      failed = true;
      if (error.failure != WriteFailure.unconfirmed) done();
    } catch (_) {
      failed = true;
      done();
    }
    if (mounted) {
      setState(() {
        _changing = false;
        _failed = failed;
      });
      if (on && !failed) widget.onTurnedOn?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = context.textTheme;
    final AsyncValue<BatteryShare?> share = ref.watch(batteryShareProvider(widget.relationshipId));
    final BatteryReading? latest = share.value?.latest;
    final DateTime now = ref.watch(locationClockProvider)();
    final bool stopping =
        ref.watch(stoppingSharingProvider).contains((Shared.battery, widget.relationshipId));
    final bool failed = _failed && !(stopping && share.value == null);

    final String state = !share.hasValue
        ? 'Checking whether battery sharing is on…'
        : share.value == null
            ? (stopping
                ? 'Turning off. ${widget.who} may still see the last level until the server confirms this.'
                : 'Off. ${widget.who} can\'t see your battery level.')
            : latest == null
                ? 'On. Waiting for the first reading.'
                : 'On. Last sent ${LocationText.age(latest.recordedAt, now)}: ${latest.level}%.';

    final Widget control = SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('Battery sharing', style: textTheme.titleMedium),
      subtitle: share.value != null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs),
              child: Text(
                BatteryControl.explanation(widget.who),
                style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
              ),
            ),
      value: share.value != null,
      onChanged: !share.hasValue || _changing ? null : _set,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (AppMotion.reduced(context))
          control
        else
          AnimatedSize(
            duration: AppMotion.standard,
            curve: AppMotion.change,
            alignment: Alignment.topCenter,
            child: control,
          ),
        SizedBox(height: share.value != null ? 0 : AppSpacing.xs),
        // A reading's age changes each minute, which isn't worth announcing.
        Semantics(liveRegion: latest == null, child: Text(state, style: textTheme.bodyLarge)),
        if (failed)
          Semantics(
            liveRegion: true,
            child: Text('Couldn\'t confirm the change. Check your connection.', style: textTheme.bodyLarge),
          ),
      ],
    );
  }
}

/// Sends this device's battery level to one guardian while sharing is on and
/// the app is in the foreground. Renders nothing.
class BatteryRunner extends ConsumerStatefulWidget {
  const BatteryRunner({super.key, required this.relationshipId});

  final String relationshipId;

  @override
  ConsumerState<BatteryRunner> createState() => _BatteryRunnerState();
}

class _BatteryRunnerState extends ConsumerState<BatteryRunner> {
  late final AppLifecycleListener _lifecycle;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _foreground = true;
        _sync();
      },
      onHide: () {
        _foreground = false;
        _sync();
      },
    );
    ref.listenManual<AsyncValue<BatteryShare?>>(
      batteryShareProvider(widget.relationshipId),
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
    final BatterySharer sharer = ref.read(batterySharerProvider(widget.relationshipId));
    final bool on = ref.read(batteryShareProvider(widget.relationshipId)).value != null;
    on && _foreground ? sharer.start(widget.relationshipId) : sharer.stop();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(batterySharerProvider(widget.relationshipId)); // Keeps it alive.
    return const SizedBox.shrink();
  }
}
