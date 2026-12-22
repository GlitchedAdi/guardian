import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/features/auth/models/models.dart';
import 'package:guardian/features/auth/presentation/forgot_password_screen.dart';
import 'package:guardian/features/auth/presentation/register_screen.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/auth/repositories/auth_repository.dart';

/// Auth calls never finish, so a request stays "in flight".
class _HangingAuthRepository implements AuthRepository {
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
  @override
  Future<void> registerWithEmailAndPassword(AuthRegistrationRequest request) =>
      Completer<void>().future;
  @override
  Future<void> sendPasswordResetEmail(String email) => Completer<void>().future;
  @override
  Future<void> signInWithEmailAndPassword(AuthCredentials credentials) =>
      Completer<void>().future;
}

/// Same route names as AppRouter; Login is stubbed so no Firebase is needed.
GoRouter _router(String initialLocation) => GoRouter(
      initialLocation: initialLocation,
      routes: <RouteBase>[
        GoRoute(
          path: '/login',
          name: 'login',
          builder: (_, _) => const Scaffold(body: Text('LOGIN SCREEN')),
        ),
        GoRoute(
          path: '/register',
          name: 'register',
          builder: (_, _) => const RegisterScreen(),
        ),
        GoRoute(
          path: '/forgot-password',
          name: 'forgot-password',
          builder: (_, _) => const ForgotPasswordScreen(),
        ),
      ],
    );

Future<void> _pump(WidgetTester tester, String path, String title) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(_HangingAuthRepository()),
      ],
      child: MaterialApp.router(
        theme: AppTheme.dark(),
        routerConfig: _router(path),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text(title), findsWidgets);
}

final Finder _backButton = find.ancestor(
  of: find.byIcon(Icons.arrow_back_rounded),
  matching: find.byType(IconButton),
);

void main() {
  const Map<String, String> screens = <String, String>{
    // The page titles (the separate app-bar titles were removed in Phase 4).
    '/register': 'Create your account',
    '/forgot-password': 'Reset your password',
  };

  screens.forEach((String path, String title) {
    group('$title screen: Back to Login', () {
      testWidgets('tap back returns to Login', (tester) async {
        await _pump(tester, path, title);

        expect(find.byTooltip('Back to Login'), findsOneWidget);
        await tester.tap(_backButton);
        await tester.pumpAndSettle();
        expect(find.text('LOGIN SCREEN'), findsOneWidget);
      });

      testWidgets('keyboard: Tab then Enter returns to Login', (tester) async {
        await _pump(tester, path, title);

        // First Tab lands on the first focusable control: the back button.
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.text('LOGIN SCREEN'), findsOneWidget);
      });

      testWidgets('keyboard: Tab then Space returns to Login', (tester) async {
        await _pump(tester, path, title);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(find.text('LOGIN SCREEN'), findsOneWidget);
      });

      testWidgets('system back (Android) returns to Login instead of closing',
          (tester) async {
        await _pump(tester, path, title);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('LOGIN SCREEN'), findsOneWidget);
      });

      testWidgets('hit target is at least 48x48 on Android and Windows', (tester) async {
        await _pump(tester, path, title);

        for (final TargetPlatform platform in <TargetPlatform>[
          TargetPlatform.android,
          TargetPlatform.windows,
        ]) {
          debugDefaultTargetPlatformOverride = platform;
          await tester.pumpAndSettle();
          final Size size = tester.getSize(_backButton);
          expect(size.width, greaterThanOrEqualTo(48), reason: '$platform width');
          expect(size.height, greaterThanOrEqualTo(48), reason: '$platform height');
        }
        debugDefaultTargetPlatformOverride = null;
      });
    });
  });

  testWidgets('Register: back is inactive while registration is in flight',
      (tester) async {
    await _pump(tester, '/register', 'Create your account');

    await tester.enterText(find.byType(TextField).at(0), 'Riya');
    await tester.enterText(find.byType(TextField).at(1), 'riya@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'secret123');
    await tester.tap(find.text('Register'));
    await tester.pump();

    expect(tester.widget<IconButton>(_backButton).onPressed, isNull);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('LOGIN SCREEN'), findsNothing);
    expect(find.text('Create your account'), findsOneWidget);
  });
}
