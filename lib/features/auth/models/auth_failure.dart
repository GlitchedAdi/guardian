import 'package:firebase_auth/firebase_auth.dart';

class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.code});

  final String message;
  final String? code;

  /// Fallback for failures Firebase does not describe.
  static const String genericMessage = 'Authentication failed. Please try again.';

  /// The message for a failed request kept in AuthController's AsyncValue
  /// state. The services already map Firebase errors to [AuthFailure];
  /// anything else gets [genericMessage].
  static String messageOf(Object error) =>
      error is AuthFailure ? error.message : genericMessage;

  @override
  String toString() => 'AuthFailure($code): $message';

  static AuthFailure fromFirebaseAuthException(FirebaseAuthException error) {
    return switch (error.code) {
      'invalid-email' => const AuthFailure('Enter a valid email address.', code: 'invalid-email'),
      'user-disabled' => const AuthFailure('This account has been disabled.', code: 'user-disabled'),
      'user-not-found' => const AuthFailure('No account found for that email.', code: 'user-not-found'),
      'wrong-password' => const AuthFailure('Incorrect password. Try again.', code: 'wrong-password'),
      'email-already-in-use' => const AuthFailure('An account already exists for that email.', code: 'email-already-in-use'),
      'weak-password' => const AuthFailure('Choose a stronger password.', code: 'weak-password'),
      'too-many-requests' => const AuthFailure('Too many attempts. Please try again later.', code: 'too-many-requests'),
      'network-request-failed' => const AuthFailure('Network error. Check your connection and retry.', code: 'network-request-failed'),
      'requires-recent-login' => const AuthFailure('Please sign in again to continue.', code: 'requires-recent-login'),
      _ => AuthFailure(error.message ?? genericMessage, code: error.code),
    };
  }

  static AuthFailure fromFirebaseException(FirebaseException error) {
    return switch (error.code) {
      'permission-denied' => const AuthFailure('You do not have permission to complete this action.', code: 'permission-denied'),
      'not-found' => const AuthFailure('User profile not found.', code: 'not-found'),
      'unavailable' => const AuthFailure('Service temporarily unavailable. Please try again.', code: 'unavailable'),
      'network-request-failed' => const AuthFailure('Network error. Check your connection and retry.', code: 'network-request-failed'),
      _ => AuthFailure(error.message ?? 'Unexpected data error. Please try again.', code: error.code),
    };
  }
}