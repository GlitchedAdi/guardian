import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:guardian/main.dart';
import 'package:guardian/features/auth/models/models.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/auth/repositories/auth_repository.dart';

class _FakeAuthRepository implements AuthRepository {
  @override
  Stream<User?> authStateChanges() => Stream<User?>.value(null);

  @override
  Future<AppUser?> getCurrentUserProfile() async => null;

  @override
  Future<void> logout() async {}

  @override
  Future<AuthRouteTarget> resolveInitialRoute() async => AuthRouteTarget.login;

  @override
  Future<AuthRouteTarget> resolveRouteForCurrentUser() async => AuthRouteTarget.login;

  @override
  Future<void> registerWithEmailAndPassword(AuthRegistrationRequest request) async {}

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signInWithEmailAndPassword(AuthCredentials credentials) async {}
}

void main() {
  testWidgets('shows login screen after splash', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
        ],
        child: const GuardianApp(),
      ),
    );
    await tester.pump();

    expect(find.text('Guardian'), findsWidgets);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Continue as User'), findsOneWidget);
  });
}
