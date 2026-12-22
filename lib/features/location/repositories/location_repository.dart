import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../family/services/confirmed_write.dart';
import '../models/location_models.dart';

/// Relationship-scoped location storage (see firestore.rules, Phase 13):
///   guardian_relationships/{id}/locations/protectedPerson
///   guardian_relationships/{id}/locations/guardian
/// Latest location only; each write overwrites the last. Who may read or
/// write is decided by the relationship itself, never by fields sent here.
abstract class LocationRepository {
  /// The protected person's sharing state; null when nothing is shared. Its
  /// location is the server-confirmed one only.
  Stream<ProtectedPersonLocationShare?> watchProtectedPersonShare(String relationshipId);

  /// The last location the guardian shared, server-confirmed only;
  /// null when none.
  Stream<SharedLocation?> watchGuardianLocation(String relationshipId);

  /// Protected person turns sharing on (consent, no coordinates yet).
  Future<void> enableProtectedPersonSharing(String relationshipId);

  /// Protected person pauses: the stored location stays, with the time of the
  /// pause. Completes once the server has confirmed it.
  Future<void> pauseProtectedPersonSharing(String relationshipId);

  /// Ends a pause.
  Future<void> resumeProtectedPersonSharing(String relationshipId);

  /// Protected person removes what they shared, which also ends sharing.
  /// [onSettledLate] is called if it wasn't confirmed in time but finished after all.
  Future<void> disableProtectedPersonSharing(String relationshipId, {void Function()? onSettledLate});

  /// A new fix from the protected person; completes once the server has
  /// confirmed it. Fails as [LocationException] otherwise, e.g. when sharing
  /// is off, the relationship isn't accepted, or it isn't newer than the
  /// stored one.
  Future<void> recordProtectedPersonLocation(String relationshipId, DeviceLocation location);

  /// The guardian shares one fix with each of [relationshipIds] (their
  /// accepted relationships), atomically.
  Future<void> shareGuardianLocation(List<String> relationshipIds, DeviceLocation location);

  /// The guardian removes their location from each of [relationshipIds].
  /// [onSettledLate] is as for [disableProtectedPersonSharing].
  Future<void> removeGuardianLocation(List<String> relationshipIds, {void Function()? onSettledLate});
}

class FirestoreLocationRepository implements LocationRepository {
  FirestoreLocationRepository(this._firestore);

  final FirebaseFirestore _firestore;

  /// A write that hasn't reached the server by now is reported as a network
  /// failure (Firestore may still deliver it later; the rules reject it if a
  /// newer location got there first).
  static const Duration writeTimeout = Duration(seconds: 20);

  DocumentReference<Map<String, dynamic>> _doc(String relationshipId, String party) =>
      _firestore.collection('guardian_relationships').doc(relationshipId).collection('locations').doc(party);

  static Map<String, dynamic> _fix(DeviceLocation location) => <String, dynamic>{
        'latitude': location.latitude,
        'longitude': location.longitude,
        'accuracy': location.accuracyMeters,
        'recordedAt': Timestamp.fromDate(location.recordedAt),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  Future<void> _write(Future<void> Function() write, {void Function()? onSettledLate}) async {
    final Future<void> sent = write();
    try {
      await sent.timeout(writeTimeout);
    } on TimeoutException {
      if (onSettledLate != null) sent.then((_) => onSettledLate(), onError: (_) => onSettledLate()).ignore();
      throw const LocationException(LocationFailure.network);
    } on FirebaseException catch (error) {
      throw LocationException(switch (error.code) {
        // The rules don't say which condition failed, so neither do we.
        'permission-denied' || 'not-found' => LocationFailure.refused,
        'unavailable' || 'deadline-exceeded' => LocationFailure.network,
        _ => LocationFailure.writeFailed,
      });
    }
  }

  // Firestore applies this device's own writes to its snapshots before the
  // server confirms them (and rolls them back if refused). A location from
  // such a snapshot (metadata.hasPendingWrites) isn't stored yet, so the
  // watchers keep the last confirmed one instead. Metadata changes are
  // included so the moment of confirmation is seen.

  @override
  Stream<ProtectedPersonLocationShare?> watchProtectedPersonShare(String relationshipId) {
    SharedLocation? confirmed;
    return _doc(relationshipId, 'protectedPerson')
        .snapshots(includeMetadataChanges: true)
        .skipWhile(missingUnconfirmed)
        .map(
      (DocumentSnapshot<Map<String, dynamic>> s) {
        final Map<String, dynamic>? data = s.exists ? s.data() : null;
        if (data == null) return confirmed = null;
        final ProtectedPersonLocationShare share = ProtectedPersonLocationShare.fromMap(data);
        if (!s.metadata.hasPendingWrites) confirmed = share.latest;
        return ProtectedPersonLocationShare(
          enabledAt: share.enabledAt,
          latest: confirmed,
          paused: share.paused,
          pausedAt: share.pausedAt,
        );
      },
    );
  }

  @override
  Stream<SharedLocation?> watchGuardianLocation(String relationshipId) {
    SharedLocation? confirmed;
    return _doc(relationshipId, 'guardian')
        .snapshots(includeMetadataChanges: true)
        .skipWhile(missingUnconfirmed)
        .map(
      (DocumentSnapshot<Map<String, dynamic>> s) {
        if (!s.metadata.hasPendingWrites) confirmed = SharedLocation.fromMap(s.data());
        return confirmed;
      },
    );
  }

  @override
  Future<void> enableProtectedPersonSharing(String relationshipId) => _write(
        () => _doc(relationshipId, 'protectedPerson').set(<String, dynamic>{
          'enabledAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }),
      );

  // The rules accept nothing else in these writes, so not updatedAt either.
  @override
  Future<void> pauseProtectedPersonSharing(String relationshipId) => _write(
        () => _doc(relationshipId, 'protectedPerson')
            .update(<String, dynamic>{'pausedAt': FieldValue.serverTimestamp()}),
      );

  @override
  Future<void> resumeProtectedPersonSharing(String relationshipId) => _write(
        () => _doc(relationshipId, 'protectedPerson')
            .update(<String, dynamic>{'pausedAt': FieldValue.delete()}),
      );

  @override
  Future<void> disableProtectedPersonSharing(String relationshipId, {void Function()? onSettledLate}) =>
      _write(() => _doc(relationshipId, 'protectedPerson').delete(), onSettledLate: onSettledLate);

  @override
  Future<void> recordProtectedPersonLocation(String relationshipId, DeviceLocation location) =>
      // update(), never set(): a late update can't recreate sharing after
      // the protected person turned it off.
      _write(() => _doc(relationshipId, 'protectedPerson').update(_fix(location)));

  @override
  Future<void> shareGuardianLocation(List<String> relationshipIds, DeviceLocation location) async {
    if (relationshipIds.isEmpty) {
      throw const LocationException(LocationFailure.noRecipients);
    }
    await _write(() => _forEach(
          relationshipIds,
          (WriteBatch batch, String id) => batch.set(_doc(id, 'guardian'), _fix(location)),
        ));
  }

  @override
  Future<void> removeGuardianLocation(List<String> relationshipIds, {void Function()? onSettledLate}) =>
      _write(
        () => _forEach(
          relationshipIds,
          (WriteBatch batch, String id) => batch.delete(_doc(id, 'guardian')),
        ),
        onSettledLate: onSettledLate,
      );

  /// The rules look up every connection, at most 20 per batch.
  Future<void> _forEach(List<String> ids, void Function(WriteBatch batch, String id) add) =>
      Future.wait(<Future<void>>[
        for (int i = 0; i < ids.length; i += 10)
          () {
            final WriteBatch batch = _firestore.batch();
            for (final String id in ids.skip(i).take(10)) {
              add(batch, id);
            }
            return batch.commit();
          }(),
      ]);
}
