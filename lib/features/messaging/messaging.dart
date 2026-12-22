import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/providers/auth_providers.dart';
import '../family/services/confirmed_write.dart';

/// Longest message the rules accept.
const int maxMessageLength = 2000;

/// How many messages a thread loads at a time.
const int messagePageSize = 50;

class FamilyMessage {
  const FamilyMessage({
    required this.id,
    required this.senderUid,
    required this.text,
    this.sentAt,
    this.pending = false,
  });

  final String id;
  final String senderUid;
  final String text;

  /// Server time; null until the server has stored it.
  final DateTime? sentAt;

  /// Written on this device but not confirmed by the server yet.
  final bool pending;

  /// Null for a malformed record: it is skipped, never shown half-read.
  static FamilyMessage? fromMap(String id, Map<String, dynamic> map, {bool pending = false}) {
    final Object? sender = map['senderUid'];
    final Object? text = map['text'];
    final Object? sent = map['sentAt'];
    if (sender is! String || text is! String) return null;
    return FamilyMessage(
      id: id,
      senderUid: sender,
      text: text,
      sentAt: sent is Timestamp ? sent.toDate() : null,
      pending: pending,
    );
  }
}

/// guardian_relationships/{id}/messages and /reads (see firestore.rules).
abstract class MessageRepository {
  /// The newest [limit] messages, newest first.
  Stream<List<FamilyMessage>> watch(String relationshipId, {required int limit});

  /// Completes when the server has it. A [WriteFailure.unconfirmed] message
  /// stays in the thread as pending and is sent when back online.
  Future<void> send(String relationshipId, {required String senderUid, required String text});

  /// Up to when [uid] has read this thread; null when never.
  Stream<DateTime?> watchLastRead(String relationshipId, String uid);

  /// [upTo] is when the newest message they saw was sent, so one arriving
  /// before this is stored still counts as new.
  Future<void> markRead(String relationshipId, String uid, DateTime upTo);
}

class FirestoreMessageRepository implements MessageRepository {
  FirestoreMessageRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _relationship(String id) =>
      _firestore.collection('guardian_relationships').doc(id);

  @override
  Stream<List<FamilyMessage>> watch(String relationshipId, {required int limit}) =>
      _relationship(relationshipId)
          .collection('messages')
          .orderBy('sentAt', descending: true)
          .limit(limit)
          .snapshots(includeMetadataChanges: true)
          .map((QuerySnapshot<Map<String, dynamic>> s) => <FamilyMessage>[
                for (final QueryDocumentSnapshot<Map<String, dynamic>> d in s.docs)
                  ?FamilyMessage.fromMap(d.id, d.data(), pending: d.metadata.hasPendingWrites),
              ]);

  @override
  Future<void> send(String relationshipId, {required String senderUid, required String text}) =>
      confirmedWrite(() => _relationship(relationshipId).collection('messages').doc().set(<String, dynamic>{
            'senderUid': senderUid,
            'text': text,
            'sentAt': FieldValue.serverTimestamp(),
          }));

  @override
  Stream<DateTime?> watchLastRead(String relationshipId, String uid) =>
      _relationship(relationshipId).collection('reads').doc(uid).snapshots().map(
        (DocumentSnapshot<Map<String, dynamic>> s) {
          final Object? at = s.data()?['lastReadAt'];
          return at is Timestamp ? at.toDate() : null;
        },
      );

  @override
  Future<void> markRead(String relationshipId, String uid, DateTime upTo) => confirmedWrite(
        () => _relationship(relationshipId)
            .collection('reads')
            .doc(uid)
            .set(<String, dynamic>{'lastReadAt': Timestamp.fromDate(upTo)}),
      );
}

final messageRepositoryProvider = Provider<MessageRepository>((ref) {
  return FirestoreMessageRepository(ref.watch(firestoreProvider));
});

/// One thread, newest first, up to `limit` messages.
final messagesProvider = StreamProvider.autoDispose
    .family<List<FamilyMessage>, ({String relationshipId, int limit})>((ref, key) {
  return ref.watch(messageRepositoryProvider).watch(key.relationshipId, limit: key.limit);
});

final _lastReadProvider = StreamProvider.autoDispose
    .family<DateTime?, ({String relationshipId, String uid})>((ref, key) {
  return ref.watch(messageRepositoryProvider).watchLastRead(key.relationshipId, key.uid);
});

/// Messages from the other person since the signed-in user last read the
/// thread (counted within the newest page). 0 while anything is unknown.
final unreadMessagesProvider = Provider.autoDispose.family<int, String>((ref, String relationshipId) {
  final String? uid = ref.watch(currentAppUserProvider).value?.uid;
  if (uid == null) return 0;
  final AsyncValue<DateTime?> read =
      ref.watch(_lastReadProvider((relationshipId: relationshipId, uid: uid)));
  final List<FamilyMessage>? messages =
      ref.watch(messagesProvider((relationshipId: relationshipId, limit: messagePageSize))).value;
  if (!read.hasValue || messages == null) return 0;
  final DateTime? lastRead = read.value;
  return messages
      .where((FamilyMessage m) =>
          m.senderUid != uid && m.sentAt != null && (lastRead == null || m.sentAt!.isAfter(lastRead)))
      .length;
});
