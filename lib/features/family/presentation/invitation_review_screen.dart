import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/models/app_user.dart';
import '../../auth/providers/auth_providers.dart';
import '../models/guardian_relationship.dart';
import '../models/relationship_status.dart';
import '../providers/family_providers.dart';
import 'family_page.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Invitation review (the person being invited, after redeeming a code).
// Who is inviting comes from the relationship's guardian identity
// projection; no profile is read. Accept = pending → accepted (server time),
// then this person's own name from their own profile is shared. Decline =
// pending → rejected, nothing shared.
// ─────────────────────────────────────────────────────────────────────────────
class InvitationReviewScreen extends ConsumerStatefulWidget {
  const InvitationReviewScreen({super.key, required this.relationshipId});

  final String relationshipId;

  /// What connecting shares about location (Phase 13): only by choice, on
  /// either side; nothing is tracked continuously or shared automatically.
  static const String locationStatement =
      'Your location is shared only if you turn on location sharing. They can '
      'share their location with you when they choose.';
  static const String notSharedStatement = 'Battery and activity aren\'t shared.';

  static const String unavailableMessage =
      'This invitation isn\'t available. It may have been cancelled or already '
      'answered.';

  @override
  ConsumerState<InvitationReviewScreen> createState() => _InvitationReviewScreenState();
}

class _InvitationReviewScreenState extends ConsumerState<InvitationReviewScreen> {
  bool _answering = false;
  String? _error;

  Future<void> _accept(AppUser me) async {
    setState(() {
      _answering = true;
      _error = null;
    });
    try {
      await ref
          .read(relationshipRepositoryProvider)
          .acceptInvitation(widget.relationshipId, displayName: me.name);
      if (!mounted) return;
      // The experience is resolved from accepted relationships.
      ref.invalidate(userExperienceProvider);
      context.goNamed('protected');
    } catch (_) {
      _fail();
    }
  }

  Future<void> _decline() async {
    setState(() {
      _answering = true;
      _error = null;
    });
    try {
      await ref
          .read(relationshipRepositoryProvider)
          .updateRelationshipStatus(widget.relationshipId, RelationshipStatus.rejected);
      if (mounted) setState(() => _answering = false);
    } catch (_) {
      _fail();
    }
  }

  void _fail() {
    if (!mounted) return;
    setState(() {
      _answering = false;
      _error = 'Couldn\'t send your answer. Check your connection and try again.';
    });
  }

  void _home() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed('user');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppUser? me = ref.watch(currentAppUserProvider).value;
    final AsyncValue<GuardianRelationship?> relationship =
        ref.watch(relationshipByIdProvider(widget.relationshipId));

    return relationship.when(
      loading: () => FamilyPage(
        title: 'Invitation',
        children: <Widget>[
          Semantics(
            label: 'Loading invitation',
            child: const Skeleton(width: double.infinity, height: 120),
          ),
        ],
      ),
      error: (_, _) => _closed(InvitationReviewScreen.unavailableMessage),
      data: (GuardianRelationship? r) {
        if (r == null || me == null || r.protectedPersonUid != me.uid) {
          return _closed(InvitationReviewScreen.unavailableMessage);
        }
        return switch (r.status) {
          RelationshipStatus.pending => _decision(r, me),
          RelationshipStatus.accepted => _accepted(),
          RelationshipStatus.rejected => _closed('You declined this invitation. Nothing was shared.'),
          RelationshipStatus.cancelled => _closed('This invitation was cancelled by the person who sent it.'),
          RelationshipStatus.removed => _closed('This connection has ended.'),
        };
      },
    );
  }

  Widget _decision(GuardianRelationship r, AppUser me) {
    final textTheme = context.textTheme;
    final String? name = _nonEmpty(r.guardianDisplayName);
    final String? email = _nonEmpty(r.guardianEmail);
    final String who = name ?? email ?? 'Someone using Guardian';

    return FamilyPage(
      title: 'Invitation to connect',
      children: <Widget>[
        // Who is inviting: one summary for screen readers.
        MergeSemantics(
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppBorderRadius.card,
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                PersonAvatar(name: name),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(who, style: textTheme.titleLarge),
                      if (name != null && email != null)
                        Text(
                          email,
                          style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
                        ),
                      const SizedBox(height: AppSpacing.xs),
                      Text('wants to be your guardian.', style: textTheme.bodyLarge),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        const SectionHeader(title: 'What connecting means'),
        const SizedBox(height: AppSpacing.sm),
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppBorderRadius.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'They\'ll see your name, that you\'re connected, and since when.',
                style: textTheme.bodyLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(InvitationReviewScreen.locationStatement, style: textTheme.bodyLarge),
              const SizedBox(height: AppSpacing.sm),
              Text(InvitationReviewScreen.notSharedStatement, style: textTheme.bodyLarge),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Changing or ending a connection isn\'t available in the app yet.',
                style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          FamilyNotice(message: _error!, isError: true),
        ],
        const SizedBox(height: AppSpacing.xl),
        GuardianButton(
          label: 'Accept',
          expanded: true,
          icon: busyIndicator(_answering),
          onPressed: _answering ? null : () => _accept(me),
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(visualDensity: VisualDensity.standard),
            onPressed: _answering ? null : _decline,
            child: const Text('Decline'),
          ),
        ),
      ],
    );
  }

  Widget _accepted() => FamilyPage(
        title: 'You\'re connected',
        intro: 'You accepted this invitation.',
        children: <Widget>[
          GuardianButton(
            label: 'Open Guardian',
            expanded: true,
            onPressed: () => context.goNamed('protected'),
          ),
        ],
      );

  Widget _closed(String message) => FamilyPage(
        title: 'Invitation',
        children: <Widget>[
          FamilyNotice(message: message),
          const SizedBox(height: AppSpacing.xl),
          GuardianButton(
            label: 'Back to Home',
            variant: GuardianButtonVariant.outlined,
            expanded: true,
            onPressed: _home,
          ),
        ],
      );

  static String? _nonEmpty(String? s) {
    final String? t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }
}
