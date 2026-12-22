import 'dart:async';

import 'package:flutter_riverpod/misc.dart';
import 'package:guardian/features/location/models/location_models.dart';
import 'package:guardian/features/location/providers/guardian_sharing.dart';
import 'package:guardian/features/location/providers/location_providers.dart';
import 'package:guardian/features/location/repositories/location_repository.dart';
import 'package:guardian/features/location/services/device_location_source.dart';

import 'family_fakes.dart';

/// In-memory [LocationRepository]: per-relationship state, broadcast to
/// watchers, with every write recorded and an optional injected failure.
class FakeLocationRepository implements LocationRepository {
  FakeLocationRepository({
    Map<String, ProtectedPersonLocationShare?>? shares,
    Map<String, SharedLocation?>? guardianLocations,
  })  : shares = <String, ProtectedPersonLocationShare?>{...?shares},
        guardianLocations = <String, SharedLocation?>{...?guardianLocations};

  final Map<String, ProtectedPersonLocationShare?> shares;
  final Map<String, SharedLocation?> guardianLocations;
  final List<String> calls = <String>[];
  final List<(String, DeviceLocation)> recorded = <(String, DeviceLocation)>[];
  final List<(List<String>, DeviceLocation)> guardianShares = <(List<String>, DeviceLocation)>[];

  /// When set, every write throws this.
  LocationFailure? failWith;

  /// When set, writes wait for it (to observe in-progress states).
  Completer<void>? gate;

  /// What the queued write does once it reaches the server.
  void Function()? settleLate;

  final StreamController<void> _changes = StreamController<void>.broadcast();

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  @override
  Stream<ProtectedPersonLocationShare?> watchProtectedPersonShare(String relationshipId) =>
      _watch(() => shares[relationshipId]);

  @override
  Stream<SharedLocation?> watchGuardianLocation(String relationshipId) =>
      _watch(() => guardianLocations[relationshipId]);

  Future<void> _write(String call, void Function() apply) async {
    calls.add(call);
    if (gate != null) await gate!.future;
    final LocationFailure? failure = failWith;
    if (failure != null) throw LocationException(failure);
    apply();
    _changes.add(null);
  }

  @override
  Future<void> enableProtectedPersonSharing(String relationshipId) => _write(
        'enable:$relationshipId',
        () => shares[relationshipId] = ProtectedPersonLocationShare(enabledAt: DateTime(2026)),
      );

  @override
  Future<void> pauseProtectedPersonSharing(String relationshipId) => _write(
        'pause:$relationshipId',
        () => shares[relationshipId] = pausedShare(shares[relationshipId], at: DateTime.now()),
      );

  @override
  Future<void> resumeProtectedPersonSharing(String relationshipId) => _write(
        'resume:$relationshipId',
        () {
          final SharedLocation? l = shares[relationshipId]?.latest;
          shares[relationshipId] = ProtectedPersonLocationShare(
            enabledAt: shares[relationshipId]?.enabledAt,
            latest: l == null ? null : _copy(l, pausedAt: null),
          );
        },
      );

  @override
  Future<void> removeGuardianLocation(List<String> relationshipIds, {void Function()? onSettledLate}) {
    settleLate = onSettledLate;
    return _write('remove:${relationshipIds.join(',')}', () {
      for (final String id in relationshipIds) {
        guardianLocations[id] = null;
      }
    });
  }

  /// [share] as stored once paused; with no [at], as this device shows it
  /// before the server has confirmed.
  static ProtectedPersonLocationShare pausedShare(ProtectedPersonLocationShare? share, {DateTime? at}) =>
      ProtectedPersonLocationShare(
        enabledAt: share?.enabledAt,
        latest: share?.latest == null ? null : _copy(share!.latest!, pausedAt: at),
        paused: true,
        pausedAt: at,
      );

  static SharedLocation _copy(SharedLocation l, {DateTime? pausedAt}) => SharedLocation(
        latitude: l.latitude,
        longitude: l.longitude,
        accuracyMeters: l.accuracyMeters,
        recordedAt: l.recordedAt,
        receivedAt: l.receivedAt,
        pausedAt: pausedAt,
      );

  @override
  Future<void> disableProtectedPersonSharing(String relationshipId, {void Function()? onSettledLate}) {
    settleLate = onSettledLate;
    return _write('disable:$relationshipId', () => shares[relationshipId] = null);
  }

  @override
  Future<void> recordProtectedPersonLocation(String relationshipId, DeviceLocation location) =>
      _write('record:$relationshipId', () {
        recorded.add((relationshipId, location));
        shares[relationshipId] = ProtectedPersonLocationShare(
          enabledAt: shares[relationshipId]?.enabledAt,
          latest: shared(location),
        );
      });

  @override
  Future<void> shareGuardianLocation(List<String> relationshipIds, DeviceLocation location) =>
      _write('share:${relationshipIds.join(',')}', () {
        guardianShares.add((List<String>.of(relationshipIds), location));
        for (final String id in relationshipIds) {
          guardianLocations[id] = shared(location);
        }
      });

  /// Changes stored state as another device would, and notifies watchers.
  void push(void Function() change) {
    change();
    _changes.add(null);
  }

  static SharedLocation shared(DeviceLocation l) => SharedLocation(
        latitude: l.latitude,
        longitude: l.longitude,
        accuracyMeters: l.accuracyMeters,
        recordedAt: l.recordedAt,
      );
}

/// In-memory [GuardianSharingStore]: what is kept on the device.
class FakeGuardianSharingStore implements GuardianSharingStore {
  FakeGuardianSharingStore([Set<String> on = const <String>{}]) : on = <String>{...on};

  final Set<String> on;
  bool failing = false;

  @override
  Future<bool> read(String uid) async => failing ? throw StateError('unreadable') : on.contains(uid);

  @override
  Future<void> write(String uid, bool value) async {
    if (failing) throw StateError('full');
    value ? on.add(uid) : on.remove(uid);
  }
}

/// Scripted [DeviceLocationSource]: no platform calls.
class FakeDeviceLocationSource implements DeviceLocationSource {
  FakeDeviceLocationSource({
    this.access = LocationAccess.granted,
    LocationAccess? afterRequest,
    this.fix,
    this.fixFailure,
  }) : afterRequest = afterRequest ?? access;

  LocationAccess access;

  /// What [requestAccess] grants when access is [LocationAccess.denied].
  LocationAccess afterRequest;

  DeviceLocation? fix;
  LocationFailure? fixFailure;

  /// When set, [currentLocation] waits for it.
  Completer<void>? gate;

  int checks = 0;
  int requests = 0;
  int fixes = 0;
  int appSettingsOpened = 0;
  int locationSettingsOpened = 0;

  @override
  Future<LocationAccess> checkAccess() async {
    checks++;
    return access;
  }

  @override
  Future<LocationAccess> requestAccess() async {
    requests++;
    if (access == LocationAccess.denied) access = afterRequest;
    return access;
  }

  @override
  Future<DeviceLocation> currentLocation() async {
    fixes++;
    if (gate != null) await gate!.future;
    final LocationFailure? failure = fixFailure;
    if (failure != null) throw LocationException(failure);
    return fix ?? DeviceLocation(latitude: 12.9716, longitude: 77.5946, recordedAt: DateTime(2026));
  }

  @override
  Future<bool> openAppSettings() async {
    appSettingsOpened++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettingsOpened++;
    return true;
  }
}

/// Overrides that keep location off the network and off the platform in
/// widget tests. Without arguments: nothing shared, sharing off. The other
/// family features are faked too ([familyOverrides], or pass [family]).
List<Override> locationOverrides({
  FakeLocationRepository? repository,
  FakeDeviceLocationSource? source,
  FakeGuardianSharingStore? store,
  DateTime Function()? now,
  List<Override>? family,
}) =>
    <Override>[
      ...(family ?? familyOverrides()),
      locationRepositoryProvider.overrideWithValue(repository ?? FakeLocationRepository()),
      deviceLocationSourceProvider.overrideWithValue(source ?? FakeDeviceLocationSource()),
      guardianSharingStoreProvider.overrideWithValue(store ?? FakeGuardianSharingStore()),
      if (now != null) locationClockProvider.overrideWithValue(now),
    ];
