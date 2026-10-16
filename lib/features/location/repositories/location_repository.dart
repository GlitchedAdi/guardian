import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/location_models.dart';

/// Relationship-scoped location storage (see firestore.rules, Phase 13):
///   guardian_relationships/{id}/locations/protectedPerson
///   guardian_relationships/{id}/locations/guardian
/// Latest location only; each write overwrites the last. Who may read or
/// write is decided by the relationship itself, never by fields sent here.
abstract class LocationRepository {
  /// The protected person's sharing state; null when sharing is off.
  Stream<ProtectedPersonLocationShare?> watchProtectedPersonShare(String relationshipId);

  /// The guardian's last manually shared location; null when none.
  Stream<SharedLocation?> watchGuardianLocation(String relationshipId);

  /// Protected person turns sharing on (consent, no coordinates yet).
  Future<void> enableProtectedPersonSharing(String relationshipId);

  /// Protected person turns sharing off; the stored location is deleted.
  Future<void> disableProtectedPersonSharing(String relationshipId);

  /// A new fix from the protected person. Refused (as [LocationException])
  /// when sharing is off, the relationship isn't accepted, or it's older than
  /// the stored one.
  Future<void> recordProtectedPersonLocation(String relationshipId, DeviceLocation location);

  /// The guardian shares one fix with each of [relationshipIds] (their
  /// accepted relationships), atomically.
  Future<void> shareGuardianLocation(List<String> relationshipIds, DeviceLocation location);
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

  Future<void> _write(Future<void> Function() write) async {
    try {
      await write().timeout(writeTimeout);
    } on TimeoutException {
      throw const LocationException(LocationFailure.network);
    } on FirebaseException catch (error) {
      throw LocationException(switch (error.code) {
        'permission-denied' || 'not-found' => LocationFailure.notPermitted,
        'unavailable' || 'deadline-exceeded' => LocationFailure.network,
        _ => LocationFailure.writeFailed,
      });
    }
  }

  @override
  Stream<ProtectedPersonLocationShare?> watchProtectedPersonShare(String relationshipId) =>
      _doc(relationshipId, 'protectedPerson').snapshots().map(
            (DocumentSnapshot<Map<String, dynamic>> s) =>
                s.exists && s.data() != null ? ProtectedPersonLocationShare.fromMap(s.data()!) : null,
          );

  @override
  Stream<SharedLocation?> watchGuardianLocation(String relationshipId) =>
      _doc(relationshipId, 'guardian').snapshots().map(
            (DocumentSnapshot<Map<String, dynamic>> s) => SharedLocation.fromMap(s.data()),
          );

  @override
  Future<void> enableProtectedPersonSharing(String relationshipId) => _write(
        () => _doc(relationshipId, 'protectedPerson').set(<String, dynamic>{
          'enabledAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }),
      );

  @override
  Future<void> disableProtectedPersonSharing(String relationshipId) =>
      _write(() => _doc(relationshipId, 'protectedPerson').delete());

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
    return _write(() {
      final WriteBatch batch = _firestore.batch();
      for (final String id in relationshipIds) {
        batch.set(_doc(id, 'guardian'), _fix(location));
      }
      return batch.commit();
    });
  }
}
