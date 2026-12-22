import 'dart:async';
import 'dart:collection';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/features/auth/models/models.dart';
import 'package:guardian/features/auth/presentation/forgot_password_screen.dart';
import 'package:guardian/features/auth/presentation/login_screen.dart';
import 'package:guardian/features/auth/presentation/register_screen.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/auth/repositories/auth_repository.dart';
import 'package:guardian/features/family/providers/family_providers.dart';

// These tests use the REAL AuthController: only the repository underneath is
// scripted, so success and failure arrive through AsyncValue.guard exactly as
// they do with Firebase.

/// Outcome of one scripted repository call.
sealed class _Outcome {
  const _Outcome();
}

class _Ok extends _Outcome {
  const _Ok();
}

class _Fail extends _Outcome {
  const _Fail(this.error);
  final Object error;
}

class _Pending extends _Outcome {
  _Pending();
  final Completer<void> completer = Completer<void>();
}

class _ScriptedAuthRepository implements AuthRepository {
  final Queue<_Outcome> signIn = Queue<_Outcome>();
  final Queue<_Outcome> register = Queue<_Outcome>();
  final Queue<_Outcome> reset = Queue<_Outcome>();

  Future<void> _next(Queue<_Outcome> script) async {
    switch (script.removeFirst()) {
      case _Ok():
        return;
      case _Fail(:final Object error):
        throw error;
      case final _Pending pending:
        return pending.completer.future;
    }
  }

  @override
  Future<void> signInWithEmailAndPassword(AuthCredentials credentials) => _next(signIn);
  @override
  Future<void> registerWithEmailAndPassword(AuthRegistrationRequest request) =>
      _next(register);
  @override
  Future<void> sendPasswordResetEmail(String email) => _next(reset);

  @override
  Stream<User?> authStateChanges() => const Stream<User?>.empty();
  @override
  Future<AppUser?> getCurrentUserProfile() async => null;
  @override
  Future<void> logout() async {}
  @override
  Future<AuthRouteTarget> resolveInitialRoute() async => AuthRouteTarget.login;
  @override
  Future<AuthRouteTarget> resolveRouteForCurrentUser() async => AuthRouteTarget.login;
}

const String _sent = 'Password reset email sent.';
const AuthFailure _wrongPassword = AuthFailure('Incorrect password. Try again.');
const AuthFailure _emailInUse = AuthFailure('An account already exists for that email.');
const AuthFailure _noAccount = AuthFailure('No account found for that email.');

/// Pumps the real auth screens. After a successful login the existing code
/// goes to whatever initialAppRouteProvider resolves; here that is the
/// protected-person route, so it can't be confused with Register's 'user'.
Future<_ScriptedAuthRepository> _pump(
  WidgetTester tester,
  String path, {
  void Function()? onRouteLookup,
}) async {
  final _ScriptedAuthRepository repo = _ScriptedAuthRepository();
  final GoRouter router = GoRouter(
    initialLocation: path,
    routes: <RouteBase>[
      GoRoute(path: '/login', name: 'login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', name: 'register', builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: '/forgot-password',
        name: 'forgot-password',
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(path: '/user', name: 'user', builder: (_, _) => const Text('USER HOME')),
      GoRoute(
        path: '/protected',
        name: 'protected',
        builder: (_, _) => const Text('PROTECTED HOME'),
      ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(repo),
        initialAppRouteProvider.overrideWith((ref) async {
          onRouteLookup?.call();
          return AuthRouteTarget.protectedPerson;
        }),
      ],
      child: MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

Finder _button(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((Widget w) => w is ButtonStyleButton),
    );

Finder _snack(String message) =>
    find.descendant(of: find.byType(SnackBar), matching: find.text(message));

bool _enabled(WidgetTester tester, String label) =>
    tester.widget<ButtonStyleButton>(_button(label)).onPressed != null;

Future<void> _submit(WidgetTester tester, String action) async {
  await tester.tap(_button(action));
  await tester.pumpAndSettle();
}

void main() {
  group('Login', () {
    testWidgets('success navigates to the resolved route, exactly as before',
        (tester) async {
      int lookups = 0;
      final repo = await _pump(tester, '/login', onRouteLookup: () => lookups++);
      repo.signIn.add(const _Ok());

      await _submit(tester, 'Login');

      expect(lookups, 1);
      expect(find.text('PROTECTED HOME'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('failure stays on Login, shows the existing message once and '
        'never navigates', (tester) async {
      int lookups = 0;
      final repo = await _pump(tester, '/login', onRouteLookup: () => lookups++);
      repo.signIn.add(const _Fail(_wrongPassword));

      await _submit(tester, 'Login');

      expect(find.text('Log in'), findsOneWidget);
      expect(_snack(_wrongPassword.message), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(lookups, 0, reason: 'the next route is not even looked up');
      expect(find.text('PROTECTED HOME'), findsNothing);
      expect(find.text('USER HOME'), findsNothing);
      expect(_enabled(tester, 'Login'), isTrue);
    });

    testWidgets('a non-AuthFailure error shows the existing generic message',
        (tester) async {
      final repo = await _pump(tester, '/login');
      repo.signIn.add(_Fail(StateError('socket closed')));

      await _submit(tester, 'Login');

      expect(_snack(AuthFailure.genericMessage), findsOneWidget);
      expect(find.text('Log in'), findsOneWidget);
    });

    testWidgets('failure, then success: the old error is gone and login proceeds',
        (tester) async {
      final repo = await _pump(tester, '/login');
      repo.signIn
        ..add(const _Fail(_wrongPassword))
        ..add(const _Ok());

      await _submit(tester, 'Login');
      expect(_snack(_wrongPassword.message), findsOneWidget);

      await _submit(tester, 'Login');
      expect(find.text(_wrongPassword.message), findsNothing);
      expect(find.text('PROTECTED HOME'), findsOneWidget);
    });
  });

  group('Register', () {
    testWidgets('success navigates to the user route, exactly as before', (tester) async {
      final repo = await _pump(tester, '/register');
      repo.register.add(const _Ok());

      await _submit(tester, 'Register');

      expect(find.text('USER HOME'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('failure stays on Register, shows the existing message and never '
        'navigates', (tester) async {
      final repo = await _pump(tester, '/register');
      repo.register.add(const _Fail(_emailInUse));

      await _submit(tester, 'Register');

      expect(find.text('Create your account'), findsOneWidget);
      expect(_snack(_emailInUse.message), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('USER HOME'), findsNothing);
      expect(_enabled(tester, 'Register'), isTrue);
    });

    testWidgets('failure, then success: the old error is gone and registration '
        'proceeds', (tester) async {
      final repo = await _pump(tester, '/register');
      repo.register
        ..add(const _Fail(_emailInUse))
        ..add(const _Ok());

      await _submit(tester, 'Register');
      expect(_snack(_emailInUse.message), findsOneWidget);

      await _submit(tester, 'Register');
      expect(find.text(_emailInUse.message), findsNothing);
      expect(find.text('USER HOME'), findsOneWidget);
    });
  });

  group('Forgot password', () {
    testWidgets('success shows the existing sent message', (tester) async {
      final repo = await _pump(tester, '/forgot-password');
      repo.reset.add(const _Ok());

      await _submit(tester, 'Send reset link');

      expect(_snack(_sent), findsOneWidget);
      expect(find.text('Reset your password'), findsOneWidget);
    });

    testWidgets('failure never shows the sent message; shows the existing error '
        'and stays', (tester) async {
      final repo = await _pump(tester, '/forgot-password');
      repo.reset.add(const _Fail(_noAccount));

      await _submit(tester, 'Send reset link');

      expect(find.text(_sent), findsNothing);
      expect(_snack(_noAccount.message), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Reset your password'), findsOneWidget);
    });

    testWidgets('failure, then success: only the sent message remains', (tester) async {
      final repo = await _pump(tester, '/forgot-password');
      repo.reset
        ..add(const _Fail(_noAccount))
        ..add(const _Ok());

      await _submit(tester, 'Send reset link');
      expect(_snack(_noAccount.message), findsOneWidget);

      await _submit(tester, 'Send reset link');
      expect(find.text(_noAccount.message), findsNothing);
      expect(_snack(_sent), findsOneWidget);
    });

    testWidgets('success, then failure: the earlier success is not retained or '
        'shown', (tester) async {
      final repo = await _pump(tester, '/forgot-password');
      repo.reset
        ..add(const _Ok())
        ..add(const _Fail(_noAccount));

      await _submit(tester, 'Send reset link');
      expect(_snack(_sent), findsOneWidget);

      await _submit(tester, 'Send reset link');
      expect(find.text(_sent), findsNothing);
      expect(_snack(_noAccount.message), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('a new attempt clears the previous message while it runs',
        (tester) async {
      final repo = await _pump(tester, '/forgot-password');
      final _Pending second = _Pending();
      repo.reset
        ..add(const _Fail(_noAccount))
        ..add(second);

      await _submit(tester, 'Send reset link');
      expect(_snack(_noAccount.message), findsOneWidget);

      // In flight: the spinner never settles, so pump past the snack bar's exit.
      await tester.tap(_button('Send reset link'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(SnackBar), findsNothing, reason: 'nothing stale while loading');

      second.completer.complete();
      await tester.pumpAndSettle();
      expect(_snack(_sent), findsOneWidget);
    });
  });

  group('Loading', () {
    for (final (String path, String action, List<String> others) in <(String, String, List<String>)>[
      ('/login', 'Login', <String>['Forgot password?', 'Create account']),
      ('/register', 'Register', <String>['Back to Login']),
      ('/forgot-password', 'Send reset link', <String>['Back to Login']),
    ]) {
      testWidgets('$path: actions are inactive while the request runs, and active '
          'again after it fails', (tester) async {
        final repo = await _pump(tester, path);
        final _Pending pending = _Pending();
        repo.signIn.add(pending);
        repo.register.add(pending);
        repo.reset.add(pending);

        await tester.tap(_button(action));
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        for (final String label in <String>[action, ...others]) {
          expect(_enabled(tester, label), isFalse, reason: '$label while loading');
        }

        pending.completer.completeError(_wrongPassword);
        await tester.pumpAndSettle();

        expect(find.byType(CircularProgressIndicator), findsNothing);
        for (final String label in <String>[action, ...others]) {
          expect(_enabled(tester, label), isTrue, reason: '$label after failure');
        }
        expect(_snack(_wrongPassword.message), findsOneWidget);
      });
    }
  });
}
