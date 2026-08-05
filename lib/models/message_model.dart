import 'model_json_helpers.dart';

class MessageModel {
  const MessageModel({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.message,
    required this.timestamp,
    required this.isRead,
  });

  final String id;
  final String senderId;
  final String receiverId;
  final String message;
  final DateTime timestamp;
  final bool isRead;

  factory MessageModel.fromJson(Map<String, dynamic> json) {
    return MessageModel(
      id: stringFromJson(json['id']),
      senderId: stringFromJson(json['senderId']),
      receiverId: stringFromJson(json['receiverId']),
      message: stringFromJson(json['message']),
      timestamp: dateTimeFromJson(json['timestamp']),
      isRead: boolFromJson(json['isRead']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'senderId': senderId,
      'receiverId': receiverId,
      'message': message,
      'timestamp': dateTimeToJson(timestamp),
      'isRead': isRead,
    };
  }

  MessageModel copyWith({
    String? id,
    String? senderId,
    String? receiverId,
    String? message,
    DateTime? timestamp,
    bool? isRead,
  }) {
    return MessageModel(
      id: id ?? this.id,
      senderId: senderId ?? this.senderId,
      receiverId: receiverId ?? this.receiverId,
      message: message ?? this.message,
      timestamp: timestamp ?? this.timestamp,
      isRead: isRead ?? this.isRead,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MessageModel &&
            other.id == id &&
            other.senderId == senderId &&
            other.receiverId == receiverId &&
            other.message == message &&
            other.timestamp == timestamp &&
            other.isRead == isRead;
  }

  @override
  int get hashCode => Object.hash(
        id,
        senderId,
        receiverId,
        message,
        timestamp,
        isRead,
      );
}
