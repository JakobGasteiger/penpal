import 'package:flutter_test/flutter_test.dart';
import 'package:penpal/models/chat.dart';
import 'package:penpal/models/message.dart';
import 'package:penpal/models/profile.dart';

Message messageFromMap(
  Map<String, dynamic> overrides, {
  String myUserId = 'user-a',
}) {
  return Message.fromMap(
    map: {
      'id': 'msg-1',
      'chat_id': 'chat-1',
      'role': 'user',
      'profile_id': 'user-a',
      'content': 'hola',
      'created_at': '2026-11-17T10:00:00.000Z',
      ...overrides,
    },
    myUserId: myUserId,
  );
}

void main() {
  group('Message.fromMap', () {
    test('parses all fields', () {
      final message = messageFromMap({}, myUserId: 'user-b');
      expect(message.id, 'msg-1');
      expect(message.chatId, 'chat-1');
      expect(message.role, 'user');
      expect(message.profileId, 'user-a');
      expect(message.content, 'hola');
      expect(message.createdAt, DateTime.parse('2026-11-17T10:00:00.000Z'));
      expect(message.isMine, isFalse);
      expect(message.isAssistant, isFalse);
    });

    test('isMine is true when a user message matches myUserId', () {
      expect(messageFromMap({}, myUserId: 'user-a').isMine, isTrue);
    });

    test('assistant messages have no author and are never mine', () {
      final message = messageFromMap({
        'role': 'assistant',
        'profile_id': null,
      }, myUserId: 'user-a');
      expect(message.profileId, isNull);
      expect(message.isAssistant, isTrue);
      expect(message.isMine, isFalse);
    });

    test('role defaults to user when missing', () {
      expect(messageFromMap({'role': null}).role, 'user');
    });
  });

  group('Chat.fromMap', () {
    test('parses all fields', () {
      final chat = Chat.fromMap({
        'id': 'chat-1',
        'title': 'New chat',
        'created_at': '2026-11-17T10:00:00.000Z',
        'updated_at': '2026-11-17T11:30:00.000Z',
      });
      expect(chat.id, 'chat-1');
      expect(chat.title, 'New chat');
      expect(chat.createdAt, DateTime.parse('2026-11-17T10:00:00.000Z'));
      expect(chat.updatedAt, DateTime.parse('2026-11-17T11:30:00.000Z'));
    });
  });

  group('Profile.fromMap', () {
    test('parses all fields', () {
      final profile = Profile.fromMap({
        'id': 'user-a',
        'username': 'penpal',
        'created_at': '2026-11-17T10:00:00.000Z',
      });
      expect(profile.id, 'user-a');
      expect(profile.username, 'penpal');
      expect(profile.createdAt, DateTime.parse('2026-11-17T10:00:00.000Z'));
    });
  });
}
