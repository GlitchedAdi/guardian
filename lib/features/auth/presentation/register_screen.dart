import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../models/auth_failure.dart';
import '../models/auth_registration_request.dart';
import '../providers/auth_providers.dart';
import 'widgets/login_button.dart';

class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: const SafeArea(child: _RegisterForm()),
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

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: GuardianCard(
            padding: const EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('Create your account', style: context.textTheme.headlineSmall),
                AppSpacing.xs.vSpace,
                Text(
                  'Register with your email address. Admin access is assigned manually in Firestore.',
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: context.colors.onSurface.withValues(alpha: 0.72),
                  ),
                ),
                AppSpacing.xl.vSpace,
                GuardianTextField(
                  controller: _nameController,
                  labelText: 'Name',
                  hintText: 'Aditya',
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
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                    ),
                  ),
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                ),
                AppSpacing.lg.vSpace,
                LoginButton(
                  label: 'Register',
                  icon: const Icon(Icons.person_add_rounded, size: 18),
                  isLoading: isLoading,
                  onPressed: isLoading
                      ? null
                      : () async {
                          FocusScope.of(context).unfocus();
                          try {
                            await ref.read(authControllerProvider.notifier).register(
                                  AuthRegistrationRequest(
                                    name: _nameController.text,
                                    email: _emailController.text,
                                    password: _passwordController.text,
                                  ),
                                );

                            if (!context.mounted) {
                              return;
                            }

                            context.goNamed('user');
                          } on AuthFailure catch (error) {
                            if (!context.mounted) {
                              return;
                            }

                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(error.message)),
                            );
                          }
                        },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}