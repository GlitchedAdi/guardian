import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/router/router.dart';
import '../../../../../core/theme/theme.dart';
import '../../../../../core/widgets/widgets.dart';
import 'login_button.dart';

class LoginForm extends StatefulWidget {
  const LoginForm({super.key});

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  late final FocusNode _emailFocusNode;
  late final FocusNode _passwordFocusNode;
  bool _passwordObscured = true;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
    _emailFocusNode = FocusNode();
    _passwordFocusNode = FocusNode();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Sign in',
          style: context.textTheme.headlineSmall,
        ),
        AppSpacing.xs.vSpace,
        Text(
          'Access Guardian with your email and password.',
          style: context.textTheme.bodyMedium?.copyWith(
            color: context.colors.onSurface.withValues(alpha: 0.72),
          ),
        ),
        AppSpacing.xl.vSpace,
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
          hintText: 'Enter your password',
          textInputAction: TextInputAction.done,
          obscureText: _passwordObscured,
          prefixIcon: const Icon(Icons.lock_rounded),
          suffixIcon: IconButton(
            tooltip: _passwordObscured ? 'Show password' : 'Hide password',
            onPressed: () {
              setState(() {
                _passwordObscured = !_passwordObscured;
              });
            },
            icon: Icon(
              _passwordObscured
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded,
            ),
          ),
          onSubmitted: (_) => FocusScope.of(context).unfocus(),
        ),
        AppSpacing.lg.vSpace,
        LoginButton(
          label: 'Login',
          icon: const Icon(Icons.login_rounded, size: 18),
          onPressed: () => FocusScope.of(context).unfocus(),
        ),
        AppSpacing.sm.vSpace,
        SizedBox(
          width: double.infinity,
          child: TextButton(
            onPressed: () => context.goNamed('user'),
            child: const Text('Continue as User'),
          ),
        ),
      ],
    );
  }
}