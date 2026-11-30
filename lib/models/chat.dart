class Chat({
  /// ID of the chat
  required final String id,

  /// Title of the chat
  required final String title,

  /// Date and time when the chat was created
  required final DateTime createdAt,

  /// Date and time of the last message in the chat
  required final DateTime updatedAt,
}) {
  new fromMap(Map<String, dynamic> map)
    : this(
        id: map['id'],
        title: map['title'],
        createdAt: DateTime.parse(map['created_at']),
        updatedAt: DateTime.parse(map['updated_at']),
      );
}
