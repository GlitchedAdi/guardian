import 'model_json_helpers.dart';

class UserModel {
  const UserModel({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.photoUrl,
    required this.createdAt,
    required this.lastSeen,
    required this.isOnline,
    required this.batteryLevel,
    required this.isCharging,
    required this.locationEnabled,
    required this.fcmToken,
  });

  final String uid;
  final String name;
  final String email;
  final String role;
  final String photoUrl;
  final DateTime createdAt;
  final DateTime lastSeen;
  final bool isOnline;
  final int batteryLevel;
  final bool isCharging;
  final bool locationEnabled;
  final String fcmToken;

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      uid: stringFromJson(json['uid']),
      name: stringFromJson(json['name']),
      email: stringFromJson(json['email']),
      role: stringFromJson(json['role'], defaultValue: 'user'),
      photoUrl: stringFromJson(json['photoUrl']),
      createdAt: dateTimeFromJson(json['createdAt']),
      lastSeen: dateTimeFromJson(json['lastSeen']),
      isOnline: boolFromJson(json['isOnline']),
      batteryLevel: intFromJson(json['batteryLevel']),
      isCharging: boolFromJson(json['isCharging']),
      locationEnabled: boolFromJson(json['locationEnabled']),
      fcmToken: stringFromJson(json['fcmToken']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'uid': uid,
      'name': name,
      'email': email,
      'role': role,
      'photoUrl': photoUrl,
      'createdAt': dateTimeToJson(createdAt),
      'lastSeen': dateTimeToJson(lastSeen),
      'isOnline': isOnline,
      'batteryLevel': batteryLevel,
      'isCharging': isCharging,
      'locationEnabled': locationEnabled,
      'fcmToken': fcmToken,
    };
  }

  UserModel copyWith({
    String? uid,
    String? name,
    String? email,
    String? role,
    String? photoUrl,
    DateTime? createdAt,
    DateTime? lastSeen,
    bool? isOnline,
    int? batteryLevel,
    bool? isCharging,
    bool? locationEnabled,
    String? fcmToken,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      photoUrl: photoUrl ?? this.photoUrl,
      createdAt: createdAt ?? this.createdAt,
      lastSeen: lastSeen ?? this.lastSeen,
      isOnline: isOnline ?? this.isOnline,
      batteryLevel: batteryLevel ?? this.batteryLevel,
      isCharging: isCharging ?? this.isCharging,
      locationEnabled: locationEnabled ?? this.locationEnabled,
      fcmToken: fcmToken ?? this.fcmToken,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is UserModel &&
            other.uid == uid &&
            other.name == name &&
            other.email == email &&
            other.role == role &&
            other.photoUrl == photoUrl &&
            other.createdAt == createdAt &&
            other.lastSeen == lastSeen &&
            other.isOnline == isOnline &&
            other.batteryLevel == batteryLevel &&
            other.isCharging == isCharging &&
            other.locationEnabled == locationEnabled &&
            other.fcmToken == fcmToken;
  }

  @override
  int get hashCode {
    return Object.hash(
      uid,
      name,
      email,
      role,
      photoUrl,
      createdAt,
      lastSeen,
      isOnline,
      batteryLevel,
      isCharging,
      locationEnabled,
      fcmToken,
    );
  }
}
