import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/models/app_user.dart';
import '../../auth/providers/auth_providers.dart';
import '../models/family_invitation.dart';
import '../models/relationship_role.dart';
import '../providers/family_providers.dart';
import '../services/invitation_code.dart';
import 'family_page.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Add family member (guardian). Creates a pending, one-time code invitation
// that carries only the guardian's own name and email. Guardian doesn't send
// anything: the code is shown once to copy and share, and that is all the app
// claims. Whoever redeems the code first can respond to it, so the guardian
// is told to share it only with the person they mean.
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

  RelationshipRole _role = RelationshipRole.other;
  bool _creating = false;
  String? _error;
  CreatedInvitation? _created;
  DateTime? _createdAt;
  bool _copied = false;

  Future<void> _create(AppUser me) async {
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final CreatedInvitation created =
          await ref.read(relationshipRepositoryProvider).createInvitation(
                guardianUid: me.uid,
                role: _role,
                guardianDisplayName: me.name,
                guardianEmail: me.email,
              );
      if (!mounted) return;
      setState(() {
        _created = created;
        _createdAt = (widget.now ?? DateTime.now)();
        _creating = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = 'Couldn\'t create the invitation. Check your connection and try again.';
      });
    }
  }

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: InvitationCode.format(code)));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final CreatedInvitation? created = _created;
    if (created != null) return _createdView(created);

    final AppUser? me = ref.watch(currentAppUserProvider).value;
    final textTheme = context.textTheme;
    final String? name = _nonEmpty(me?.name);
    final String? email = _nonEmpty(me?.email);

    return FamilyPage(
      title: 'Add family member',
      intro: 'Create a one-time code for the person you want to protect. They '
          'enter it in Guardian, see who invited them, and choose whether to '
          'connect.',
      children: <Widget>[
        const SectionHeader(title: 'They are your'),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: <Widget>[
            for (final RelationshipRole role in _roles)
              ChoiceChip(
                label: Text(relationshipRoleLabel(role)),
                selected: _role == role,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: _creating ? null : (_) => setState(() => _role = role),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        const SectionHeader(title: 'What they\'ll see'),
        const SizedBox(height: AppSpacing.sm),
        Text(
          name == null && email == null
              ? 'Your name and email from your profile, so they know who is inviting them.'
              : 'So they know who is inviting them: '
                  '${<String?>[name, email].whereType<String>().join(', ')}.',
          style: textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.md),
        const FamilyNotice(
          message: 'Anyone with the code can use it, so share it only with the '
              'person you mean to invite. It works once and expires after 7 days.',
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          FamilyNotice(message: _error!, isError: true),
        ],
        const SizedBox(height: AppSpacing.xl),
        GuardianButton(
          label: 'Create invitation',
          expanded: true,
          icon: busyIndicator(_creating),
          onPressed: me == null || _creating ? null : () => _create(me),
        ),
        if (me == null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          const FamilyNotice(message: 'Log in to invite someone.'),
        ],
      ],
    );
  }

  Widget _createdView(CreatedInvitation created) {
    final textTheme = context.textTheme;
    final DateTime expires = (_createdAt ?? DateTime.now()).add(InvitationCode.validity);
    final String formatted = InvitationCode.format(created.code);

    return FamilyPage(
      title: 'Invitation created',
      intro: 'Share this code with the person you\'re inviting. Guardian '
          'doesn\'t send it for you: share it yourself, by message or in person.',
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppBorderRadius.card,
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Invitation code',
                style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: AppSpacing.xs),
              // Read character by character; still selectable and copyable.
              Semantics(
                label: 'Invitation code: ${InvitationCode.spokenForm(created.code)}',
                child: ExcludeSemantics(
                  child: SelectableText(
                    formatted,
                    style: textTheme.headlineSmall?.copyWith(
                      fontFeatures: AppTypography.tabularFigures,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Works once · Expires ${DateFormat.yMMMd().format(expires)}',
                style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        GuardianButton(
          label: 'Copy code',
          icon: const Icon(Icons.copy_rounded, size: 18),
          variant: GuardianButtonVariant.outlined,
          expanded: true,
          onPressed: () => _copy(created.code),
        ),
        if (_copied) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          const FamilyNotice(icon: Icons.check_rounded, message: 'Copied to the clipboard.'),
        ],
        const SizedBox(height: AppSpacing.md),
        Text(
          'This code is shown only now. If it gets lost, cancel the invitation '
          'on Home and create a new one.',
          style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xl),
        GuardianButton(
          label: 'Done',
          expanded: true,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }

  static String? _nonEmpty(String? s) {
    final String? t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }
}
