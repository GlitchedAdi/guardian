import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/providers/auth_providers.dart';

/// Whether this build may tell people they'll be notified. Off unless built
/// with `--dart-define=GUARDIAN_PUSH=true`, which is only correct once the
/// functions/ folder is deployed: without it nothing sends notifications, and
/// an alert screen must never promise one.
const bool pushEnabled = bool.fromEnvironment('GUARDIAN_PUSH');

enum PushState {
  /// This build or device can't receive notifications.
  unavailable,
  off,

  /// The system won't ask again: only device settings can allow them.
  blocked,
  on,
}

/// This device's registration for notifications: users/{uid}/devices/{id},
/// readable only by its owner and the server.
///
/// A token names a device, not a person, so it must never outlive the person
/// it was registered for. It is reset once nobody is signed in, and again
/// before registering someone it isn't known to belong to (the reset needs
/// the network, so it may have failed at sign-out). The server forgets
/// devices whose token is gone.
class PushRegistration {
  PushRegistration(this._firestore, this._messaging);

  final FirebaseFirestore _firestore;
  final FirebaseMessaging Function() _messaging;

  /// The token this run registered, and for whom.
  (String, String)? _registered;

  DocumentReference<Map<String, dynamic>> _device(String uid, String token) => _firestore
      .collection('users')
      .doc(uid)
      .collection('devices')
      .doc(sha256.convert(utf8.encode(token)).toString());

  /// Asks for permission (the system asks only once) and registers.
  Future<PushState> enable(String uid) async {
    final NotificationSettings settings = await _messaging().requestPermission();
    return settings.authorizationStatus == AuthorizationStatus.authorized ? _register(uid) : PushState.blocked;
  }

  /// Registers without asking, when permission was already given.
  Future<PushState> refresh(String uid) async {
    final NotificationSettings settings = await _messaging().getNotificationSettings();
    return settings.authorizationStatus == AuthorizationStatus.authorized ? _register(uid) : PushState.off;
  }

  Future<PushState> _register(String uid) async {
    String? token = await _messaging().getToken();
    if (token == null) return PushState.unavailable;
    if (_registered != (uid, token) && !(await _device(uid, token).get()).exists) {
      await reset();
      token = await _messaging().getToken();
      if (token == null) return PushState.unavailable;
    }
    // Before the write: resetting announces the new token, which registers
    // again, and must then recognise it.
    _registered = (uid, token);
    await _device(uid, token).set(<String, dynamic>{
      'token': token,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return PushState.on;
  }

  /// Nothing sent to this device's current token arrives any more.
  Future<void> reset() async {
    await _messaging().deleteToken();
    _registered = null;
  }
}

final pushRegistrationProvider = Provider<PushRegistration>((ref) {
  return PushRegistration(ref.watch(firestoreProvider), () => FirebaseMessaging.instance);
});

/// Notification state on this device. Kept alive by GuardianApp, so it
/// follows signing in and out from anywhere.
final pushStateProvider = AsyncNotifierProvider<PushController, PushState>(PushController.new);

class PushController extends AsyncNotifier<PushState> {
  static const Duration _retryAfter = Duration(seconds: 30);

  @override
  Future<PushState> build() async {
    if (!pushEnabled) return PushState.unavailable;
    final PushRegistration registration = ref.watch(pushRegistrationProvider);
    final String? uid = (await ref.watch(authStateChangesProvider.future))?.uid;
    try {
      if (uid == null) {
        await registration.reset();
        return PushState.off;
      }
      final StreamSubscription<String> tokens =
          FirebaseMessaging.instance.onTokenRefresh.listen((_) => ref.invalidateSelf());
      ref.onDispose(tokens.cancel);
      return await registration.refresh(uid);
    } catch (error) {
      if (kDebugMode) debugPrint('Push registration failed: $error');
      final Timer retry = Timer(_retryAfter, ref.invalidateSelf);
      ref.onDispose(retry.cancel);
      return PushState.off;
    }
  }

  Future<void> enable() async {
    final String? uid = ref.read(authStateChangesProvider).value?.uid;
    if (!pushEnabled || uid == null) return;
    state = await AsyncValue.guard(() => ref.read(pushRegistrationProvider).enable(uid));
  }
}
