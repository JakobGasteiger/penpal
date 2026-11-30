class Message({
  /// ID of the message
  required final String id,

  /// ID of the chat the message belongs to
  required final String chatId,

  /// Who sent the message: 'user' or 'assistant'
  required final String role,

  /// ID of the user who posted the message, null for assistant messages
  required final String? profileId,

  /// Text content of the message
  required final String content,

  /// Date and time when the message was created
  required final DateTime createdAt,

  /// Whether the message was sent by the current user
  required final bool isMine,
}) {
  new fromMap({required Map<String, dynamic> map, required String myUserId})
    : this(
        id: map['id'],
        chatId: map['chat_id'],
        role: map['role'] ?? 'user',
        profileId: map['profile_id'],
        content: map['content'],
        createdAt: DateTime.parse(map['created_at']),
        isMine:
            map['role'] == 'user' && map['profile_id'] == myUserId,
      );

  /// Whether the message was sent by the AI assistant
  bool get isAssistant => role == 'assistant';
}
