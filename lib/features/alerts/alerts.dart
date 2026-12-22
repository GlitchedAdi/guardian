import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/providers/auth_providers.dart';
import '../family/models/models.dart';
import '../family/providers/family_providers.dart';
import '../family/services/confirmed_write.dart';
import '../location/models/location_models.dart';

const int maxAlertLength = 500;

/// How many recent alerts are loaded per connection.
const int recentAlertCount = 20;

/// How many connections one batch may write to: the rules look up each one,
/// and Firestore allows 20 lookups per batch.
const int connectionsPerBatch = 10;

class FamilyAlert {
  const FamilyAlert({
    required this.id,
    required this.relationshipId,
    required this.senderUid,
    required this.message,
    this.createdAt,
    this.acknowledgedAt,
    this.place,
  });

  final String id;
  final String relationshipId;
  final String senderUid;
  final String message;

  /// Server time; null while this device's own alert isn't confirmed.
  final DateTime? createdAt;

  /// When the recipient said they've seen it.
  final DateTime? acknowledgedAt;

  /// Where the sender was, only if they chose to include it.
  final SharedLocation? place;

  static FamilyAlert? fromMap(String id, String relationshipId, Map<String, dynamic> map) {
    final Object? sender = map['senderUid'];
    final Object? message = map['message'];
    final Object? created = map['createdAt'];
    final Object? acknowledged = map['acknowledgedAt'];
    if (sender is! String || message is! String) return null;
    return FamilyAlert(
      id: id,
      relationshipId: relationshipId,
      senderUid: sender,
      message: message,
      createdAt: created is Timestamp ? created.toDate() : null,
      acknowledgedAt: acknowledged is Timestamp ? acknowledged.toDate() : null,
      place: SharedLocation.fromMap(<String, dynamic>{
        ...map,
        'recordedAt': map['locationRecordedAt'],
      }),
    );
  }
}

/// The alert went to some people. For [missing] it was refused or isn't
/// confirmed yet.
class AlertPartlySent implements Exception {
  const AlertPartlySent(this.missing);

  final Set<String> missing;
}

/// Runs [send] for every [connectionsPerBatch] ids, all at once: one batch
/// that hangs or fails must not hold back the people in the others.
Future<void> sendInBatches(List<String> ids, Future<void> Function(List<String> ids) send) async {
  final Set<String> missing = <String>{};
  final Set<WriteFailure> failures = <WriteFailure>{};
  await Future.wait(<Future<void>>[
    for (int i = 0; i < ids.length; i += connectionsPerBatch)
      () async {
        final List<String> batch = ids.skip(i).take(connectionsPerBatch).toList();
        try {
          await send(batch);
        } on WriteException catch (error) {
          missing.addAll(batch);
          failures.add(error.failure);
        }
      }(),
  ]);
  if (missing.isEmpty) return;
  if (missing.length == ids.length && failures.length == 1) throw WriteException(failures.single);
  throw AlertPartlySent(missing);
}

/// guardian_relationships/{id}/alerts (see firestore.rules).
abstract class AlertRepository {
  /// Recent alerts in one connection, newest first.
  Stream<List<FamilyAlert>> watch(String relationshipId);

  /// Sends one alert to every connection. Completes only when the server has
  /// confirmed all of them; throws [AlertPartlySent] when only some were.
  Future<void> send(
    List<String> relationshipIds, {
    required String senderUid,
    required String message,
    DeviceLocation? place,
  });

  Future<void> acknowledge(FamilyAlert alert);
}

class FirestoreAlertRepository implements AlertRepository {
  FirestoreAlertRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _alerts(String relationshipId) =>
      _firestore.collection('guardian_relationships').doc(relationshipId).collection('alerts');

  @override
  Stream<List<FamilyAlert>> watch(String relationshipId) => _alerts(relationshipId)
      .orderBy('createdAt', descending: true)
      .limit(recentAlertCount)
      .snapshots()
      .map((QuerySnapshot<Map<String, dynamic>> s) => <FamilyAlert>[
            for (final QueryDocumentSnapshot<Map<String, dynamic>> d in s.docs)
              ?FamilyAlert.fromMap(d.id, relationshipId, d.data()),
          ]);

  @override
  Future<void> send(
    List<String> relationshipIds, {
    required String senderUid,
    required String message,
    DeviceLocation? place,
  }) =>
      sendInBatches(
        relationshipIds,
        (List<String> ids) => _sendBatch(ids, senderUid: senderUid, message: message, place: place),
      );

  Future<void> _sendBatch(
    Iterable<String> relationshipIds, {
    required String senderUid,
    required String message,
    DeviceLocation? place,
  }) =>
      confirmedWrite(() {
        final WriteBatch batch = _firestore.batch();
        for (final String id in relationshipIds) {
          batch.set(_alerts(id).doc(), <String, dynamic>{
            'senderUid': senderUid,
            'message': message,
            'createdAt': FieldValue.serverTimestamp(),
            'acknowledgedAt': null,
            if (place != null) ...<String, dynamic>{
              'latitude': place.latitude,
              'longitude': place.longitude,
              'accuracy': place.accuracyMeters,
              'locationRecordedAt': Timestamp.fromDate(place.recordedAt),
            },
          });
        }
        return batch.commit();
      });

  @override
  Future<void> acknowledge(FamilyAlert alert) => confirmedWrite(
        () => _alerts(alert.relationshipId)
            .doc(alert.id)
            .update(<String, dynamic>{'acknowledgedAt': FieldValue.serverTimestamp()}),
      );
}

final alertRepositoryProvider = Provider<AlertRepository>((ref) {
  return FirestoreAlertRepository(ref.watch(firestoreProvider));
});

final alertsProvider =
    StreamProvider.autoDispose.family<List<FamilyAlert>, String>((ref, String relationshipId) {
  return ref.watch(alertRepositoryProvider).watch(relationshipId);
});

/// Everyone the signed-in user is connected to, in either direction.
final allConnectionsProvider = Provider.autoDispose<List<GuardianRelationship>>((ref) {
  return <GuardianRelationship>[
    ...?ref.watch(guardianRelationshipsProvider).value,
    ...?ref.watch(myGuardiansProvider).value,
  ];
});

typedef IncomingAlert = ({FamilyAlert alert, GuardianRelationship connection});

/// Alerts sent to the signed-in user that they haven't acknowledged, newest
/// first.
final incomingAlertsProvider = Provider.autoDispose<List<IncomingAlert>>((ref) {
  final String? uid = ref.watch(currentAppUserProvider).value?.uid;
  if (uid == null) return const <IncomingAlert>[];
  return <IncomingAlert>[
    for (final GuardianRelationship r in ref.watch(allConnectionsProvider))
      for (final FamilyAlert a in ref.watch(alertsProvider(r.id)).value ?? const <FamilyAlert>[])
        if (a.senderUid != uid && a.acknowledgedAt == null && a.createdAt != null)
          (alert: a, connection: r),
  ]..sort((IncomingAlert a, IncomingAlert b) => b.alert.createdAt!.compareTo(a.alert.createdAt!));
});
