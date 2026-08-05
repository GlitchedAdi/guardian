import 'package:firebase_auth/firebase_auth.dart';

import '../models/app_user.dart';
import '../models/auth_credentials.dart';
import '../models/auth_registration_request.dart';
import '../models/auth_route_target.dart';

abstract class AuthRepository {
  Stream<User?> authStateChanges();

  Future<AuthRouteTarget> resolveInitialRoute();

  Future<void> signInWithEmailAndPassword(AuthCredentials credentials);

  Future<void> registerWithEmailAndPassword(AuthRegistrationRequest request);

  Future<void> sendPasswordResetEmail(String email);

  Future<void> logout();

  Future<AppUser?> getCurrentUserProfile();

  Future<AuthRouteTarget> resolveRouteForCurrentUser();
}