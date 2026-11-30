import 'dart:async';

import 'package:flutter/material.dart';
import 'package:penpal/models/chat.dart';
import 'package:penpal/pages/chat_page.dart';
import 'package:penpal/utils/constants.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timeago/timeago.dart';

/// Page listing all chats of the signed-in user, most recently active first.
class const ChatListPage({super.key}) extends StatefulWidget {
  static Route<void> route() {
    return MaterialPageRoute(builder: (context) => const ChatListPage());
  }

  @override
  State<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage> {
  final List<Chat> _chats = [];
  late final StreamSubscription<List<Chat>> _subscription;
  Object? _error;
  var _isCreatingChat = false;

  @override
  void initState() {
    super.initState();
    final myUserId = supabase.auth.currentUser!.id;
    _subscription = supabase
        .from(chatsTable)
        .stream(primaryKey: ['id'])
        .eq('profile_id', myUserId)
        .order('updated_at', ascending: false)
        .map((maps) => maps.map(Chat.fromMap).toList())
        .listen(
          (chats) => setState(() {
            _error = null;
            _chats
              ..clear()
              ..addAll(chats);
          }),
          onError: (error) => setState(() => _error = error),
        );
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  Future<void> _createChat() async {
    if (_isCreatingChat) {
      return;
    }
    setState(() => _isCreatingChat = true);
    try {
      final myUserId = supabase.auth.currentUser!.id;
      final map = await supabase
          .from(chatsTable)
          .insert({'profile_id': myUserId})
          .select()
          .single();
      if (!mounted) return;
      await Navigator.of(context).push(
        ChatPage.route(chatId: map['id'] as String, chatTitle: map['title'] as String),
      );
    } on PostgrestException catch (error) {
      if (!mounted) return;
      context.showErrorSnackBar(message: error.message);
    } catch (_) {
      if (!mounted) return;
      context.showErrorSnackBar(message: unexpectedErrorMessage);
    } finally {
      if (mounted) {
        setState(() => _isCreatingChat = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chats'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => supabase.auth.signOut(),
          ),
        ],
      ),
      body: switch (_error) {
        final error? => Center(
          child: Padding(
            padding: formPadding,
            child: Text(
              'Could not load chats.\n$error',
              textAlign: .center,
            ),
          ),
        ),
        _ => _chats.isEmpty
            ? const Center(child: Text('No chats yet, start a new one :)'))
            : ListView.builder(
                itemCount: _chats.length,
                itemBuilder: (context, index) {
                  final chat = _chats[index];
                  return ListTile(
                    key: ValueKey(chat.id),
                    title: Text(chat.title),
                    subtitle: Text(
                      'Last activity ${format(chat.updatedAt, locale: 'en_short')}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      ChatPage.route(chatId: chat.id, chatTitle: chat.title),
                    ),
                  );
                },
              ),
      },
      floatingActionButton: FloatingActionButton(
        tooltip: 'New chat',
        onPressed: _isCreatingChat ? null : _createChat,
        child: _isCreatingChat
            ? const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : const Icon(Icons.add),
      ),
    );
  }
}
