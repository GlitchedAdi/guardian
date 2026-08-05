import 'model_json_helpers.dart';

class ChatModel {
  const ChatModel({
    required this.id,
    required this.participants,
    required this.lastMessage,
    required this.updatedAt,
  });

  final String id;
  final List<String> participants;
  final String lastMessage;
  final DateTime updatedAt;

  factory ChatModel.fromJson(Map<String, dynamic> json) {
    return ChatModel(
      id: stringFromJson(json['id']),
      participants: List.unmodifiable(stringListFromJson(json['participants'])),
      lastMessage: stringFromJson(json['lastMessage']),
      updatedAt: dateTimeFromJson(json['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'participants': List<String>.unmodifiable(participants),
      'lastMessage': lastMessage,
      'updatedAt': dateTimeToJson(updatedAt),
    };
  }

  ChatModel copyWith({
    String? id,
    List<String>? participants,
    String? lastMessage,
    DateTime? updatedAt,
  }) {
    return ChatModel(
      id: id ?? this.id,
      participants: participants == null
          ? this.participants
          : List.unmodifiable(participants),
      lastMessage: lastMessage ?? this.lastMessage,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ChatModel &&
            other.id == id &&
            listEquals(other.participants, participants) &&
            other.lastMessage == lastMessage &&
            other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        Object.hashAll(participants),
        lastMessage,
        updatedAt,
      );
}
