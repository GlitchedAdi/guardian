import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/family_invitation.dart';
import '../models/guardian_relationship.dart';
import '../models/relationship_role.dart';
import '../models/relationship_status.dart';
import '../models/user_experience.dart';
import 'confirmed_write.dart';
import 'invitation_code.dart';

class RelationshipService {
  RelationshipService(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _collection =>
      _firestore.collection('guardian_relationships');

  CollectionReference<Map<String, dynamic>> get _invitations =>
      _firestore.collection('invitations');

  CollectionReference<Map<String, dynamic>> get _pairs =>
      _firestore.collection('guardian_pairs');

  /// Identity text the rules accept: non-empty, at most 200 characters.
  static String? _identityText(String? value) {
    final String? t = value?.trim();
    return (t == null || t.isEmpty || t.length > 200) ? null : t;
  }

  // ── Invitations by code ───────────────────────────────────────────────────

  /// Creates a pending invitation from [guardianUid]: an unbound relationship
  /// plus invitations/{sha256(code)}, in one batch. The code is returned once
  /// and never stored. Carries only the guardian's own identity.
  Future<CreatedInvitation> createInvitation({
    required String guardianUid,
    required RelationshipRole role,
    String? guardianDisplayName,
    String? guardianEmail,
    String? code,
  }) async {
    final String plainCode = code ?? InvitationCode.generate();
    final String invitationId = InvitationCode.idFor(plainCode);
    final DocumentReference<Map<String, dynamic>> relationshipRef = _collection.doc();
    final String? name = _identityText(guardianDisplayName);
    final String? email = _identityText(guardianEmail);

    final WriteBatch batch = _firestore.batch();
    batch.set(relationshipRef, <String, dynamic>{
      'id': relationshipRef.id,
      'guardianUid': guardianUid,
      'protectedPersonUid': '',
      'status': RelationshipStatus.pending.value,
      'role': role.value,
      'initiatedBy': guardianUid,
      'createdAt': FieldValue.serverTimestamp(),
      'acceptedAt': null,
      'updatedAt': FieldValue.serverTimestamp(),
      'invitationId': invitationId,
      'guardianDisplayName': ?name,
      'guardianEmail': ?email,
    });
    batch.set(_invitations.doc(invitationId), <String, dynamic>{
      'relationshipId': relationshipRef.id,
      'guardianUid': guardianUid,
      'createdAt': FieldValue.serverTimestamp(),
      'claimedBy': null,
      'claimedAt': null,
    });
    await batch.commit();
    return CreatedInvitation(relationshipId: relationshipRef.id, code: plainCode);
  }

  /// Redeems [code] for the signed-in [uid]: binds them as the protected
  /// person of the still-pending relationship (single use). Returns the
  /// relationship id. Accepting or declining is a separate, later step.
  ///
  /// Throws [InvitationUnavailable] for every unusable code, without saying
  /// why, and [AlreadyConnected] (describing the existing relationship) when
  /// [uid] already has a live relationship with this guardian.
  Future<String> redeemInvitation({required String code, required String uid}) async {
    final String? canonical = InvitationCode.normalize(code);
    if (canonical == null) throw const InvitationUnavailable();
    final DocumentReference<Map<String, dynamic>> invitationRef =
        _invitations.doc(InvitationCode.idFor(canonical));

    final Map<String, dynamic>? invitation;
    try {
      invitation = (await invitationRef.get()).data();
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied' || error.code == 'not-found') {
        throw const InvitationUnavailable();
      }
      rethrow;
    }
    final Object? relationshipId = invitation?['relationshipId'];
    final Object? guardianUid = invitation?['guardianUid'];
    if (relationshipId is! String || guardianUid is! String) {
      throw const InvitationUnavailable();
    }
    // Already redeemed by this person: carry on to the decision.
    if (invitation?['claimedBy'] == uid) return relationshipId;

    // One live relationship per pair (also enforced by the rules' pair lock).
    // Reads only this person's own relationships.
    final QuerySnapshot<Map<String, dynamic>> mine = await _collection
        .where('protectedPersonUid', isEqualTo: uid)
        .where('guardianUid', isEqualTo: guardianUid)
        .get();
    final List<GuardianRelationship> live = <GuardianRelationship>[
      for (final QueryDocumentSnapshot<Map<String, dynamic>> d in mine.docs)
        if (d.data()['status'] == RelationshipStatus.pending.value ||
            d.data()['status'] == RelationshipStatus.accepted.value)
          GuardianRelationship.fromMap(d.data(), d.id),
    ];
    if (live.isNotEmpty) {
      // An accepted connection says more than a pending one.
      final GuardianRelationship existing = live.firstWhere(
        (GuardianRelationship r) => r.status == RelationshipStatus.accepted,
        orElse: () => live.first,
      );
      throw AlreadyConnected(
        relationshipId: existing.id,
        status: existing.status,
        guardianDisplayName: existing.guardianDisplayName,
        guardianEmail: existing.guardianEmail,
      );
    }

    final WriteBatch batch = _firestore.batch();
    batch.update(invitationRef, <String, dynamic>{
      'claimedBy': uid,
      'claimedAt': FieldValue.serverTimestamp(),
    });
    batch.update(_collection.doc(relationshipId), <String, dynamic>{
      'protectedPersonUid': uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_pairs.doc('${guardianUid}_$uid'), <String, dynamic>{
      'relationshipId': relationshipId,
    });
    try {
      await batch.commit();
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied' || error.code == 'not-found') {
        throw const InvitationUnavailable();
      }
      rethrow;
    }
    return relationshipId;
  }

  /// The protected person accepts (server-time acceptedAt), then shares
  /// their own display name. Returns whether the name was shared; the
  /// acceptance stands either way.
  Future<bool> acceptInvitation(String id, {String? displayName}) async {
    await updateRelationshipStatus(id, RelationshipStatus.accepted);
    final String? name = _identityText(displayName);
    if (name == null) return false;
    try {
      await updateProtectedPersonIdentity(id, displayName: name);
      return true;
    } on FirebaseException {
      return false;
    }
  }

  /// One relationship, live. Null when it doesn't exist.
  Stream<GuardianRelationship?> watchRelationship(String id) {
    return _collection.doc(id).snapshots().map(
          (DocumentSnapshot<Map<String, dynamic>> doc) =>
              doc.exists && doc.data() != null
                  ? GuardianRelationship.fromMap(doc.data()!, doc.id)
                  : null,
        );
  }

  /// Pending invitations this guardian created (redeemed or not).
  Stream<List<GuardianRelationship>> getPendingInvitationsCreatedBy(String guardianUid) {
    return _collection
        .where('guardianUid', isEqualTo: guardianUid)
        .where('status', isEqualTo: RelationshipStatus.pending.value)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => GuardianRelationship.fromMap(doc.data(), doc.id))
            .toList());
  }

  /// Creates a relationship. createdAt and updatedAt (and acceptedAt, when
  /// created already accepted, which only an admin may do) are set by the
  /// Firestore server, never the device clock; the security rules require it.
  Future<void> createRelationship(GuardianRelationship relationship) async {
    final docRef = _collection.doc(relationship.id.isNotEmpty ? relationship.id : null);
    final relationshipWithId = relationship.copyWith(id: docRef.id);
    await docRef.set(<String, dynamic>{
      ...relationshipWithId.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'acceptedAt': relationship.status == RelationshipStatus.accepted
          ? FieldValue.serverTimestamp()
          : null,
    });
  }

  /// Changes status. updatedAt, and acceptedAt on acceptance, are set by the
  /// Firestore server; a client can't choose them.
  Future<void> updateRelationshipStatus(
    String id,
    RelationshipStatus status,
  ) async {
    final updates = <String, dynamic>{
      'status': status.value,
      'updatedAt': FieldValue.serverTimestamp(),
      if (status == RelationshipStatus.accepted)
        'acceptedAt': FieldValue.serverTimestamp(),
    };
    await _collection.doc(id).update(updates);
  }

  /// Either person ends an accepted connection. One batch closes it and
  /// deletes everything still shared through it; the rules refuse to close
  /// while any of it would be left behind. Messages and alerts stay stored
  /// but neither person can read them any more.
  Future<void> endConnection(String id) {
    final DocumentReference<Map<String, dynamic>> connection = _collection.doc(id);
    return confirmedWrite(() {
      final WriteBatch batch = _firestore.batch()
        ..update(connection, <String, dynamic>{
          'status': RelationshipStatus.removed.value,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      for (final (String collection, String document) in const <(String, String)>[
        ('locations', 'protectedPerson'),
        ('locations', 'guardian'),
        ('battery', 'protectedPerson'),
        ('photos', 'request'),
        ('photos', 'latest'),
      ]) {
        batch.delete(connection.collection(collection).doc(document));
      }
      return batch.commit();
    });
  }

  /// The guardian's own identity on a relationship (shown to the protected
  /// person). The rules allow only the guardian to write these two fields,
  /// and only with the server's updatedAt.
  Future<void> updateGuardianIdentity(
    String id, {
    required String displayName,
    required String email,
  }) async {
    await _collection.doc(id).update(<String, dynamic>{
      'guardianDisplayName': displayName,
      'guardianEmail': email,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// The protected person's own display name on a relationship (shown to the
  /// guardian). The rules allow only the protected person to write it, and
  /// only with the server's updatedAt.
  Future<void> updateProtectedPersonIdentity(
    String id, {
    required String displayName,
  }) async {
    await _collection.doc(id).update(<String, dynamic>{
      'protectedPersonDisplayName': displayName,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<List<GuardianRelationship>> getRelationshipsForGuardian(String guardianUid) {
    return _collection
        .where('guardianUid', isEqualTo: guardianUid)
        .where('status', isEqualTo: RelationshipStatus.accepted.value)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => GuardianRelationship.fromMap(doc.data(), doc.id))
          .toList();
    });
  }

  /// Their first guardian stays first when another one is added.
  static int firstAcceptedFirst(GuardianRelationship a, GuardianRelationship b) {
    final DateTime none = DateTime.fromMillisecondsSinceEpoch(0);
    final int byDate = (a.acceptedAt ?? none).compareTo(b.acceptedAt ?? none);
    return byDate != 0 ? byDate : a.id.compareTo(b.id);
  }

  Stream<List<GuardianRelationship>> getRelationshipsForProtectedPerson(
      String protectedPersonUid) {
    return _collection
        .where('protectedPersonUid', isEqualTo: protectedPersonUid)
        .where('status', isEqualTo: RelationshipStatus.accepted.value)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => GuardianRelationship.fromMap(doc.data(), doc.id))
          .toList()
        ..sort(firstAcceptedFirst);
    });
  }

  Future<List<GuardianRelationship>> getAcceptedRelationshipsAsProtectedPerson(
      String protectedPersonUid) async {
    // Diagnostics include user and relationship ids: debug builds only.
    if (kDebugMode) {
      debugPrint('[ROUTING DEBUG] Querying relationships for protectedPersonUid: $protectedPersonUid');
    }
    final snapshot = await _collection
        .where('protectedPersonUid', isEqualTo: protectedPersonUid)
        .where('status', isEqualTo: RelationshipStatus.accepted.value)
        .get();

    if (kDebugMode) {
      debugPrint('[ROUTING DEBUG] Returned documents count: ${snapshot.docs.length}');
      for (var doc in snapshot.docs) {
        final data = doc.data();
        debugPrint('[ROUTING DEBUG] Doc ID: ${doc.id}');
        debugPrint('[ROUTING DEBUG] returned guardianUid: ${data['guardianUid']}');
        debugPrint('[ROUTING DEBUG] returned protectedPersonUid: ${data['protectedPersonUid']}');
        debugPrint('[ROUTING DEBUG] returned status: ${data['status']}');
      }
    }

    return snapshot.docs
        .map((doc) => GuardianRelationship.fromMap(doc.data(), doc.id))
        .toList();
  }

  Future<GuardianRelationship?> getRelationshipById(String id) async {
    final doc = await _collection.doc(id).get();
    if (!doc.exists || doc.data() == null) {
      return null;
    }
    return GuardianRelationship.fromMap(doc.data()!, doc.id);
  }

  Future<GuardianRelationship?> getRelationshipBetween(
    String guardianUid,
    String protectedPersonUid,
  ) async {
    final snapshot = await _collection
        .where('guardianUid', isEqualTo: guardianUid)
        .where('protectedPersonUid', isEqualTo: protectedPersonUid)
        .limit(1)
        .get();

    if (snapshot.docs.isEmpty) {
      return null;
    }

    return GuardianRelationship.fromMap(
        snapshot.docs.first.data(), snapshot.docs.first.id);
  }

  Stream<List<GuardianRelationship>> getPendingInvitations(String uid) {
    return _collection
        .where('protectedPersonUid', isEqualTo: uid)
        .where('status', isEqualTo: RelationshipStatus.pending.value)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => GuardianRelationship.fromMap(doc.data(), doc.id))
          .toList();
    });
  }

  /// Protected Person exactly when [uid] is the protected person of an
  /// accepted relationship; otherwise Guardian. A failed read fails, and an
  /// empty answer served only from the local cache (e.g. offline) proves
  /// nothing, so it fails as [ExperienceUnresolved] too.
  Future<UserExperience> resolveExperience(String uid) async {
    final QuerySnapshot<Map<String, dynamic>> snapshot = await _collection
        .where('protectedPersonUid', isEqualTo: uid)
        .where('status', isEqualTo: RelationshipStatus.accepted.value)
        .get();
    if (snapshot.docs.isNotEmpty) {
      return UserExperience.protectedPerson;
    }
    if (snapshot.metadata.isFromCache) {
      throw const ExperienceUnresolved('No accepted relationship in the local cache; server not reached.');
    }
    return UserExperience.guardian;
  }
}
