import '../models/family_invitation.dart';
import '../models/guardian_relationship.dart';
import '../models/relationship_role.dart';
import '../models/relationship_status.dart';
import '../models/user_experience.dart';

abstract class RelationshipRepository {
  Future<void> createRelationship(GuardianRelationship relationship);

  /// A pending code invitation from the signed-in guardian, carrying only
  /// their own identity. The returned code is shown once and never stored.
  Future<CreatedInvitation> createInvitation({
    required String guardianUid,
    required RelationshipRole role,
    String? guardianDisplayName,
    String? guardianEmail,
  });

  /// Binds the signed-in [uid] to the invitation behind [code] (single use)
  /// and returns the relationship id. Throws [InvitationUnavailable] or
  /// [AlreadyConnected].
  Future<String> redeemInvitation({required String code, required String uid});

  /// Accept as the protected person, then share their own display name.
  /// Returns whether the name was shared.
  Future<bool> acceptInvitation(String id, {String? displayName});

  Stream<GuardianRelationship?> watchRelationship(String id);

  Stream<List<GuardianRelationship>> getPendingInvitationsCreatedBy(String guardianUid);

  /// acceptedAt and updatedAt are set by the server (see RelationshipService).
  Future<void> updateRelationshipStatus(String id, RelationshipStatus status);

  /// Ends an accepted connection and deletes what is still shared through it.
  Future<void> endConnection(String id);

  /// Sets the signed-in guardian's own identity on a relationship. Only the
  /// guardian may (enforced by the Firestore rules).
  Future<void> updateGuardianIdentity(
    String id, {
    required String displayName,
    required String email,
  });

  /// Sets the signed-in protected person's own display name on a relationship.
  /// Only the protected person may (enforced by the Firestore rules).
  Future<void> updateProtectedPersonIdentity(String id, {required String displayName});

  Stream<List<GuardianRelationship>> getRelationshipsForGuardian(String guardianUid);

  Stream<List<GuardianRelationship>> getRelationshipsForProtectedPerson(
      String protectedPersonUid);

  Future<GuardianRelationship?> getRelationshipById(String id);

  Future<GuardianRelationship?> getRelationshipBetween(
    String guardianUid,
    String protectedPersonUid,
  );

  Stream<List<GuardianRelationship>> getPendingInvitations(String uid);

  Future<UserExperience> resolveExperience(String uid);
}
