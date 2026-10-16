import 'package:flutter_test/flutter_test.dart';
import 'package:guardian/features/auth/models/auth_route_target.dart';
import 'package:guardian/features/family/models/models.dart';

void main() {
  group('Sprint A Family Models & Resolution Tests', () {
    test('RelationshipStatus serialization works correctly', () {
      expect(RelationshipStatus.accepted.value, 'accepted');
      expect(RelationshipStatusX.fromValue('accepted'), RelationshipStatus.accepted);
      expect(RelationshipStatusX.fromValue('pending'), RelationshipStatus.pending);
      expect(RelationshipStatusX.fromValue('unknown'), RelationshipStatus.pending);
    });

    test('RelationshipRole serialization works correctly', () {
      expect(RelationshipRole.spouse.value, 'spouse');
      expect(RelationshipRoleX.fromValue('spouse'), RelationshipRole.spouse);
      expect(RelationshipRoleX.fromValue('child'), RelationshipRole.child);
      expect(RelationshipRoleX.fromValue('unknown'), RelationshipRole.other);
    });

    test('UserExperience serialization works correctly', () {
      expect(UserExperience.guardian.value, 'guardian');
      expect(UserExperience.protectedPerson.value, 'protectedPerson');
      expect(UserExperienceX.fromValue('protectedPerson'), UserExperience.protectedPerson);
      expect(UserExperienceX.fromValue('guardian'), UserExperience.guardian);
    });

    test('AuthRouteTarget.fromExperience maps correctly', () {
      expect(
        AuthRouteTargetX.fromExperience(UserExperience.guardian),
        AuthRouteTarget.user,
      );
      expect(
        AuthRouteTargetX.fromExperience(UserExperience.protectedPerson),
        AuthRouteTarget.protectedPerson,
      );
    });

    test('GuardianRelationship fromMap and toMap match', () {
      final now = DateTime.now();
      final rel = GuardianRelationship(
        id: 'rel_123',
        guardianUid: 'g_1',
        protectedPersonUid: 'p_1',
        status: RelationshipStatus.accepted,
        role: RelationshipRole.child,
        initiatedBy: 'g_1',
        createdAt: now,
        acceptedAt: now,
        updatedAt: now,
      );

      final map = rel.toMap();
      expect(map['id'], 'rel_123');
      expect(map['guardianUid'], 'g_1');
      expect(map['protectedPersonUid'], 'p_1');
      expect(map['status'], 'accepted');
      expect(map['role'], 'child');

      final reconstructed = GuardianRelationship.fromMap(map, 'rel_123');
      expect(reconstructed.id, 'rel_123');
      expect(reconstructed.guardianUid, 'g_1');
      expect(reconstructed.protectedPersonUid, 'p_1');
      expect(reconstructed.status, RelationshipStatus.accepted);
      expect(reconstructed.role, RelationshipRole.child);
    });
  });
}
