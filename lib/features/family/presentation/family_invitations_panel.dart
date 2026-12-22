import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../models/guardian_relationship.dart';
import '../models/relationship_role.dart';
import '../models/relationship_status.dart';
import '../providers/family_providers.dart';
import '../services/invitation_code.dart';
import 'add_family.dart';
import 'family_page.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Family invitations on either home: those waiting for this person's answer
// (they come first), the one way to add someone, and one quiet line for each
// invitation they created, which opens in place to cancel it. Nothing claims
// delivery: Guardian only makes codes; people share them.
// ─────────────────────────────────────────────────────────────────────────────
class FamilyInvitationsPanel extends ConsumerWidget {
  const FamilyInvitationsPanel({
    super.key,
    this.now,
    this.showAdd = true,
    this.scanFirst = false,
  });

  /// For tests: the clock used for expiry labels (enforcement is server-side).
  final DateTime Function()? now;

  /// Off when the page has its own [AddFamilyButton].
  final bool showAdd;

  /// See [AddFamilyButton.scanFirst].
  final bool scanFirst;

  static const String receivedErrorMessage =
      'Couldn\'t load invitations sent to you. Check your connection and try '
      'again.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Invitations waiting for this person's answer. A failed load is said,
    // never shown as "none".
    final AsyncValue<List<GuardianRelationship>> receivedState = ref.watch(
      pendingInvitationsProvider,
    );
    final List<GuardianRelationship> received =
        receivedState.value ?? const <GuardianRelationship>[];
    final AsyncValue<List<GuardianRelationship>> created = ref.watch(
      createdInvitationsProvider,
    );

    // 48dp controls on every platform (desktop's compact density would
    // shrink them to 40).
    return Theme(
      data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (receivedState.hasError) ...<Widget>[
            const FamilyNotice(
              message: FamilyInvitationsPanel.receivedErrorMessage,
              isError: true,
            ),
            Center(
              child: TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.standard,
                ),
                onPressed: () => ref.invalidate(pendingInvitationsProvider),
                child: const Text('Try again'),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          for (final GuardianRelationship r in received) ...<Widget>[
            _ReceivedInvitation(relationship: r),
            const SizedBox(height: AppSpacing.md),
          ],
          if (showAdd) AddFamilyButton(scanFirst: scanFirst),
          ...switch (created) {
            AsyncData(:final List<GuardianRelationship> value)
                when value.isNotEmpty =>
              <Widget>[
                for (final GuardianRelationship r in value) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  _CreatedInvitation(key: ValueKey<String>(r.id), relationship: r, now: now),
                ],
              ],
            AsyncError() => <Widget>[
              const SizedBox(height: AppSpacing.md),
              const FamilyNotice(
                message: 'Couldn\'t load your invitations.',
                isError: true,
              ),
            ],
            _ => const <Widget>[],
          },
        ],
      ),
    );
  }
}

/// An invitation this person redeemed and hasn't answered yet.
class _ReceivedInvitation extends StatelessWidget {
  const _ReceivedInvitation({required this.relationship});

  final GuardianRelationship relationship;

  @override
  Widget build(BuildContext context) {
    final String? name = nonEmptyText(relationship.guardianDisplayName);
    final String who = name ?? nonEmptyText(relationship.guardianEmail) ?? 'Someone using Guardian';

    return Material(
      color: AppColors.surfaceContainer,
      borderRadius: AppBorderRadius.card,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  PersonAvatar(name: name),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(who, style: context.textTheme.titleLarge),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          'wants to be your guardian. Nothing is shared unless you accept.',
                          style: context.textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            GuardianButton(
              label: 'Review invitation',
              expanded: true,
              onPressed: () => context.pushNamed(
                'family-invitation',
                pathParameters: <String, String>{'id': relationship.id},
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A pending invitation this person created, with its real state.
class _CreatedInvitation extends ConsumerStatefulWidget {
  const _CreatedInvitation({super.key, required this.relationship, this.now});

  final GuardianRelationship relationship;
  final DateTime Function()? now;

  @override
  ConsumerState<_CreatedInvitation> createState() => _CreatedInvitationState();
}

class _CreatedInvitationState extends ConsumerState<_CreatedInvitation> {
  bool _cancelling = false;
  bool _failed = false;
  bool _open = false;

  Future<void> _cancel() async {
    setState(() {
      _cancelling = true;
      _failed = false;
    });
    try {
      await ref
          .read(relationshipRepositoryProvider)
          .updateRelationshipStatus(
            widget.relationship.id,
            RelationshipStatus.cancelled,
          );
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
    if (mounted) setState(() => _cancelling = false);
  }

  @override
  Widget build(BuildContext context) {
    final GuardianRelationship r = widget.relationship;
    final DateTime expires = r.createdAt.add(InvitationCode.validity);
    final bool redeemed = r.protectedPersonUid.isNotEmpty;
    final bool expired =
        !redeemed && !(widget.now ?? DateTime.now)().isBefore(expires);
    final String who = switch (r.role) {
      RelationshipRole.other => 'someone',
      final RelationshipRole role => 'your ${relationshipRoleLabel(role).toLowerCase()}',
    };

    final String title = expired
        ? 'Invitation expired'
        : redeemed
        ? 'Waiting for $who to answer'
        : 'Waiting for $who to join';
    final String state = expired
        ? 'For $who. The code no longer works.'
        : redeemed
        ? 'They used your code.'
        : 'Code not used yet. Works until ${DateFormat.yMMMd().format(expires)}.';

    return ExpandableCard(
      expanded: _open,
      onToggle: (bool open) => setState(() => _open = open),
      // Quieter than a person's card: this is only waiting.
      color: AppColors.surface,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: context.textTheme.titleSmall),
          Text(
            state,
            style: context.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (!redeemed && !expired) ...<Widget>[
            Text(
              'The code was shown only once. If it got lost, cancel this and add them again.',
              style: context.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (_failed) ...<Widget>[
            const FamilyNotice(
              message: 'Couldn\'t cancel. Try again.',
              isError: true,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          GuardianButton(
            label: expired ? 'Remove' : 'Cancel invitation',
            variant: GuardianButtonVariant.tonal,
            expanded: true,
            onPressed: _cancelling ? null : _cancel,
          ),
        ],
      ),
    );
  }
}
