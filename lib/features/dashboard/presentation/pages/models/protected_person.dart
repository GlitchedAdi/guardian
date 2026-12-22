// ─────────────────────────────────────────────────────────────────────────────
// ProtectedPerson — Placeholder model for the person being protected.
// Will be replaced with Firestore data in a future iteration.
// ─────────────────────────────────────────────────────────────────────────────
class ProtectedPerson {
  const ProtectedPerson({
    required this.id,
    required this.displayName,
    required this.relationship,
    this.avatarInitial,
  });

  final String id;
  final String displayName;
  final String relationship;
  final String? avatarInitial;

  String get initial =>
      avatarInitial ?? (displayName.isNotEmpty ? displayName[0] : 'P');

  static ProtectedPerson placeholder() => const ProtectedPerson(
        id: 'placeholder-001',
        displayName: 'Protected Person',
        relationship: 'Partner',
      );
}
