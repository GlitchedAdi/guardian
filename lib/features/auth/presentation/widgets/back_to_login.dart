import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/auth_providers.dart';

// Register and Forgot password are opened from Login with goNamed, which
// replaces the page stack, so there is nothing to pop. These widgets return to
// the existing login route explicitly. Both are inactive while an auth request
// is in flight (like the links on the Login form), so a request can't finish
// after the user has left its screen.

void _backToLogin(BuildContext context) => context.goNamed('login');

/// AppBar leading "Back to Login" arrow. 48dp on every platform.
class BackToLoginButton extends ConsumerWidget {
  const BackToLoginButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool busy = ref.watch(authControllerProvider).isLoading;

    return IconButton(
      tooltip: 'Back to Login',
      // 48dp on every platform (desktop otherwise compacts to 40).
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        visualDensity: VisualDensity.standard,
      ),
      onPressed: busy ? null : () => _backToLogin(context),
      icon: const Icon(Icons.arrow_back_rounded),
    );
  }
}

/// The same path as a text link, placed after the form's primary action.
class BackToLoginLink extends ConsumerWidget {
  const BackToLoginLink({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool busy = ref.watch(authControllerProvider).isLoading;

    return TextButton(
      style: TextButton.styleFrom(visualDensity: VisualDensity.standard),
      onPressed: busy ? null : () => _backToLogin(context),
      child: const Text('Back to Login'),
    );
  }
}

/// Makes Android system back return to Login instead of closing the app.
class BackToLoginScope extends ConsumerWidget {
  const BackToLoginScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop || ref.read(authControllerProvider).isLoading) return;
        _backToLogin(context);
      },
      child: child,
    );
  }
}
