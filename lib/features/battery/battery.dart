import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/providers/auth_providers.dart';
import '../family/services/confirmed_write.dart';
import '../location/models/location_models.dart';

class BatteryReading {
  const BatteryReading({required this.level, required this.charging, required this.recordedAt});

  /// 0 to 100.
  final int level;
  final bool charging;
  final DateTime recordedAt;

  bool isStale(DateTime now) => now.difference(recordedAt) > LocationSharingPolicy.staleAfter;

  static BatteryReading? fromMap(Map<String, dynamic> map) {
    final Object? level = map['level'];
    final Object? recorded = map['recordedAt'];
    if (level is! int || level < 0 || level > 100 || recorded is! Timestamp) return null;
    return BatteryReading(level: level, charging: map['charging'] == true, recordedAt: recorded.toDate());
  }
}

/// Exists only while the protected person shares their battery level.
class BatteryShare {
  const BatteryShare({this.latest});

  final BatteryReading? latest;
}

/// This device's battery. Null when the device has none or won't say.
abstract class BatterySource {
  Future<BatteryReading?> read();
}

class DeviceBatterySource implements BatterySource {
  final Battery _battery = Battery();

  @override
  Future<BatteryReading?> read() async {
    try {
      final int level = await _battery.batteryLevel;
      final BatteryState state = await _battery.batteryState;
      if (level < 0 || level > 100) return null;
      return BatteryReading(
        level: level,
        charging: state == BatteryState.charging || state == BatteryState.full,
        recordedAt: DateTime.now(),
      );
    } catch (_) {
      return null; // Desktops and simulators without a battery.
    }
  }
}

/// guardian_relationships/{id}/battery/protectedPerson (see firestore.rules).
abstract class BatteryRepository {
  Stream<BatteryShare?> watch(String relationshipId);
  Future<void> enable(String relationshipId);

  /// [onSettledLate]: see [confirmedWrite].
  Future<void> disable(String relationshipId, {void Function()? onSettledLate});
  Future<void> record(String relationshipId, BatteryReading reading);
}

class FirestoreBatteryRepository implements BatteryRepository {
  FirestoreBatteryRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _doc(String id) =>
      _firestore.collection('guardian_relationships').doc(id).collection('battery').doc('protectedPerson');

  @override
  Stream<BatteryShare?> watch(String relationshipId) {
    // This device's own reading counts once the server has it (as with
    // location, see FirestoreLocationRepository).
    BatteryReading? confirmed;
    return _doc(relationshipId).snapshots(includeMetadataChanges: true).skipWhile(missingUnconfirmed).map(
      (DocumentSnapshot<Map<String, dynamic>> s) {
        final Map<String, dynamic>? data = s.data();
        if (data == null) {
          confirmed = null;
          return null;
        }
        if (!s.metadata.hasPendingWrites) confirmed = BatteryReading.fromMap(data);
        return BatteryShare(latest: confirmed);
      },
    );
  }

  @override
  Future<void> enable(String relationshipId) =>
      confirmedWrite(() => _doc(relationshipId).set(<String, dynamic>{
            'enabledAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          }));

  @override
  Future<void> disable(String relationshipId, {void Function()? onSettledLate}) =>
      confirmedWrite(() => _doc(relationshipId).delete(), onSettledLate: onSettledLate);

  // update(), never set(): a late reading can't turn sharing back on.
  @override
  Future<void> record(String relationshipId, BatteryReading reading) =>
      confirmedWrite(() => _doc(relationshipId).update(<String, dynamic>{
            'level': reading.level,
            'charging': reading.charging,
            'recordedAt': Timestamp.fromDate(reading.recordedAt),
            'updatedAt': FieldValue.serverTimestamp(),
          }));
}

/// Sends this device's battery level now and then every
/// [LocationSharingPolicy.interval] while started (app open, sharing on).
class BatterySharer {
  BatterySharer({required this.repository, required this.source});

  final BatteryRepository repository;
  final BatterySource source;

  Timer? _timer;
  String? _relationshipId;

  bool get running => _timer != null;

  void start(String relationshipId) {
    if (_relationshipId == relationshipId && running) return;
    stop();
    _relationshipId = relationshipId;
    _timer = Timer.periodic(LocationSharingPolicy.interval, (_) => _send());
    unawaited(_send());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _relationshipId = null;
  }

  Future<void> _send() async {
    final String? id = _relationshipId;
    if (id == null) return;
    final BatteryReading? reading = await source.read();
    // Stopped, or moved to another connection, while reading.
    if (reading == null || _relationshipId != id) return;
    try {
      await repository.record(id, reading);
    } on WriteException catch (error) {
      // The next interval tries again; the last reading keeps its real age.
      if (kDebugMode) debugPrint('Battery reading not stored: $error');
    }
  }
}

final batteryRepositoryProvider = Provider<BatteryRepository>((ref) {
  return FirestoreBatteryRepository(ref.watch(firestoreProvider));
});

final batterySourceProvider = Provider<BatterySource>((ref) => DeviceBatterySource());

final batteryShareProvider =
    StreamProvider.autoDispose.family<BatteryShare?, String>((ref, String relationshipId) {
  return ref.watch(batteryRepositoryProvider).watch(relationshipId);
});

final batterySharerProvider =
    Provider.autoDispose.family<BatterySharer, String>((ref, String relationshipId) {
  final BatterySharer sharer = BatterySharer(
    repository: ref.watch(batteryRepositoryProvider),
    source: ref.watch(batterySourceProvider),
  );
  ref.onDispose(sharer.stop);
  return sharer;
});
