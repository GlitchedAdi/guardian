import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../models/auth_failure.dart';
import '../providers/auth_providers.dart';
import 'widgets/widgets.dart';

class ForgotPasswordScreen extends StatelessWidget {
  const ForgotPasswordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AuthPage(
      title: 'Reset your password',
      message: 'We will send a password reset link to your email address.',
      showBackToLogin: true,
      child: _ForgotPasswordForm(),
    );
  }
}

class _ForgotPasswordForm extends ConsumerStatefulWidget {
  const _ForgotPasswordForm();

  @override
  ConsumerState<_ForgotPasswordForm> createState() =>
      _ForgotPasswordFormState();
}

class _ForgotPasswordFormState extends ConsumerState<_ForgotPasswordForm> {
  late final TextEditingController _emailController;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isLoading = ref.watch(authControllerProvider).isLoading;

    // Email, then the reset action, then the way back.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GuardianTextField(
          controller: _emailController,
          labelText: 'Email',
          hintText: 'name@guardian.app',
          keyboardType: TextInputType.emailAddress,
          prefixIcon: const Icon(Icons.alternate_email_rounded),
        ),
        AppSpacing.xl.vSpace,
        LoginButton(
          label: 'Send reset link',
          isLoading: isLoading,
          onPressed: isLoading
              ? null
              : () async {
                  FocusScope.of(context).unfocus();
                  // A new attempt replaces any message from the last one.
                  ScaffoldMessenger.of(context).clearSnackBars();

                  // sendPasswordResetEmail is guarded and never throws; its
                  // outcome is the controller's AsyncValue state.
                  await ref
                      .read(authControllerProvider.notifier)
                      .sendPasswordResetEmail(_emailController.text);

                  if (!context.mounted) {
                    return;
                  }

                  final AsyncValue<void> result = ref.read(authControllerProvider);
                  if (result.hasError) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(AuthFailure.messageOf(result.error!))),
                    );
                    return;
                  }

                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Password reset email sent.'),
                    ),
                  );
                },
        ),
        AppSpacing.xs.vSpace,
        const Center(child: BackToLoginLink()),
      ],
    );
  }
}
