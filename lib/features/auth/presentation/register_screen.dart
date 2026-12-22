import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../models/auth_failure.dart';
import '../models/auth_registration_request.dart';
import '../providers/auth_providers.dart';
import 'widgets/widgets.dart';

class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AuthPage(
      title: 'Create your account',
      message: 'Register with your email address.',
      showBackToLogin: true,
      child: _RegisterForm(),
    );
  }
}

class _RegisterForm extends ConsumerStatefulWidget {
  const _RegisterForm();

  @override
  ConsumerState<_RegisterForm> createState() => _RegisterFormState();
}

class _RegisterFormState extends ConsumerState<_RegisterForm> {
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  late final FocusNode _emailFocusNode;
  late final FocusNode _passwordFocusNode;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
    _emailFocusNode = FocusNode();
    _passwordFocusNode = FocusNode();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isLoading = ref.watch(authControllerProvider).isLoading;

    // Fields in their existing order, then Register, then the way back.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GuardianTextField(
          controller: _nameController,
          labelText: 'Name',
          hintText: 'Your name',
          textInputAction: TextInputAction.next,
          prefixIcon: const Icon(Icons.person_rounded),
          onSubmitted: (_) => _emailFocusNode.requestFocus(),
        ),
        AppSpacing.md.vSpace,
        GuardianTextField(
          controller: _emailController,
          focusNode: _emailFocusNode,
          labelText: 'Email',
          hintText: 'name@guardian.app',
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          prefixIcon: const Icon(Icons.alternate_email_rounded),
          onSubmitted: (_) => _passwordFocusNode.requestFocus(),
        ),
        AppSpacing.md.vSpace,
        GuardianTextField(
          controller: _passwordController,
          focusNode: _passwordFocusNode,
          labelText: 'Password',
          hintText: 'Create a password',
          obscureText: _obscurePassword,
          prefixIcon: const Icon(Icons.lock_rounded),
          suffixIcon: PasswordVisibilityButton(
            obscured: _obscurePassword,
            onPressed: () =>
                setState(() => _obscurePassword = !_obscurePassword),
          ),
          onSubmitted: (_) => FocusScope.of(context).unfocus(),
        ),
        AppSpacing.xl.vSpace,
        LoginButton(
          label: 'Register',
          isLoading: isLoading,
          onPressed: isLoading
              ? null
              : () async {
                  FocusScope.of(context).unfocus();
                  // A new attempt replaces any message from the last one.
                  ScaffoldMessenger.of(context).clearSnackBars();

                  // register is guarded and never throws; its outcome is the
                  // controller's AsyncValue state.
                  await ref
                      .read(authControllerProvider.notifier)
                      .register(
                        AuthRegistrationRequest(
                          name: _nameController.text,
                          email: _emailController.text,
                          password: _passwordController.text,
                        ),
                      );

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

                  context.goNamed('user');
                },
        ),
        AppSpacing.xs.vSpace,
        const Center(child: BackToLoginLink()),
      ],
    );
  }
}
