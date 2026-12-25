class ChatMessage {
  const ChatMessage(
    this.text, {
    required this.sentAt,
    this.fromPatient = false,
  });

  final String text;
  final DateTime sentAt;
  final bool fromPatient;
}

class Conversation {
  const Conversation({
    required this.id,
    required this.name,
    required this.lastMessage,
  });

  final String id;
  final String name;
  final ChatMessage lastMessage;
}
