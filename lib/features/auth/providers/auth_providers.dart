import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/auth_credentials.dart';
import '../models/auth_registration_request.dart';
import '../repositories/auth_repository.dart';
import '../repositories/firebase_auth_repository.dart';
import '../services/firebase_auth_service.dart';
import '../services/firestore_user_service.dart';

final firebaseAuthProvider = Provider<FirebaseAuth>((ref) => FirebaseAuth.instance);

final firestoreProvider = Provider<FirebaseFirestore>((ref) => FirebaseFirestore.instance);

final firebaseAuthServiceProvider = Provider<FirebaseAuthService>((ref) {
	return FirebaseAuthService(ref.watch(firebaseAuthProvider));
});

final firestoreUserServiceProvider = Provider<FirestoreUserService>((ref) {
	return FirestoreUserService(ref.watch(firestoreProvider));
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
	return FirebaseAuthRepository(
		authService: ref.watch(firebaseAuthServiceProvider),
		userService: ref.watch(firestoreUserServiceProvider),
	);
});

final authStateChangesProvider = StreamProvider<User?>((ref) {
	return ref.watch(authRepositoryProvider).authStateChanges();
});

final authListenerEnabledProvider =
		NotifierProvider<AuthListenerEnabledNotifier, bool>(
	AuthListenerEnabledNotifier.new,
);

final initialAuthRouteProvider = FutureProvider.autoDispose((ref) {
	return ref.watch(authRepositoryProvider).resolveInitialRoute();
});

final authControllerProvider =
		AsyncNotifierProvider<AuthController, void>(AuthController.new);

class AuthListenerEnabledNotifier extends Notifier<bool> {
	@override
	bool build() => false;

	void enable() => state = true;
}

class AuthController extends AsyncNotifier<void> {
	@override
	Future<void> build() async {}

	AuthRepository get _repository => ref.read(authRepositoryProvider);

	Future<void> signIn(AuthCredentials credentials) async {
		state = const AsyncLoading<void>();
		state = await AsyncValue.guard(() async {
			await _repository.signInWithEmailAndPassword(credentials);
		});
	}

	Future<void> register(AuthRegistrationRequest request) async {
		state = const AsyncLoading<void>();
		state = await AsyncValue.guard(() async {
			await _repository.registerWithEmailAndPassword(request);
		});
	}

	Future<void> sendPasswordResetEmail(String email) async {
		state = const AsyncLoading<void>();
		state = await AsyncValue.guard(() async {
			await _repository.sendPasswordResetEmail(email);
		});
	}

	Future<void> logout() async {
		state = const AsyncLoading<void>();
		state = await AsyncValue.guard(() async {
			await _repository.logout();
		});
	}
}