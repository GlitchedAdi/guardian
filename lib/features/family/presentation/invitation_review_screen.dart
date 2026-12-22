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
// The person inviting is the page; what connecting means is read on the way to
// the buttons. Who they are comes from the relationship's guardian identity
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
  static const String notSharedStatement =
      'Your battery level is shared only if you turn it on. They can ask for a photo, but only you '
      'can take and send one. You can message and alert each other.';

  static const String unavailableMessage =
      'This invitation isn\'t available. It may have been cancelled or already '
      'answered.';

  @override
  ConsumerState<InvitationReviewScreen> createState() => _InvitationReviewScreenState();
}

class _InvitationReviewScreenState extends ConsumerState<InvitationReviewScreen> {
  bool _answering = false;

  /// The server has their acceptance: only now is it said, with one pulse.
  bool _confirmed = false;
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
      setState(() => _confirmed = true);
      // Long enough to see it happen; not at all under reduced motion.
      await Future<void>.delayed(AppMotion.of(context, AppMotion.pulse));
      if (mounted) context.goNamed('protected');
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
          _ when _confirmed => _accepted(r),
          RelationshipStatus.pending => _decision(r, me),
          // This device shows it as accepted before the server has confirmed it.
          RelationshipStatus.accepted when _answering => _decision(r, me),
          RelationshipStatus.accepted => _accepted(r),
          RelationshipStatus.rejected => _closed('You declined this invitation. Nothing was shared.'),
          RelationshipStatus.cancelled => _closed('This invitation was cancelled by the person who sent it.'),
          RelationshipStatus.removed => _closed('This connection has ended.'),
        };
      },
    );
  }

  static String _who(GuardianRelationship r) =>
      nonEmptyText(r.guardianDisplayName) ?? nonEmptyText(r.guardianEmail) ?? 'Someone using Guardian';

  /// The same person through asking and connected, so accepting changes this
  /// heading in place and pulses the avatar.
  Widget _heading(GuardianRelationship r, String name, List<String> details) => Semantics(
        liveRegion: _confirmed,
        child: PersonHeading(
          name: name,
          avatarName: nonEmptyText(r.guardianDisplayName),
          details: details,
          pulse: _confirmed,
        ),
      );

  Widget _decision(GuardianRelationship r, AppUser me) {
    final TextTheme textTheme = context.textTheme;
    final String? name = nonEmptyText(r.guardianDisplayName);
    final String? email = nonEmptyText(r.guardianEmail);

    return FamilyPage(
      title: 'Invitation',
      header: _heading(r, _who(r), <String>[
        'wants to be your guardian.',
        if (name != null && email != null) email,
      ]),
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_error != null) ...<Widget>[
            FamilyNotice(message: _error!, isError: true),
            const SizedBox(height: AppSpacing.md),
          ],
          GuardianButton(
            label: 'Accept',
            size: GuardianButtonSize.large,
            expanded: true,
            isLoading: _answering,
            onPressed: _answering ? null : () => _accept(me),
          ),
          const SizedBox(height: AppSpacing.xs),
          GuardianButton(
            label: 'Decline',
            variant: GuardianButtonVariant.text,
            expanded: true,
            onPressed: _answering ? null : _decline,
          ),
        ],
      ),
      children: <Widget>[
        for (final (IconData icon, String line) in const <(IconData, String)>[
          (Icons.badge_outlined, 'They\'ll see your name, that you\'re connected, and since when.'),
          (Icons.location_on_outlined, InvitationReviewScreen.locationStatement),
          (Icons.lock_outline_rounded, InvitationReviewScreen.notSharedStatement),
          (Icons.logout_rounded, 'Either of you can end the connection at any time.'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: ExcludeSemantics(child: Icon(icon, size: 22, color: AppColors.textSecondary)),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: Text(line, style: textTheme.bodyLarge)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _accepted(GuardianRelationship r) => FamilyPage(
        title: 'Invitation',
        header: _heading(r, 'You\'re connected', <String>['${_who(r)} is your guardian.']),
        footer: _confirmed
            ? null
            : GuardianButton(
                label: 'Open Guardian',
                size: GuardianButtonSize.large,
                expanded: true,
                onPressed: () => context.goNamed('protected'),
              ),
        children: const <Widget>[],
      );

  Widget _closed(String message) => FamilyPage(
        title: 'Invitation',
        children: <Widget>[
          FamilyNotice(message: message),
          const SizedBox(height: AppSpacing.xl),
          GuardianButton(
            label: 'Back to Home',
            variant: GuardianButtonVariant.tonal,
            expanded: true,
            onPressed: _home,
          ),
        ],
      );

}
