import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/widgets.dart';
import '../../auth/models/app_user.dart';
import '../../auth/models/auth_route_target.dart';
import '../../auth/providers/auth_providers.dart';
import '../models/family_invitation.dart';
import '../models/guardian_relationship.dart';
import '../models/user_experience.dart';
import '../providers/family_providers.dart';
import '../services/invitation_code.dart';
import 'family_page.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Using an invitation code, typed or scanned: one path for both. Redeeming
// binds this person to the still-pending invitation so they can see who sent
// it; accepting is always the separate review step. Every unusable code gets
// the same message, so the app never reveals which invitations exist. Two
// cases are told apart because they concern only this person's own data: a
// code they created themselves, and a guardian they already know.
// ─────────────────────────────────────────────────────────────────────────────
class InvitationMessages {
  const InvitationMessages._();

  /// Shown for every code that can't be used, whatever the reason.
  static const String unavailable =
      'This code can\'t be used. It may be mistyped, expired, cancelled or '
      'already used. Ask the person who invited you for a new one.';

  static const String own =
      'You created this invitation. Share the code with the person you want '
      'to protect.';

  static const String offline = 'Couldn\'t check the code. Check your connection and try again.';

  static const String signedOut = 'Log in to use an invitation code.';

  static String pending(String guardian) =>
      'You already have an invitation from $guardian. Review that invitation '
      'before using another code.';

  static String connected(String guardian) => 'You\'re already connected to $guardian.';
}

/// What came of a code: an invitation to review, or why there is none.
class RedeemOutcome {
  const RedeemOutcome.toReview(String this.relationshipId)
      : message = null,
        informational = false,
        existing = null;

  const RedeemOutcome.failed(String this.message, {this.informational = false, this.existing})
      : relationshipId = null;

  final String? relationshipId;
  final String? message;

  /// The message is information, not a failure (shown calmly).
  final bool informational;

  /// The existing relationship that blocked the code, when there is one.
  final AlreadyConnected? existing;
}

/// Redeems [code] for the signed-in person. Never throws.
Future<RedeemOutcome> redeemInvitationCode(WidgetRef ref, String code) async {
  try {
    final AppUser? me = await ref.read(currentAppUserProvider.future);
    if (me == null) {
      return const RedeemOutcome.failed(InvitationMessages.signedOut, informational: true);
    }
    // Never try to claim an invitation they created (the rules refuse it).
    // Only if already loaded (Home keeps them): no read is started for this.
    final Iterable<GuardianRelationship> own = ref.exists(createdInvitationsProvider)
        ? ref.read(createdInvitationsProvider).value ?? const <GuardianRelationship>[]
        : const <GuardianRelationship>[];
    if (isOwnInvitation(code, own)) {
      return const RedeemOutcome.failed(InvitationMessages.own, informational: true);
    }
    return RedeemOutcome.toReview(
      await ref.read(relationshipRepositoryProvider).redeemInvitation(code: code, uid: me.uid),
    );
  } on InvitationUnavailable {
    return const RedeemOutcome.failed(InvitationMessages.unavailable);
  } on AlreadyConnected catch (existing) {
    final String who = nonEmptyText(existing.guardianDisplayName) ??
        nonEmptyText(existing.guardianEmail) ??
        'this guardian';
    return RedeemOutcome.failed(
      existing.isPending ? InvitationMessages.pending(who) : InvitationMessages.connected(who),
      existing: existing,
      informational: true,
    );
  } catch (_) {
    return const RedeemOutcome.failed(InvitationMessages.offline);
  }
}

/// True when [code] opens one of [created] (this person's own pending
/// invitations). Compares the code's invitation id (its hash) with the ids
/// already on those relationships; nothing is read for it.
bool isOwnInvitation(String code, Iterable<GuardianRelationship> created) {
  final String? canonical = InvitationCode.normalize(code);
  if (canonical == null) return false;
  final String id = InvitationCode.idFor(canonical);
  return created.any((GuardianRelationship r) => r.invitationId == id);
}

/// The way on from a code that led to a relationship they already have.
class ExistingInvitationAction extends ConsumerStatefulWidget {
  const ExistingInvitationAction({super.key, required this.existing});

  final AlreadyConnected existing;

  @override
  ConsumerState<ExistingInvitationAction> createState() => _ExistingInvitationActionState();
}

class _ExistingInvitationActionState extends ConsumerState<ExistingInvitationAction> {
  bool _opening = false;

  /// Already connected: wherever their accepted relationships lead, resolved
  /// the same way as at sign-in (never assumed). If that can't finish
  /// promptly, the start screen resolves it, with Try again and Sign out.
  Future<void> _openGuardian() async {
    setState(() => _opening = true);
    ref.invalidate(userExperienceProvider);
    final UserExperience experience;
    try {
      experience = await ref.read(userExperienceProvider.future).timeout(routeResolutionSlowAfter);
    } catch (_) {
      if (mounted) context.goNamed('splash');
      return;
    }
    if (!mounted) return;
    setState(() => _opening = false);
    context.goNamed(AuthRouteTargetX.fromExperience(experience).routeName);
  }

  @override
  Widget build(BuildContext context) => widget.existing.isPending
      ? GuardianButton(
          label: 'Review invitation',
          variant: GuardianButtonVariant.tonal,
          expanded: true,
          onPressed: () => context.pushReplacementNamed(
            'family-invitation',
            pathParameters: <String, String>{'id': widget.existing.relationshipId},
          ),
        )
      : GuardianButton(
          label: 'Open Guardian',
          variant: GuardianButtonVariant.tonal,
          expanded: true,
          isLoading: _opening,
          onPressed: _opening ? null : _openGuardian,
        );
}
