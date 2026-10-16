import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/theme.dart';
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
// Use an invitation code (the person being invited). Redeeming binds them to
// the still-pending invitation so they can see who sent it; nothing is shared
// until they accept on the next screen. Every unusable code gets the same
// message, so the app never reveals which invitations exist. Two cases are
// told apart because they concern only this person's own data: a code they
// created themselves, and a guardian they already have an invitation from or
// a connection with (pointing to that existing relationship).
// ─────────────────────────────────────────────────────────────────────────────
class JoinInvitationScreen extends ConsumerStatefulWidget {
  const JoinInvitationScreen({super.key});

  /// Shown for every code that can't be used, whatever the reason.
  static const String unavailableMessage =
      'This code can\'t be used. It may be mistyped, expired, cancelled or '
      'already used. Ask the person who invited you for a new one.';

  static const String ownInvitationMessage =
      'You created this invitation. Share the code with the person you want '
      'to protect.';

  static String pendingMessage(String guardian) =>
      'You already have an invitation from $guardian. Review that invitation '
      'before using another code.';

  static String connectedMessage(String guardian) => 'You\'re already connected to $guardian.';

  /// True when [code] opens one of [created] (this person's own pending
  /// invitations). Compares the code's invitation id (its hash) with the ids
  /// already on those relationships; nothing is read for it.
  static bool isOwnInvitation(String code, Iterable<GuardianRelationship> created) {
    final String? canonical = InvitationCode.normalize(code);
    if (canonical == null) return false;
    final String id = InvitationCode.idFor(canonical);
    return created.any((GuardianRelationship r) => r.invitationId == id);
  }

  @override
  ConsumerState<JoinInvitationScreen> createState() => _JoinInvitationScreenState();
}

class _JoinInvitationScreenState extends ConsumerState<JoinInvitationScreen> {
  final TextEditingController _code = TextEditingController();
  bool _checking = false;
  bool _opening = false;
  String? _error;

  /// The message is information, not a failure (shown calmly).
  bool _informational = false;

  /// The existing relationship that blocked the code, when there is one.
  AlreadyConnected? _existing;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  /// This person's own pending invitations, only if already loaded (Home
  /// keeps them): no new read is started just to recognise their own code.
  Iterable<GuardianRelationship> _loadedOwnInvitations() {
    if (!ref.exists(createdInvitationsProvider)) return const <GuardianRelationship>[];
    return ref.read(createdInvitationsProvider).value ?? const <GuardianRelationship>[];
  }

  Future<void> _submit(AppUser me) async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _error = null;
      _informational = false;
      _existing = null;
    });
    // Never try to claim an invitation they created (the rules refuse it).
    if (JoinInvitationScreen.isOwnInvitation(_code.text, _loadedOwnInvitations())) {
      _fail(JoinInvitationScreen.ownInvitationMessage, informational: true);
      return;
    }
    try {
      final String relationshipId = await ref
          .read(relationshipRepositoryProvider)
          .redeemInvitation(code: _code.text, uid: me.uid);
      if (!mounted) return;
      setState(() => _checking = false);
      context.pushReplacementNamed(
        'family-invitation',
        pathParameters: <String, String>{'id': relationshipId},
      );
    } on InvitationUnavailable {
      _fail(JoinInvitationScreen.unavailableMessage);
    } on AlreadyConnected catch (existing) {
      final String who = _guardianName(existing);
      _fail(
        existing.isPending
            ? JoinInvitationScreen.pendingMessage(who)
            : JoinInvitationScreen.connectedMessage(who),
        existing: existing,
        informational: true,
      );
    } catch (_) {
      _fail('Couldn\'t check the code. Check your connection and try again.');
    }
  }

  void _fail(String message, {AlreadyConnected? existing, bool informational = false}) {
    if (!mounted) return;
    setState(() {
      _checking = false;
      _error = message;
      _informational = informational;
      _existing = existing;
    });
  }

  static String _guardianName(AlreadyConnected existing) =>
      _nonEmpty(existing.guardianDisplayName) ??
      _nonEmpty(existing.guardianEmail) ??
      'this guardian';

  static String? _nonEmpty(String? s) {
    final String? t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  /// The pending invitation they already have: its existing review screen.
  void _reviewExisting(AlreadyConnected existing) {
    context.pushReplacementNamed(
      'family-invitation',
      pathParameters: <String, String>{'id': existing.relationshipId},
    );
  }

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
  Widget build(BuildContext context) {
    final AppUser? me = ref.watch(currentAppUserProvider).value;
    final AlreadyConnected? existing = _existing;

    return FamilyPage(
      title: 'Use an invitation code',
      intro: 'Enter the code someone shared with you. You\'ll see who invited '
          'you before you decide, and nothing is shared unless you accept.',
      children: <Widget>[
        GuardianTextField(
          controller: _code,
          labelText: 'Invitation code',
          hintText: 'XXXX-XXXX-XXXX-XXXX-XXXX',
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.go,
          enabled: me != null && !_checking,
          onSubmitted: me == null ? null : (_) => _submit(me),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          FamilyNotice(message: _error!, isError: !_informational),
        ],
        if (existing != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          if (existing.isPending)
            GuardianButton(
              label: 'Review invitation',
              variant: GuardianButtonVariant.outlined,
              expanded: true,
              onPressed: () => _reviewExisting(existing),
            )
          else
            GuardianButton(
              label: 'Open Guardian',
              variant: GuardianButtonVariant.outlined,
              expanded: true,
              icon: busyIndicator(_opening),
              onPressed: _opening ? null : _openGuardian,
            ),
        ],
        if (me == null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          const FamilyNotice(message: 'Log in to use an invitation code.'),
        ],
        const SizedBox(height: AppSpacing.xl),
        GuardianButton(
          label: 'Continue',
          expanded: true,
          icon: busyIndicator(_checking),
          onPressed: me == null || _checking ? null : () => _submit(me),
        ),
      ],
    );
  }
}
