import 'guardian_relationship.dart';
import 'relationship_role.dart';

/// What to call the two people of a connection, from their own identity
/// projections. Never invented: without a name the relationship is the "who".
extension ConnectionNames on GuardianRelationship {
  static String? _nonEmpty(String? value) {
    final String? text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  bool isGuardian(String uid) => uid == guardianUid;

  /// The other person's own name, when they shared one.
  String? otherPersonName(String myUid) =>
      _nonEmpty(isGuardian(myUid) ? protectedPersonDisplayName : guardianDisplayName);

  /// The other person, always something readable.
  String otherPerson(String myUid) {
    final String? name = otherPersonName(myUid);
    if (name != null) return name;
    if (!isGuardian(myUid)) return _nonEmpty(guardianEmail) ?? 'Your guardian';
    return switch (role) {
      RelationshipRole.spouse => 'Spouse',
      RelationshipRole.child => 'Child',
      RelationshipRole.parent => 'Parent',
      RelationshipRole.sibling => 'Sibling',
      RelationshipRole.friend => 'Friend',
      RelationshipRole.other => 'Protected person',
    };
  }
}
