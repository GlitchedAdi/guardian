import 'package:cloud_firestore/cloud_firestore.dart';

import 'relationship_role.dart';
import 'relationship_status.dart';

/// A guardian ↔ protected person relationship.
///
/// The optional identity fields are each participant's own identity, shared
/// only with the other participant (relationship reads are participant-only).
/// They replace reading the other person's `users/{uid}` profile:
/// * [guardianDisplayName], [guardianEmail]: maintained by the guardian
/// * [protectedPersonDisplayName]: maintained by the protected person
/// Older relationships don't have them; every reader must fall back.
class GuardianRelationship {
  const GuardianRelationship({
    required this.id,
    required this.guardianUid,
    required this.protectedPersonUid,
    required this.status,
    required this.role,
    required this.initiatedBy,
    required this.createdAt,
    this.acceptedAt,
    required this.updatedAt,
    this.guardianDisplayName,
    this.guardianEmail,
    this.protectedPersonDisplayName,
    this.invitationId,
  });

  final String id;
  final String guardianUid;
  final String protectedPersonUid;
  final RelationshipStatus status;
  final RelationshipRole role;
  final String initiatedBy;
  final DateTime createdAt;
  final DateTime? acceptedAt;
  final DateTime updatedAt;
  final String? guardianDisplayName;
  final String? guardianEmail;
  final String? protectedPersonDisplayName;

  /// For code invitations: the id of invitations/{invitationId}
  /// (sha256 of the code; the code itself is never stored). Read-only: it is
  /// set when the invitation is created and never written from here.
  final String? invitationId;

  /// A string field, or null when missing or not a string (older or
  /// malformed records never throw).
  static String? _optionalString(Object? value) => value is String ? value : null;

  factory GuardianRelationship.fromMap(Map<String, dynamic> map, String docId) {
    final Object? createdAtVal = map['createdAt'];
    final Object? acceptedAtVal = map['acceptedAt'];
    final Object? updatedAtVal = map['updatedAt'];

    return GuardianRelationship(
      id: docId.isNotEmpty ? docId : (map['id'] as String? ?? ''),
      guardianUid: map['guardianUid'] as String? ?? '',
      protectedPersonUid: map['protectedPersonUid'] as String? ?? '',
      status: RelationshipStatusX.fromValue(map['status'] as String?),
      role: RelationshipRoleX.fromValue(map['role'] as String?),
      initiatedBy: map['initiatedBy'] as String? ?? '',
      createdAt: createdAtVal is Timestamp
          ? createdAtVal.toDate()
          : DateTime.fromMillisecondsSinceEpoch(0),
      acceptedAt: acceptedAtVal is Timestamp ? acceptedAtVal.toDate() : null,
      updatedAt: updatedAtVal is Timestamp
          ? updatedAtVal.toDate()
          : DateTime.fromMillisecondsSinceEpoch(0),
      guardianDisplayName: _optionalString(map['guardianDisplayName']),
      guardianEmail: _optionalString(map['guardianEmail']),
      protectedPersonDisplayName: _optionalString(map['protectedPersonDisplayName']),
      invitationId: _optionalString(map['invitationId']),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'guardianUid': guardianUid,
      'protectedPersonUid': protectedPersonUid,
      'status': status.value,
      'role': role.value,
      'initiatedBy': initiatedBy,
      'createdAt': Timestamp.fromDate(createdAt),
      'acceptedAt': acceptedAt != null ? Timestamp.fromDate(acceptedAt!) : null,
      'updatedAt': Timestamp.fromDate(updatedAt),
      // Identity fields are written only when known, so a guardian's
      // invitation never carries the protected person's identity.
      if (guardianDisplayName != null) 'guardianDisplayName': guardianDisplayName,
      if (guardianEmail != null) 'guardianEmail': guardianEmail,
      if (protectedPersonDisplayName != null)
        'protectedPersonDisplayName': protectedPersonDisplayName,
      // invitationId is deliberately not written: only createInvitation sets
      // it, together with its invitations/ document.
    };
  }

  GuardianRelationship copyWith({
    String? id,
    String? guardianUid,
    String? protectedPersonUid,
    RelationshipStatus? status,
    RelationshipRole? role,
    String? initiatedBy,
    DateTime? createdAt,
    DateTime? acceptedAt,
    DateTime? updatedAt,
    String? guardianDisplayName,
    String? guardianEmail,
    String? protectedPersonDisplayName,
    String? invitationId,
  }) {
    return GuardianRelationship(
      id: id ?? this.id,
      guardianUid: guardianUid ?? this.guardianUid,
      protectedPersonUid: protectedPersonUid ?? this.protectedPersonUid,
      status: status ?? this.status,
      role: role ?? this.role,
      initiatedBy: initiatedBy ?? this.initiatedBy,
      createdAt: createdAt ?? this.createdAt,
      acceptedAt: acceptedAt ?? this.acceptedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      guardianDisplayName: guardianDisplayName ?? this.guardianDisplayName,
      guardianEmail: guardianEmail ?? this.guardianEmail,
      protectedPersonDisplayName:
          protectedPersonDisplayName ?? this.protectedPersonDisplayName,
      invitationId: invitationId ?? this.invitationId,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GuardianRelationship &&
        other.id == id &&
        other.guardianUid == guardianUid &&
        other.protectedPersonUid == protectedPersonUid &&
        other.status == status &&
        other.role == role &&
        other.initiatedBy == initiatedBy &&
        other.createdAt == createdAt &&
        other.acceptedAt == acceptedAt &&
        other.updatedAt == updatedAt &&
        other.guardianDisplayName == guardianDisplayName &&
        other.guardianEmail == guardianEmail &&
        other.protectedPersonDisplayName == protectedPersonDisplayName &&
        other.invitationId == invitationId;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      guardianUid,
      protectedPersonUid,
      status,
      role,
      initiatedBy,
      createdAt,
      acceptedAt,
      updatedAt,
      guardianDisplayName,
      guardianEmail,
      protectedPersonDisplayName,
      invitationId,
    );
  }
}
