import 'package:firebase_auth/firebase_auth.dart';

import '../models/auth_credentials.dart';
import '../models/auth_failure.dart';
import '../models/auth_registration_request.dart';

class FirebaseAuthService {
  const FirebaseAuthService(this._firebaseAuth);

  final FirebaseAuth _firebaseAuth;

  User? get currentUser => _firebaseAuth.currentUser;

  Stream<User?> authStateChanges() => _firebaseAuth.authStateChanges();

  Future<UserCredential> signInWithEmailAndPassword({
    required AuthCredentials credentials,
  }) async {
    try {
      return await _firebaseAuth.signInWithEmailAndPassword(
        email: credentials.email.trim(),
        password: credentials.password,
      );
    } on FirebaseAuthException catch (error) {
      throw AuthFailure.fromFirebaseAuthException(error);
    }
  }

  Future<UserCredential> registerWithEmailAndPassword({
    required AuthRegistrationRequest request,
  }) async {
    try {
      return await _firebaseAuth.createUserWithEmailAndPassword(
        email: request.email.trim(),
        password: request.password,
      );
    } on FirebaseAuthException catch (error) {
      throw AuthFailure.fromFirebaseAuthException(error);
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _firebaseAuth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (error) {
      throw AuthFailure.fromFirebaseAuthException(error);
    }
  }

  Future<void> signOut() async {
    try {
      await _firebaseAuth.signOut();
    } on FirebaseAuthException catch (error) {
      throw AuthFailure.fromFirebaseAuthException(error);
    }
  }
}