import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/theme/theme.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../models/auth_credentials.dart';
import '../../models/auth_failure.dart';
import '../../models/auth_route_target.dart';
import '../../providers/auth_providers.dart';
import '../../../family/providers/family_providers.dart';
import 'login_button.dart';
import 'password_visibility_button.dart';

class LoginForm extends ConsumerStatefulWidget {
  const LoginForm({super.key});

  @override
  ConsumerState<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends ConsumerState<LoginForm> {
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
    final bool isLoading = ref.watch(authControllerProvider).isLoading;

    // Fields, then Login, then password recovery, then the way to register.
    // The page title and intro come from AuthPage (see LoginScreen).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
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
          suffixIcon: PasswordVisibilityButton(
            obscured: _passwordObscured,
            onPressed: () {
              setState(() {
                _passwordObscured = !_passwordObscured;
              });
            },
          ),
          onSubmitted: (_) => FocusScope.of(context).unfocus(),
        ),
        AppSpacing.xl.vSpace,
        LoginButton(
          label: 'Login',
          isLoading: isLoading,
          onPressed: isLoading
              ? null
              : () async {
                  FocusScope.of(context).unfocus();
                  // A new attempt replaces any message from the last one.
                  ScaffoldMessenger.of(context).clearSnackBars();

                  // signIn is guarded and never throws; its outcome is the
                  // controller's AsyncValue state.
                  await ref.read(authControllerProvider.notifier).signIn(
                        AuthCredentials(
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

                  // Where to go is resolved, never assumed. If that can't
                  // finish promptly, the start screen shows it (with Try
                  // again and Sign out) rather than guessing a home.
                  final ProviderSubscription<Future<AuthRouteTarget>> route =
                      ref.listenManual(initialAppRouteProvider.future, (_, _) {});
                  final AuthRouteTarget routeTarget;
                  try {
                    routeTarget = await route.read().timeout(routeResolutionSlowAfter);
                  } catch (_) {
                    if (context.mounted) context.goNamed('splash');
                    return;
                  } finally {
                    route.close();
                  }
                  if (!context.mounted) {
                    return;
                  }

                  context.goNamed(routeTarget.routeName);
                },
        ),
        AppSpacing.xs.vSpace,
        Center(
          child: TextButton(
            style: TextButton.styleFrom(visualDensity: VisualDensity.standard),
            onPressed: isLoading
                ? null
                : () => context.goNamed('forgot-password'),
            child: const Text('Forgot password?'),
          ),
        ),
        AppSpacing.xl.vSpace,
        OutlinedButton(
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.standard),
          onPressed: isLoading
              ? null
              : () => context.goNamed('register'),
          child: const Text('Create account', textAlign: TextAlign.center),
        ),
      ],
    );
  }
}
