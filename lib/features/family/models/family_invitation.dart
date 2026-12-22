import 'relationship_status.dart';

/// A newly created code invitation. The [code] exists only in memory: it is
/// shown to the guardian once and never stored.
class CreatedInvitation {
  const CreatedInvitation({required this.relationshipId, required this.code});

  final String relationshipId;

  /// Canonical, unformatted code (see InvitationCode.format for display).
  final String code;
}

/// The code can't be used. Deliberately one case for every reason (mistyped,
/// unknown, expired, cancelled, already used by someone else), so the app
/// never reveals which invitations exist.
class InvitationUnavailable implements Exception {
  const InvitationUnavailable();

  @override
  String toString() => 'InvitationUnavailable';
}

/// The signed-in person already has a pending or accepted relationship with
/// this guardian (one live relationship per pair). Describes that existing
/// relationship from the person's own copy of it (the guardian's identity
/// projection), so the app can point to it; no profile is read.
class AlreadyConnected implements Exception {
  const AlreadyConnected({
    required this.relationshipId,
    required this.status,
    this.guardianDisplayName,
    this.guardianEmail,
  });

  final String relationshipId;

  /// [RelationshipStatus.pending] (waiting for their answer) or
  /// [RelationshipStatus.accepted] (already connected).
  final RelationshipStatus status;

  final String? guardianDisplayName;
  final String? guardianEmail;

  bool get isPending => status == RelationshipStatus.pending;

  // No identity here: exceptions can end up in logs.
  @override
  String toString() => 'AlreadyConnected(${status.value})';
}
