import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/models/app_user.dart';
import '../../auth/providers/auth_providers.dart';
import '../models/family_invitation.dart';
import '../models/guardian_relationship.dart';
import '../models/relationship_role.dart';
import '../models/relationship_status.dart';
import '../providers/family_providers.dart';
import '../services/invitation_code.dart';
import '../services/invitation_qr.dart';
import 'family_page.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Show my code (guardian). One question, who they are; its answer creates a pending,
// one-time invitation that carries only the guardian's own name and email. The
// code is shown once: large, to be scanned by the person beside them, and as
// text to copy. Guardian doesn't send anything and doesn't claim to. Whoever
// redeems the code first can respond to it, so the guardian is told to share
// it only with the person they mean. While the screen is open it follows the
// invitation, so the code gives way to "waiting" and then "connected".
// ─────────────────────────────────────────────────────────────────────────────
class CreateInvitationScreen extends ConsumerStatefulWidget {
  const CreateInvitationScreen({super.key, this.now});

  /// For tests: the clock used to show the expiry date.
  final DateTime Function()? now;

  @override
  ConsumerState<CreateInvitationScreen> createState() => _CreateInvitationScreenState();
}

class _CreateInvitationScreenState extends ConsumerState<CreateInvitationScreen> {
  static const List<RelationshipRole> _roles = <RelationshipRole>[
    RelationshipRole.child,
    RelationshipRole.parent,
    RelationshipRole.spouse,
    RelationshipRole.sibling,
    RelationshipRole.friend,
    RelationshipRole.other,
  ];

  /// The answer whose code is being made.
  RelationshipRole? _creating;
  String? _error;
  CreatedInvitation? _created;
  DateTime? _createdAt;
  bool _copied = false;
  Timer? _copiedFor;

  Future<void> _create(AppUser me, RelationshipRole role) async {
    setState(() {
      _creating = role;
      _error = null;
    });
    try {
      final CreatedInvitation created =
          await ref.read(relationshipRepositoryProvider).createInvitation(
                guardianUid: me.uid,
                role: role,
                guardianDisplayName: me.name,
                guardianEmail: me.email,
              );
      if (!mounted) return;
      setState(() {
        _created = created;
        _createdAt = (widget.now ?? DateTime.now)();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _creating = null;
        _error = 'Couldn\'t create the code. Check your connection and try again.';
      });
    }
  }

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: InvitationCode.format(code)));
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedFor?.cancel();
    _copiedFor = Timer(const Duration(seconds: 2), () => setState(() => _copied = false));
  }

  @override
  void dispose() {
    _copiedFor?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final CreatedInvitation? created = _created;
    if (created != null) return _createdView(created);

    final AppUser? me = ref.watch(currentAppUserProvider).value;
    final List<String> identity =
        <String?>[nonEmptyText(me?.name), nonEmptyText(me?.email)].whereType<String>().toList();

    return FamilyPage(
      title: 'Who are you adding?',
      intro: identity.isEmpty
          ? 'They\'ll see your name and email, then choose whether to connect.'
          : 'They\'ll see your name and email (${identity.join(', ')}), then choose whether to connect.',
      children: <Widget>[
        if (_error != null) ...<Widget>[
          FamilyNotice(message: _error!, isError: true),
          const SizedBox(height: AppSpacing.md),
        ],
        if (me == null) ...<Widget>[
          const FamilyNotice(message: 'Log in to invite someone.'),
          const SizedBox(height: AppSpacing.md),
        ],
        for (final RelationshipRole role in _roles)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: GuardianButton(
              label: relationshipRoleLabel(role),
              variant: GuardianButtonVariant.tonal,
              size: GuardianButtonSize.large,
              expanded: true,
              isLoading: _creating == role,
              onPressed: me == null || _creating != null ? null : () => _create(me, role),
            ),
          ),
      ],
    );
  }

  Widget _createdView(CreatedInvitation created) {
    // Followed live, so the person holding out the phone sees it work. Any
    // trouble loading it leaves the code in place.
    final GuardianRelationship? r =
        ref.watch(relationshipByIdProvider(created.relationshipId)).value;
    if (r != null && r.protectedPersonUid.isNotEmpty) return _answeredView(r);

    final TextTheme textTheme = context.textTheme;
    final DateTime expires = (_createdAt ?? DateTime.now()).add(InvitationCode.validity);
    final Size screen = MediaQuery.sizeOf(context);
    // Beside the QR code when the screen is short, so the QR code is whole.
    final bool beside = screen.height < 560 && screen.width >= 600;

    final double room = screen.height - MediaQuery.paddingOf(context).vertical - kToolbarHeight;
    final Widget qr = Center(
      child: ConstrainedBox(
        // Leads the page, as large as fits whole on the screen.
        constraints: BoxConstraints(maxWidth: (room - AppSpacing.md - AppSpacing.xl).clamp(180, 340)),
        child: WipeReveal(child: _QrPanel(code: created.code)),
      ),
    );
    final List<Widget> details = <Widget>[
      Text(
        'On their phone: Add family, then Scan a code. Or they can type it:',
        style: textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
      ),
      const SizedBox(height: AppSpacing.xs),
      // Read character by character; still selectable and copyable. Two lines
      // of whole groups, smaller rather than broken where there's no room.
      Semantics(
        label: 'Invitation code: ${InvitationCode.spokenForm(created.code)}',
        child: ExcludeSemantics(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: SelectableText(
              InvitationCode.format(created.code).replaceFirst('-', '-\n', 10),
              style: textTheme.titleLarge?.copyWith(fontFeatures: AppTypography.tabularFigures),
            ),
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      GuardianButton(
        label: 'Copy code',
        icon: const Icon(Icons.copy_rounded, size: 20),
        variant: GuardianButtonVariant.tonal,
        expanded: true,
        isSuccess: _copied,
        successLabel: 'Copied',
        onPressed: () => _copy(created.code),
      ),
      const SizedBox(height: AppSpacing.md),
      Text(
        'Works once, until ${DateFormat.yMMMd().format(expires)}, and is shown only here. Give it '
        'only to the person you mean.',
        style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
      ),
    ];

    return FamilyPage(
      // Its own scroll position: it opens with the QR code in view.
      key: const ValueKey<String>('created'),
      title: 'Let them scan this',
      header: beside
          ? Row(
              children: <Widget>[
                qr,
                const SizedBox(width: AppSpacing.xl),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: details),
                ),
              ],
            )
          : qr,
      // Quiet: the page moves on by itself, and leaving gives up the code.
      footer: GuardianButton(
        label: 'Close',
        variant: GuardianButtonVariant.text,
        expanded: true,
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      children: beside ? const <Widget>[] : details,
    );
  }

  /// The code has been used, so it no longer means anything: who has it now.
  Widget _answeredView(GuardianRelationship r) {
    final String? name = nonEmptyText(r.protectedPersonDisplayName);
    final bool connected = r.status == RelationshipStatus.accepted;
    final (String title, String detail) = switch (r.status) {
      RelationshipStatus.accepted => (
          'You\'re connected',
          '${name ?? 'They'} accepted. You\'ll see their location or battery only if they turn it on.',
        ),
      RelationshipStatus.rejected => ('They declined', 'Nothing was shared.'),
      _ => ('They have your code', 'Waiting for them to accept.'),
    };
    return FamilyPage(
      key: const ValueKey<String>('answered'),
      title: 'Add family',
      header: Semantics(
        liveRegion: true,
        child: PersonHeading(
          name: title,
          avatarName: name,
          details: <String>[detail],
          pulse: connected,
        ),
      ),
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (connected) ...<Widget>[
            GuardianButton(
              label: name == null ? 'Message' : 'Message $name',
              icon: const Icon(Icons.chat_bubble_rounded),
              size: GuardianButtonSize.large,
              expanded: true,
              onPressed: () => context.pushReplacementNamed(
                'conversation',
                pathParameters: <String, String>{'id': r.id},
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          GuardianButton(
            label: 'Done',
            variant: connected ? GuardianButtonVariant.text : GuardianButtonVariant.filled,
            size: connected ? GuardianButtonSize.regular : GuardianButtonSize.large,
            expanded: true,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
      children: const <Widget>[],
    );
  }
}

/// The code to scan: near-black on white with the four-module quiet zone the
/// QR standard asks for, so that any camera reads it off a dark screen.
class _QrPanel extends StatelessWidget {
  const _QrPanel({required this.code});

  final String code;

  // The payload's version 3 code is 29 modules wide.
  static const double _quietZone = 4 / (29 + 2 * 4);

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) => ClipRRect(
            borderRadius: AppBorderRadius.card,
            child: QrImageView(
              data: InvitationQr.encode(code),
              version: 3,
              errorCorrectionLevel: QrErrorCorrectLevel.M,
              size: box.maxWidth,
              padding: EdgeInsets.all(box.maxWidth * _quietZone),
              backgroundColor: Colors.white,
              eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: AppColors.background),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: AppColors.background,
              ),
              semanticsLabel: 'QR code of your invitation, for them to scan',
            ),
          ),
        ),
      );
}
