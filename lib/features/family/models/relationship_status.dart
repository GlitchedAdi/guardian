enum RelationshipStatus {
  pending,
  accepted,
  rejected,
  cancelled,
  removed,
}

extension RelationshipStatusX on RelationshipStatus {
  String get value => switch (this) {
        RelationshipStatus.pending => 'pending',
        RelationshipStatus.accepted => 'accepted',
        RelationshipStatus.rejected => 'rejected',
        RelationshipStatus.cancelled => 'cancelled',
        RelationshipStatus.removed => 'removed',
      };

  static RelationshipStatus fromValue(String? value) {
    return switch (value?.toLowerCase()) {
      'accepted' => RelationshipStatus.accepted,
      'rejected' => RelationshipStatus.rejected,
      'cancelled' => RelationshipStatus.cancelled,
      'removed' => RelationshipStatus.removed,
      _ => RelationshipStatus.pending,
    };
  }
}
