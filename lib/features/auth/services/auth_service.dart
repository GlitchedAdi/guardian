import '../models/auth_credentials.dart';

abstract class AuthService {
  const AuthService();

  Future<void> signInWithEmailAndPassword(AuthCredentials credentials);
}

class FirebaseAuthService implements AuthService {
  const FirebaseAuthService();

  @override
  Future<void> signInWithEmailAndPassword(AuthCredentials credentials) async {
    throw UnimplementedError('Firebase authentication is not wired yet.');
  }
}