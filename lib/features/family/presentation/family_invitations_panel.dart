import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../models/guardian_relationship.dart';
import '../models/relationship_status.dart';
import '../providers/family_providers.dart';
import '../services/invitation_code.dart';
import 'family_page.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Guardian Home: family invitations. Entry points (add a family member, use a
// code), invitations waiting for this person's answer, and invitations this
// person created with their honest state and a Cancel action. Nothing claims
// delivery: Guardian only makes codes; people share them.
// ─────────────────────────────────────────────────────────────────────────────
class FamilyInvitationsPanel extends ConsumerWidget {
  const FamilyInvitationsPanel({super.key, this.now});

  /// For tests: the clock used for expiry labels (enforcement is server-side).
  final DateTime Function()? now;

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
          GuardianButton(
            label: 'Add family member',
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            // Quiet secondary action (outlined): Home stays about the people.
            variant: GuardianButtonVariant.outlined,
            expanded: true,
            onPressed: () => context.pushNamed('family-invite'),
          ),
          const SizedBox(height: AppSpacing.xs),
          Center(
            child: TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.standard,
              ),
              onPressed: () => context.pushNamed('family-join'),
              child: const Text('Have an invitation code?'),
            ),
          ),
          ...switch (created) {
            AsyncData(:final List<GuardianRelationship> value)
                when value.isNotEmpty =>
              <Widget>[
                const SizedBox(height: AppSpacing.xl),
                const SectionHeader(title: 'Invitations you created'),
                const SizedBox(height: AppSpacing.sm),
                for (int i = 0; i < value.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: AppSpacing.md),
                  _CreatedInvitation(relationship: value[i], now: now),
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
    final String who =
        _nonEmpty(relationship.guardianDisplayName) ??
        _nonEmpty(relationship.guardianEmail) ??
        'someone';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppBorderRadius.card,
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Invitation from $who', style: context.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Waiting for your answer. Nothing is shared unless you accept.',
            style: context.textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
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
    );
  }
}

/// A pending invitation this person created, with its real state.
class _CreatedInvitation extends ConsumerStatefulWidget {
  const _CreatedInvitation({required this.relationship, this.now});

  final GuardianRelationship relationship;
  final DateTime Function()? now;

  @override
  ConsumerState<_CreatedInvitation> createState() => _CreatedInvitationState();
}

class _CreatedInvitationState extends ConsumerState<_CreatedInvitation> {
  bool _cancelling = false;
  bool _failed = false;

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
    final textTheme = context.textTheme;
    final DateTime created = r.createdAt;
    final DateTime expires = created.add(InvitationCode.validity);
    final bool redeemed = r.protectedPersonUid.isNotEmpty;
    final bool expired =
        !redeemed && !(widget.now ?? DateTime.now)().isBefore(expires);

    final String state = redeemed
        ? 'Code used. Waiting for their answer.'
        : expired
        ? 'Expired. Cancel it and create a new one.'
        : 'Not used yet. Expires ${DateFormat.yMMMd().format(expires)}.';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppBorderRadius.card,
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Invitation · ${relationshipRoleLabel(r.role)}',
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                StatusPill(
                  label: expired ? 'Expired' : 'Pending',
                  icon: expired
                      ? Icons.timer_off_outlined
                      : Icons.schedule_rounded,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  state,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                Text(
                  'Created ${DateFormat.yMMMd().format(created)}',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (_failed) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            const FamilyNotice(
              message: 'Couldn\'t cancel. Try again.',
              isError: true,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.standard,
            ),
            onPressed: _cancelling ? null : _cancel,
            child: const Text('Cancel invitation'),
          ),
        ],
      ),
    );
  }
}

String? _nonEmpty(String? s) {
  final String? t = s?.trim();
  return (t == null || t.isEmpty) ? null : t;
}
