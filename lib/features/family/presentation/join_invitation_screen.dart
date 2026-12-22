import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/models/app_user.dart';
import '../../auth/providers/auth_providers.dart';
import '../services/code_scanner.dart';
import 'family_page.dart';
import 'invitation_redeem.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Type an invitation code (the person being invited). The fallback to
// scanning, and the only way on devices that can't scan. Nothing is shared
// until they accept on the next screen.
// ─────────────────────────────────────────────────────────────────────────────
class JoinInvitationScreen extends ConsumerStatefulWidget {
  const JoinInvitationScreen({super.key});

  @override
  ConsumerState<JoinInvitationScreen> createState() => _JoinInvitationScreenState();
}

class _JoinInvitationScreenState extends ConsumerState<JoinInvitationScreen> {
  final TextEditingController _code = TextEditingController();
  bool _checking = false;
  RedeemOutcome? _problem;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _problem = null;
    });
    final RedeemOutcome outcome = await redeemInvitationCode(ref, _code.text);
    if (!mounted) return;
    final String? id = outcome.relationshipId;
    setState(() {
      _checking = false;
      _problem = id == null ? outcome : null;
    });
    if (id != null) {
      context.pushReplacementNamed('family-invitation', pathParameters: <String, String>{'id': id});
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppUser? me = ref.watch(currentAppUserProvider).value;
    final RedeemOutcome? problem = _problem;

    return FamilyPage(
      title: 'Enter the code',
      intro: 'You\'ll see who invited you before you decide. Nothing is shared unless you accept.',
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          GuardianButton(
            label: 'Continue',
            size: GuardianButtonSize.large,
            expanded: true,
            isLoading: _checking,
            onPressed: me == null || _checking ? null : _submit,
          ),
          if (ref.watch(codeScannerProvider).isSupported) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            GuardianButton(
              label: 'Scan the code instead',
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
              variant: GuardianButtonVariant.text,
              onPressed: _checking ? null : () => context.pushReplacementNamed('family-scan'),
            ),
          ],
        ],
      ),
      children: <Widget>[
        TextField(
          controller: _code,
          enabled: me != null && !_checking,
          // A code is not a word: nothing to correct, or for a keyboard to learn.
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.go,
          onSubmitted: me == null ? null : (_) => _submit(),
          style: context.textTheme.titleLarge?.copyWith(fontFeatures: AppTypography.tabularFigures),
          decoration: const InputDecoration(
            labelText: 'Invitation code',
            hintText: 'XXXX-XXXX-XXXX-XXXX-XXXX',
            helperText: '20 letters and numbers. Dashes don\'t matter.',
            helperMaxLines: 3,
          ),
        ),
        if (problem != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          FamilyNotice(message: problem.message!, isError: !problem.informational),
          if (problem.existing != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            ExistingInvitationAction(existing: problem.existing!),
          ],
        ],
        if (me == null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          const FamilyNotice(message: InvitationMessages.signedOut),
        ],
      ],
    );
  }
}
