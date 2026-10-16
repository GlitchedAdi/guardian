import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/location_models.dart';
import '../repositories/location_repository.dart';
import '../services/device_location_source.dart';

/// What the protected person's device has actually done, for honest status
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

/// Periodic sharing for the protected person, while Guardian is open on
/// their device: one attempt when started (or resumed), then about every
/// [interval]. Each attempt checks permission (never prompts), obtains one fix
/// and stores it. Nothing runs when stopped, and a fix obtained after sharing
/// was stopped is discarded rather than sent.
class ProtectedPersonLocationSharer {
  ProtectedPersonLocationSharer({
    required this._repository,
    required this._source,
    this.interval = LocationSharingPolicy.interval,
    Timer Function(Duration, void Function(Timer))? periodicTimer,
  }) : _periodicTimer = periodicTimer ?? Timer.periodic;

  final LocationRepository _repository;
  final DeviceLocationSource _source;
  final Duration interval;
  final Timer Function(Duration, void Function(Timer)) _periodicTimer;

  final ValueNotifier<SharingActivity> activity = ValueNotifier<SharingActivity>(const SharingActivity());

  String? _relationshipId;
  Timer? _timer;
  bool _busy = false;
  bool _disposed = false;

  bool get isRunning => _timer != null;
  String? get relationshipId => _relationshipId;

  /// Starts (or keeps) sharing for [relationshipId], attempting right away.
  void start(String relationshipId) {
    if (_disposed) return;
    if (_relationshipId == relationshipId && _timer != null) return;
    stop();
    _relationshipId = relationshipId;
    _timer = _periodicTimer(interval, (_) => attempt());
    attempt();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _relationshipId = null;
  }

  /// One attempt. Overlapping attempts are skipped.
  Future<void> attempt() async {
    final String? id = _relationshipId;
    if (id == null || _busy || _disposed) return;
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
      if (_relationshipId != id || _disposed) {
        _finish(SharingActivity(lastSentAt: previous));
        return;
      }
      try {
        await _repository.recordProtectedPersonLocation(id, fix);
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

/// The guardian's deliberate "Share my location": one fix, shared once with
/// the given accepted relationships. No timer, no repetition, no background.
class GuardianLocationSharer {
  GuardianLocationSharer({required this._repository, required this._source});

  final LocationRepository _repository;
  final DeviceLocationSource _source;

  /// Asks for permission if it can still be asked, obtains one fix and shares
  /// it. Returns the shared fix; throws [LocationException] otherwise.
  Future<DeviceLocation> share(List<String> relationshipIds) async {
    if (relationshipIds.isEmpty) {
      throw const LocationException(LocationFailure.noRecipients);
    }
    LocationAccess access = await _source.checkAccess();
    if (access == LocationAccess.denied) access = await _source.requestAccess();
    if (access != LocationAccess.granted) {
      throw LocationException(LocationException.forAccess(access));
    }
    final DeviceLocation fix = await _source.currentLocation();
    await _repository.shareGuardianLocation(relationshipIds, fix);
    return fix;
  }
}
