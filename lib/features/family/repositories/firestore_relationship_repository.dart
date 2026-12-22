import '../models/family_invitation.dart';
import '../models/guardian_relationship.dart';
import '../models/relationship_role.dart';
import '../models/relationship_status.dart';
import '../models/user_experience.dart';
import '../services/relationship_service.dart';
import 'relationship_repository.dart';

class FirestoreRelationshipRepository implements RelationshipRepository {
  FirestoreRelationshipRepository(this._service);

  final RelationshipService _service;

  @override
  Future<void> createRelationship(GuardianRelationship relationship) {
    return _service.createRelationship(relationship);
  }

  @override
  Future<CreatedInvitation> createInvitation({
    required String guardianUid,
    required RelationshipRole role,
    String? guardianDisplayName,
    String? guardianEmail,
  }) {
    return _service.createInvitation(
      guardianUid: guardianUid,
      role: role,
      guardianDisplayName: guardianDisplayName,
      guardianEmail: guardianEmail,
    );
  }

  @override
  Future<String> redeemInvitation({required String code, required String uid}) {
    return _service.redeemInvitation(code: code, uid: uid);
  }

  @override
  Future<bool> acceptInvitation(String id, {String? displayName}) {
    return _service.acceptInvitation(id, displayName: displayName);
  }

  @override
  Stream<GuardianRelationship?> watchRelationship(String id) {
    return _service.watchRelationship(id);
  }

  @override
  Stream<List<GuardianRelationship>> getPendingInvitationsCreatedBy(String guardianUid) {
    return _service.getPendingInvitationsCreatedBy(guardianUid);
  }

  @override
  Future<void> updateRelationshipStatus(String id, RelationshipStatus status) {
    return _service.updateRelationshipStatus(id, status);
  }

  @override
  Future<void> endConnection(String id) => _service.endConnection(id);

  @override
  Future<void> updateGuardianIdentity(
    String id, {
    required String displayName,
    required String email,
  }) {
    return _service.updateGuardianIdentity(id, displayName: displayName, email: email);
  }

  @override
  Future<void> updateProtectedPersonIdentity(String id, {required String displayName}) {
    return _service.updateProtectedPersonIdentity(id, displayName: displayName);
  }

  @override
  Stream<List<GuardianRelationship>> getRelationshipsForGuardian(String guardianUid) {
    return _service.getRelationshipsForGuardian(guardianUid);
  }

  @override
  Stream<List<GuardianRelationship>> getRelationshipsForProtectedPerson(
      String protectedPersonUid) {
    return _service.getRelationshipsForProtectedPerson(protectedPersonUid);
  }

  @override
  Future<GuardianRelationship?> getRelationshipById(String id) {
    return _service.getRelationshipById(id);
  }

  @override
  Future<GuardianRelationship?> getRelationshipBetween(
    String guardianUid,
    String protectedPersonUid,
  ) {
    return _service.getRelationshipBetween(guardianUid, protectedPersonUid);
  }

  @override
  Stream<List<GuardianRelationship>> getPendingInvitations(String uid) {
    return _service.getPendingInvitations(uid);
  }

  @override
  Future<UserExperience> resolveExperience(String uid) {
    return _service.resolveExperience(uid);
  }
}
