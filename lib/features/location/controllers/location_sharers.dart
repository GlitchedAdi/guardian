import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/location_models.dart';
import '../repositories/location_repository.dart';
import '../services/device_location_source.dart';

/// What this device has actually sent, for honest status
/// text. Never contains coordinates.
@immutable
class SharingActivity {
  const SharingActivity({this.inProgress = false, this.lastSentAt, this.lastFailure, this.unconfirmedFixAt});

  final bool inProgress;

  /// recordedAt of the last fix the server confirmed storing for this device.
  final DateTime? lastSentAt;

  /// Why the most recent attempt failed; null when it succeeded.
  final LocationFailure? lastFailure;

  /// recordedAt of the fix whose write the most recent attempt couldn't
  /// confirm (it may still be queued and arrive later); null otherwise.
  final DateTime? unconfirmedFixAt;

  SharingActivity copyWith({bool? inProgress}) => SharingActivity(
        inProgress: inProgress ?? this.inProgress,
        lastSentAt: lastSentAt,
        lastFailure: lastFailure,
        unconfirmedFixAt: unconfirmedFixAt,
      );
}

/// Periodic sharing while Guardian is open on this device: one attempt when started (or resumed), then about every
/// [interval]. Each attempt checks permission (never prompts), obtains one fix
/// and stores it. Nothing runs when stopped, and a fix obtained after sharing
/// was stopped is discarded rather than sent.
abstract class PeriodicLocationSharer {
  PeriodicLocationSharer({
    required this._source,
    this.interval = LocationSharingPolicy.interval,
    Timer Function(Duration, void Function(Timer))? periodicTimer,
  }) : _periodicTimer = periodicTimer ?? Timer.periodic;

  final DeviceLocationSource _source;
  final Duration interval;
  final Timer Function(Duration, void Function(Timer)) _periodicTimer;

  final ValueNotifier<SharingActivity> activity = ValueNotifier<SharingActivity>(const SharingActivity());

  List<String>? _ids;
  Timer? _timer;
  bool _busy = false;
  bool _disposed = false;

  bool get isRunning => _timer != null;

  /// Stores [fix]; completes once the server has confirmed it.
  @protected
  Future<void> send(List<String> relationshipIds, DeviceLocation fix);

  /// Starts (or keeps) sharing through [relationshipIds], attempting right away.
  @protected
  void run(List<String> relationshipIds) {
    if (_disposed) return;
    if (_timer != null && listEquals(_ids, relationshipIds)) return;
    stop();
    _ids = List<String>.unmodifiable(relationshipIds);
    _timer = _periodicTimer(interval, (_) => attempt());
    attempt();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _ids = null;
  }

  /// One attempt. Overlapping attempts are skipped.
  Future<void> attempt() async {
    final List<String>? ids = _ids;
    if (ids == null || _busy || _disposed) return;
    _busy = true;
    activity.value = activity.value.copyWith(inProgress: true);
    final DateTime? previous = activity.value.lastSentAt;
    try {
      final LocationAccess access = await _source.checkAccess();
      if (access != LocationAccess.granted) {
        throw LocationException(LocationException.forAccess(access));
      }
      final DeviceLocation fix = await _source.currentLocation();
      // Sharing stopped or moved while the fix was being obtained: drop it.
      if (_disposed || !listEquals(_ids, ids)) {
        _finish(SharingActivity(lastSentAt: previous));
        return;
      }
      try {
        await send(ids, fix);
      } on LocationException catch (error) {
        _finish(SharingActivity(lastSentAt: previous, lastFailure: error.failure, unconfirmedFixAt: fix.recordedAt));
        return;
      } catch (_) {
        _finish(SharingActivity(
            lastSentAt: previous, lastFailure: LocationFailure.writeFailed, unconfirmedFixAt: fix.recordedAt));
        return;
      }
      // Only now, after the server confirmed it.
      _finish(SharingActivity(lastSentAt: fix.recordedAt));
    } on LocationException catch (error) {
      _finish(SharingActivity(lastSentAt: previous, lastFailure: error.failure));
    } catch (_) {
      _finish(SharingActivity(lastSentAt: previous, lastFailure: LocationFailure.writeFailed));
    } finally {
      _busy = false;
      // Someone else is to get it by now: don't make them wait an interval.
      if (_ids != null && !listEquals(_ids, ids)) unawaited(attempt());
    }
  }

  void _finish(SharingActivity next) {
    if (!_disposed) activity.value = next;
  }

  void dispose() {
    _disposed = true;
    stop();
    activity.dispose();
  }
}

/// A protected person's location, for one guardian.
class ProtectedPersonLocationSharer extends PeriodicLocationSharer {
  ProtectedPersonLocationSharer({
    required this._repository,
    required super.source,
    super.interval,
    super.periodicTimer,
  });

  final LocationRepository _repository;

  void start(String relationshipId) => run(<String>[relationshipId]);

  @override
  Future<void> send(List<String> relationshipIds, DeviceLocation fix) =>
      _repository.recordProtectedPersonLocation(relationshipIds.single, fix);
}

/// A guardian's own location, for everyone they protect: the same fix to all.
class GuardianLocationSharer extends PeriodicLocationSharer {
  GuardianLocationSharer({
    required this._repository,
    required super.source,
    super.interval,
    super.periodicTimer,
  });

  final LocationRepository _repository;

  /// With nobody to share with, this stops.
  void start(List<String> relationshipIds) =>
      relationshipIds.isEmpty ? stop() : run(relationshipIds);

  @override
  Future<void> send(List<String> relationshipIds, DeviceLocation fix) =>
      _repository.shareGuardianLocation(relationshipIds, fix);
}
