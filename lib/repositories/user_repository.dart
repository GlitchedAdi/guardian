import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/user_model.dart';

class UserRepositoryException implements Exception {
  const UserRepositoryException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => code == null
      ? 'UserRepositoryException: $message'
      : 'UserRepositoryException($code): $message';
}

class UserNotFoundException extends UserRepositoryException {
  const UserNotFoundException(String uid)
      : super('User document not found for uid "$uid".');
}

class UserRepository {
  const UserRepository();

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) {
    final normalizedUid = uid.trim();
    if (normalizedUid.isEmpty) {
      throw ArgumentError.value(uid, 'uid', 'User uid cannot be empty.');
    }

    return _users.doc(normalizedUid);
  }

  Never _throwFirestoreException(String operation, FirebaseException error) {
    throw UserRepositoryException(
      'Failed to $operation user data: ${error.message ?? 'An unknown Firestore error occurred.'}',
      code: error.code,
    );
  }

  Future<void> createUser(UserModel user) async {
    final document = _userDoc(user.uid);

    try {
      await document.set(user.toJson());
    } on FirebaseException catch (error) {
      if (error.code == 'already-exists') {
        throw UserRepositoryException(
          'User document already exists for uid "${user.uid}".',
          code: error.code,
        );
      }

      _throwFirestoreException('create', error);
    }
  }

  Future<UserModel?> getUserById(String uid) async {
    final document = _userDoc(uid);

    try {
      final snapshot = await document.get();
      if (!snapshot.exists) {
        return null;
      }

      final data = snapshot.data();
      if (data == null) {
        throw const UserRepositoryException(
          'User document exists but contains no data.',
        );
      }

      return UserModel.fromJson(data);
    } on FirebaseException catch (error) {
      _throwFirestoreException('read', error);
    }
  }

  Future<void> updateUser(UserModel user) async {
    final document = _userDoc(user.uid);

    try {
      final snapshot = await document.get();
      if (!snapshot.exists) {
        throw UserNotFoundException(user.uid);
      }

      await document.update(user.toJson());
    } on FirebaseException catch (error) {
      _throwFirestoreException('update', error);
    }
  }

  Future<void> updateOnlineStatus(String uid, bool isOnline) async {
    final document = _userDoc(uid);

    try {
      await document.update(<String, dynamic>{
        'isOnline': isOnline,
        'lastSeen': DateTime.now().toUtc().toIso8601String(),
      });
    } on FirebaseException catch (error) {
      _throwFirestoreException('update online status for', error);
    }
  }

  Future<void> updateBatteryLevel(
    String uid,
    int batteryLevel,
    bool isCharging,
  ) async {
    final document = _userDoc(uid);

    try {
      await document.update(<String, dynamic>{
        'batteryLevel': batteryLevel,
        'isCharging': isCharging,
      });
    } on FirebaseException catch (error) {
      _throwFirestoreException('update battery level for', error);
    }
  }

  Future<void> updateLocationEnabled(String uid, bool enabled) async {
    final document = _userDoc(uid);

    try {
      await document.update(<String, dynamic>{
        'locationEnabled': enabled,
      });
    } on FirebaseException catch (error) {
      _throwFirestoreException('update location settings for', error);
    }
  }

  Future<void> updateFcmToken(String uid, String token) async {
    final document = _userDoc(uid);

    try {
      await document.update(<String, dynamic>{
        'fcmToken': token,
      });
    } on FirebaseException catch (error) {
      _throwFirestoreException('update FCM token for', error);
    }
  }
}
