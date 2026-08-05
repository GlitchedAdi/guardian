import 'model_json_helpers.dart';

class AlertModel {
  const AlertModel({
    required this.id,
    required this.senderId,
    required this.title,
    required this.message,
    required this.type,
    required this.timestamp,
    required this.acknowledged,
  });

  final String id;
  final String senderId;
  final String title;
  final String message;
  final String type;
  final DateTime timestamp;
  final bool acknowledged;

  factory AlertModel.fromJson(Map<String, dynamic> json) {
    return AlertModel(
      id: stringFromJson(json['id']),
      senderId: stringFromJson(json['senderId']),
      title: stringFromJson(json['title']),
      message: stringFromJson(json['message']),
      type: stringFromJson(json['type'], defaultValue: 'normal'),
      timestamp: dateTimeFromJson(json['timestamp']),
      acknowledged: boolFromJson(json['acknowledged']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'senderId': senderId,
      'title': title,
      'message': message,
      'type': type,
      'timestamp': dateTimeToJson(timestamp),
      'acknowledged': acknowledged,
    };
  }

  AlertModel copyWith({
    String? id,
    String? senderId,
    String? title,
    String? message,
    String? type,
    DateTime? timestamp,
    bool? acknowledged,
  }) {
    return AlertModel(
      id: id ?? this.id,
      senderId: senderId ?? this.senderId,
      title: title ?? this.title,
      message: message ?? this.message,
      type: type ?? this.type,
      timestamp: timestamp ?? this.timestamp,
      acknowledged: acknowledged ?? this.acknowledged,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AlertModel &&
            other.id == id &&
            other.senderId == senderId &&
            other.title == title &&
            other.message == message &&
            other.type == type &&
            other.timestamp == timestamp &&
            other.acknowledged == acknowledged;
  }

  @override
  int get hashCode => Object.hash(
        id,
        senderId,
        title,
        message,
        type,
        timestamp,
        acknowledged,
      );
}
