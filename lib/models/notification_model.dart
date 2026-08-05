import 'model_json_helpers.dart';

class NotificationModel {
  const NotificationModel({
    required this.id,
    required this.title,
    required this.body,
    required this.timestamp,
    required this.type,
  });

  final String id;
  final String title;
  final String body;
  final DateTime timestamp;
  final String type;

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: stringFromJson(json['id']),
      title: stringFromJson(json['title']),
      body: stringFromJson(json['body']),
      timestamp: dateTimeFromJson(json['timestamp']),
      type: stringFromJson(json['type']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'body': body,
      'timestamp': dateTimeToJson(timestamp),
      'type': type,
    };
  }

  NotificationModel copyWith({
    String? id,
    String? title,
    String? body,
    DateTime? timestamp,
    String? type,
  }) {
    return NotificationModel(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      timestamp: timestamp ?? this.timestamp,
      type: type ?? this.type,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is NotificationModel &&
            other.id == id &&
            other.title == title &&
            other.body == body &&
            other.timestamp == timestamp &&
            other.type == type;
  }

  @override
  int get hashCode => Object.hash(
        id,
        title,
        body,
        timestamp,
        type,
      );
}
