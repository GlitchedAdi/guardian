import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../family/models/models.dart';
import '../../../family/presentation/family_invitations_panel.dart';
import '../../../location/models/location_models.dart';
import '../../../location/presentation/guardian_location_section.dart';
import '../../../location/presentation/location_text.dart';
import '../../../location/providers/location_providers.dart';
import '../../../family/providers/family_providers.dart';
import '../widgets/dashboard_page_frame.dart';
import '../widgets/guardian_header.dart';
import '../widgets/protected_person_card.dart';
import '../widgets/recent_activity.dart';

// ─────────────────────────────────────────────────────────────────────────────
// HomePage — Guardian Home.
// Header → Protected people → Recent activity.
// Protected people come from the existing accepted-relationship stream
// (guardianRelationshipsProvider). Real fields used: the protected person's
// own identity projection (protectedPersonDisplayName), role and acceptedAt
// ("Connected since"). Their users/{uid} profile is never read, and their
// email is not shown. Without a shared name (older relationships), the role is
// the "who". updatedAt is the relationship record's timestamp, not a safety
// update, so it is deliberately not shown as "Last update". Status, location,
// battery and activity have no data source yet, so they are shown honestly as
// unknown / not available.
// ─────────────────────────────────────────────────────────────────────────────
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const DashboardPageFrame(
      child: SingleChildScrollView(
        padding: DashboardLayout.scrollPadding,
        child: RevealSequence(
          children: [
            Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.xxl),
              child: GuardianHeader(),
            ),
            Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.md),
              child: _ProtectedPeopleSection(),
            ),
            // Add a family member / use a code / pending invitations.
            Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.xxl),
              child: FamilyInvitationsPanel(),
            ),
            // "Share my location" (only when there is family to share with).
            GuardianLocationSection(),
            RecentActivity(),
          ],
        ),
      ),
    );
  }
}

class _ProtectedPeopleSection extends ConsumerWidget {
  const _ProtectedPeopleSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final relationships = ref.watch(guardianRelationshipsProvider);

    final (String stateKey, Widget content) = relationships.when(
      loading: () => ('loading', const ProtectedPersonCardSkeleton()),
      error: (_, _) => (
        'error',
        ErrorState(
          title: 'Couldn\'t load protected people',
          message: 'Check your connection and try again.',
          onRetry: () => ref.invalidate(guardianRelationshipsProvider),
        ),
      ),
      data: (List<GuardianRelationship> list) => list.isEmpty
          ? (
              'empty',
              const EmptyState(
                compact: true,
                glyph: GuardianShield(),
                title: 'No one connected yet',
                message:
                    'People you protect will appear here once they are '
                    'connected to you.',
              ),
            )
          : (
              'data',
              Column(
                children: [
                  for (int i = 0; i < list.length; i++) ...[
                    if (i > 0) const SizedBox(height: AppSpacing.md),
                    _PersonCard(relationship: list[i]),
                  ],
                ],
              ),
            ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'Protected people'),
        const SizedBox(height: AppSpacing.sm),
        StateCrossFade(stateKey: stateKey, child: content),
      ],
    );
  }

  static String _roleLabel(RelationshipRole role) => switch (role) {
        RelationshipRole.spouse => 'Spouse',
        RelationshipRole.child => 'Child',
        RelationshipRole.parent => 'Parent',
        RelationshipRole.sibling => 'Sibling',
        RelationshipRole.friend => 'Friend',
        RelationshipRole.other => 'Protected person',
      };

  static String? _connectedSince(DateTime? acceptedAt) {
    if (acceptedAt == null) return null;
    return 'Connected since ${DateFormat.yMMMd().format(acceptedAt)}';
  }
}

/// One protected person: who → relationship → since when, then their real
/// location state. With a shared name the name is the "who" and the
/// relationship moves into the detail line; without one, the relationship is
/// the "who", exactly as before. Location comes only from the relationship's
/// location document; an unknown state (loading, error) keeps the original
/// "nothing available" wording rather than guessing.
class _PersonCard extends ConsumerWidget {
  const _PersonCard({required this.relationship});

  final GuardianRelationship relationship;

  static String? _nonEmpty(String? s) {
    final String? t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? name = _nonEmpty(relationship.protectedPersonDisplayName);
    final String role = _ProtectedPeopleSection._roleLabel(relationship.role);
    final String? since = _ProtectedPeopleSection._connectedSince(relationship.acceptedAt);

    final AsyncValue<ProtectedPersonLocationShare?> share =
        ref.watch(protectedPersonShareProvider(relationship.id));
    final SharedLocation? latest = share.value?.latest;
    final String? unavailable = switch (share) {
      AsyncData(value: null) => ProtectedPersonCard.sharingOffMessage,
      AsyncData(value: ProtectedPersonLocationShare(latest: null)) =>
        ProtectedPersonCard.waitingForLocationMessage,
      _ => null,
    };

    final String title;
    final String? subtitle;
    if (name == null) {
      title = role;
      subtitle = since;
    } else {
      // "Protected person" (role "other") says nothing beside a real name.
      final String? relation = relationship.role == RelationshipRole.other ? null : role;
      final String detail = <String?>[relation, since].whereType<String>().join(' · ');
      title = name;
      subtitle = detail.isEmpty ? null : detail;
    }

    return ProtectedPersonCard(
      title: title,
      name: name,
      subtitle: subtitle,
      // The time the device obtained the fix: "Last update" / "Last seen".
      lastUpdated: latest?.recordedAt,
      locationLabel: latest == null ? null : LocationText.place(latest),
      unavailableMessage: unavailable,
    );
  }
}
