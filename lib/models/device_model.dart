import 'model_json_helpers.dart';

class DeviceModel {
  const DeviceModel({
    required this.uid,
    required this.battery,
    required this.charging,
    required this.lastUpdated,
  });

  final String uid;
  final int battery;
  final bool charging;
  final DateTime lastUpdated;

  factory DeviceModel.fromJson(Map<String, dynamic> json) {
    return DeviceModel(
      uid: stringFromJson(json['uid']),
      battery: intFromJson(json['battery']),
      charging: boolFromJson(json['charging']),
      lastUpdated: dateTimeFromJson(json['lastUpdated']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'uid': uid,
      'battery': battery,
      'charging': charging,
      'lastUpdated': dateTimeToJson(lastUpdated),
    };
  }

  DeviceModel copyWith({
    String? uid,
    int? battery,
    bool? charging,
    DateTime? lastUpdated,
  }) {
    return DeviceModel(
      uid: uid ?? this.uid,
      battery: battery ?? this.battery,
      charging: charging ?? this.charging,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is DeviceModel &&
            other.uid == uid &&
            other.battery == battery &&
            other.charging == charging &&
            other.lastUpdated == lastUpdated;
  }

  @override
  int get hashCode => Object.hash(
        uid,
        battery,
        charging,
        lastUpdated,
      );
}
