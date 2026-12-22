enum RelationshipRole {
  spouse,
  child,
  parent,
  sibling,
  friend,
  other,
}

extension RelationshipRoleX on RelationshipRole {
  String get value => switch (this) {
        RelationshipRole.spouse => 'spouse',
        RelationshipRole.child => 'child',
        RelationshipRole.parent => 'parent',
        RelationshipRole.sibling => 'sibling',
        RelationshipRole.friend => 'friend',
        RelationshipRole.other => 'other',
      };

  static RelationshipRole fromValue(String? value) {
    return switch (value?.toLowerCase()) {
      'spouse' => RelationshipRole.spouse,
      'child' => RelationshipRole.child,
      'parent' => RelationshipRole.parent,
      'sibling' => RelationshipRole.sibling,
      'friend' => RelationshipRole.friend,
      _ => RelationshipRole.other,
    };
  }
}
