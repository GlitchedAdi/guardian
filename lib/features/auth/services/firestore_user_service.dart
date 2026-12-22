import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_user.dart';
import '../models/auth_failure.dart';
import '../models/auth_role.dart';

class FirestoreUserService {
  const FirestoreUserService(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _usersCollection =>
      _firestore.collection('users');

  Future<AppUser?> fetchUser(String uid) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> snapshot =
          await _usersCollection.doc(uid).get();
      final Map<String, dynamic>? data = snapshot.data();

      if (data == null) {
        return null;
      }

      return AppUser.fromMap(data);
    } on FirebaseException catch (error) {
      throw AuthFailure.fromFirebaseException(error);
    }
  }

  Future<AppUser?> fetchUserByEmail(String email) async {
    try {
      final QuerySnapshot<Map<String, dynamic>> snapshot = await _usersCollection
          .where('email', isEqualTo: email.trim())
          .limit(1)
          .get();

      if (snapshot.docs.isEmpty) {
        return null;
      }

      return AppUser.fromMap(snapshot.docs.first.data());
    } on FirebaseException catch (error) {
      throw AuthFailure.fromFirebaseException(error);
    }
  }

  Future<void> upsertUser({required AppUser user}) async {
    try {
      await _usersCollection.doc(user.uid).set(user.toMap(), SetOptions(merge: true));
    } on FirebaseException catch (error) {
      throw AuthFailure.fromFirebaseException(error);
    }
  }

  Future<void> updateOnlineStatus({
    required String uid,
    required bool isOnline,
  }) async {
    try {
      await _usersCollection.doc(uid).update(<String, dynamic>{'isOnline': isOnline});
    } on FirebaseException catch (error) {
      throw AuthFailure.fromFirebaseException(error);
    }
  }

  Future<void> updateName({required String uid, required String name}) async {
    try {
      await _usersCollection.doc(uid).update(<String, dynamic>{'name': name});
    } on FirebaseException catch (error) {
      throw AuthFailure.fromFirebaseException(error);
    }
  }

  /// Up to [limit] profiles. The rules allow this for administrators only.
  Future<List<AppUser>> listUsers({required int limit}) async {
    try {
      final QuerySnapshot<Map<String, dynamic>> snapshot = await _usersCollection.limit(limit).get();
      return <AppUser>[
        for (final QueryDocumentSnapshot<Map<String, dynamic>> d in snapshot.docs)
          AppUser.fromMap(<String, dynamic>{...d.data(), 'uid': d.id}),
      ];
    } on FirebaseException catch (error) {
      throw AuthFailure.fromFirebaseException(error);
    }
  }

  Future<AuthRole> resolveRole(String uid) async {
    final AppUser? user = await fetchUser(uid);

    if (user == null) {
      throw const AuthFailure('User profile not found.');
    }

    return user.role;
  }
}