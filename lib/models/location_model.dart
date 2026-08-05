import 'model_json_helpers.dart';

class LocationModel {
  const LocationModel({
    required this.uid,
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.timestamp,
  });

  final String uid;
  final double latitude;
  final double longitude;
  final double accuracy;
  final DateTime timestamp;

  factory LocationModel.fromJson(Map<String, dynamic> json) {
    return LocationModel(
      uid: stringFromJson(json['uid']),
      latitude: doubleFromJson(json['latitude']),
      longitude: doubleFromJson(json['longitude']),
      accuracy: doubleFromJson(json['accuracy']),
      timestamp: dateTimeFromJson(json['timestamp']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'uid': uid,
      'latitude': latitude,
      'longitude': longitude,
      'accuracy': accuracy,
      'timestamp': dateTimeToJson(timestamp),
    };
  }

  LocationModel copyWith({
    String? uid,
    double? latitude,
    double? longitude,
    double? accuracy,
    DateTime? timestamp,
  }) {
    return LocationModel(
      uid: uid ?? this.uid,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      accuracy: accuracy ?? this.accuracy,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is LocationModel &&
            other.uid == uid &&
            other.latitude == latitude &&
            other.longitude == longitude &&
            other.accuracy == accuracy &&
            other.timestamp == timestamp;
  }

  @override
  int get hashCode => Object.hash(
        uid,
        latitude,
        longitude,
        accuracy,
        timestamp,
      );
}
