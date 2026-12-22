import 'package:firebase_auth/firebase_auth.dart';

import '../models/app_user.dart';
import '../models/auth_credentials.dart';
import '../models/auth_failure.dart';
import '../models/auth_registration_request.dart';
import '../models/auth_role.dart';
import '../models/auth_route_target.dart';
import '../services/firebase_auth_service.dart';
import '../services/firestore_user_service.dart';
import 'auth_repository.dart';

class FirebaseAuthRepository implements AuthRepository {
  const FirebaseAuthRepository({
    required this.authService,
    required this.userService,
  });

  final FirebaseAuthService authService;
  final FirestoreUserService userService;

  @override
  Stream<User?> authStateChanges() {
    return authService.authStateChanges();
  }

  @override
  Future<AuthRouteTarget> resolveInitialRoute() async {
    final User? currentUser = authService.currentUser;

    if (currentUser == null) {
      return AuthRouteTarget.login;
    }

    final AuthRole role = await userService.resolveRole(currentUser.uid);
    return AuthRouteTargetX.fromRole(role);
  }

  @override
  Future<void> signInWithEmailAndPassword(AuthCredentials credentials) async {
    await authService.signInWithEmailAndPassword(credentials: credentials);
    final User? currentUser = authService.currentUser;

    if (currentUser == null) {
      throw const AuthFailure('Unable to complete sign in.');
    }

    final AppUser? profile = await userService.fetchUser(currentUser.uid);

    if (profile == null) {
      throw const AuthFailure('User profile not found.');
    }

    // Only isOnline changes on sign-in. Rewriting the whole profile would
    // also write role, uid and createdAt, which the security rules make
    // immutable (and would fail for older profiles missing those fields).
    await userService.updateOnlineStatus(uid: currentUser.uid, isOnline: true);
  }

  @override
  Future<void> registerWithEmailAndPassword(AuthRegistrationRequest request) async {
    final UserCredential credential = await authService.registerWithEmailAndPassword(
      request: request,
    );
    final User? currentUser = credential.user;

    if (currentUser == null) {
      throw const AuthFailure('Unable to create the account.');
    }

    final AppUser profile = AppUser(
      uid: currentUser.uid,
      name: request.name.trim(),
      email: request.email.trim(),
      role: AuthRole.user,
      createdAt: DateTime.now().toUtc(),
      isOnline: true,
    );

    await userService.upsertUser(user: profile);
  }

  @override
  Future<void> sendPasswordResetEmail(String email) {
    return authService.sendPasswordResetEmail(email);
  }

  /// How long sign-out waits to mark the profile offline. Offline, a
  /// Firestore write doesn't complete until it reaches the server, and
  /// signing out must never wait on it.
  static const Duration presenceTimeout = Duration(seconds: 3);

  @override
  Future<void> logout() async {
    final User? currentUser = authService.currentUser;

    if (currentUser != null) {
      try {
        await userService
            .updateOnlineStatus(uid: currentUser.uid, isOnline: false)
            .timeout(presenceTimeout);
      } catch (_) {
        // Best effort: presence never blocks signing out.
      }
    }

    await authService.signOut();
  }

  @override
  Future<AppUser?> getCurrentUserProfile() async {
    final User? currentUser = authService.currentUser;

    if (currentUser == null) {
      return null;
    }

    return userService.fetchUser(currentUser.uid);
  }

  @override
  Future<AuthRouteTarget> resolveRouteForCurrentUser() async {
    final AppUser? profile = await getCurrentUserProfile();

    if (profile == null) {
      throw const AuthFailure('User profile not found.');
    }

    return AuthRouteTargetX.fromRole(profile.role);
  }
}