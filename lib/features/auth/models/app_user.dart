import 'package:cloud_firestore/cloud_firestore.dart';

import 'auth_role.dart';

class AppUser {
  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.createdAt,
    required this.isOnline,
  });

  final String uid;
  final String name;
  final String email;
  final AuthRole role;
  final DateTime createdAt;
  final bool isOnline;

  factory AppUser.fromMap(Map<String, dynamic> map) {
    final Object? createdAtValue = map['createdAt'];

    return AppUser(
      uid: map['uid'] as String? ?? '',
      name: map['name'] as String? ?? '',
      email: map['email'] as String? ?? '',
      role: AuthRoleX.fromValue(map['role'] as String?),
      createdAt: createdAtValue is Timestamp
          ? createdAtValue.toDate()
          : DateTime.fromMillisecondsSinceEpoch(0),
      isOnline: map['isOnline'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'uid': uid,
      'name': name,
      'email': email,
      'role': role.value,
      'createdAt': Timestamp.fromDate(createdAt),
      'isOnline': isOnline,
    };
  }

  AppUser copyWith({
    String? uid,
    String? name,
    String? email,
    AuthRole? role,
    DateTime? createdAt,
    bool? isOnline,
  }) {
    return AppUser(
      uid: uid ?? this.uid,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      createdAt: createdAt ?? this.createdAt,
      isOnline: isOnline ?? this.isOnline,
    );
  }
}