import 'dart:async';

import 'package:flutter/material.dart';
import 'package:penpal/models/message.dart';
import 'package:penpal/utils/constants.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timeago/timeago.dart';

/// Page to chat with the AI assistant within a single chat.
///
/// Displays chat bubbles as a ListView and TextField to enter new chat.
class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.chatId, required this.chatTitle});

  static Route<void> route({
    required String chatId,
    required String chatTitle,
  }) {
    return MaterialPageRoute(
      builder: (context) => ChatPage(chatId: chatId, chatTitle: chatTitle),
    );
  }

  /// ID of the chat shown on this page
  final String chatId;

  /// Title of the chat, shown in the app bar
  final String chatTitle;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  static const _pageSize = 20;

  final Map<String, Message> _messages = {};

  /// The loaded messages, newest first.
  List<Message> _sortedMessages = [];

  /// The position of every message in [_sortedMessages], by message id.
  Map<String, int> _messageIndexes = {};
  final _scrollController = ScrollController();
  late final StreamSubscription<List<Message>> _subscription;
  late final String _myUserId;
  var _hasReceivedMessages = false;
  var _hasOlderMessages = true;
  var _isLoadingOlderMessages = false;
  var _hasOlderMessagesError = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _myUserId = supabase.auth.currentUser!.id;
    _scrollController.addListener(_loadOlderMessagesIfNeeded);
    _subscription = supabase
        .from(messagesTable)
        .stream(primaryKey: ['id'])
        .eq('chat_id', widget.chatId)
        .order('created_at')
        .limit(_pageSize)
        .map(
          (maps) => maps
              .map((map) => Message.fromMap(map: map, myUserId: _myUserId))
              .toList(),
        )
        .listen(_onLatestMessages, onError: _onError);
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    _scrollController.dispose();
    super.dispose();
  }

  void _onLatestMessages(List<Message> messages) {
    // After a reconnect the latest page can skip past the loaded messages,
    // so start over from it instead of leaving a gap.
    final skipsLoadedMessages =
        messages.length == _pageSize &&
        !messages.any((message) => _messages.containsKey(message.id));
    setState(() {
      _error = null;
      if (!_hasReceivedMessages || skipsLoadedMessages) {
        _messages.clear();
        _sortedMessages = [];
        _hasOlderMessages = messages.length == _pageSize;
        _hasReceivedMessages = true;
      }
      _addMessages(messages);
    });
    _scheduleOlderMessagesCheck();
  }

  void _onError(Object error) {
    setState(() => _error = error);
  }

  void _addMessages(List<Message> messages) {
    for (final message in messages) {
      _messages[message.id] = message;
    }
    _sortedMessages = _messages.values.toList()
      ..sort(
        (a, b) => switch (b.createdAt.compareTo(a.createdAt)) {
          0 => b.id.compareTo(a.id),
          final order => order,
        },
      );
    _messageIndexes = {
      for (final (index, message) in _sortedMessages.indexed) message.id: index,
    };
  }

  /// Loads the page before the oldest loaded message once the list is
  /// scrolled close to its top, or when the loaded messages do not fill it.
  void _loadOlderMessagesIfNeeded() {
    if (!_scrollController.hasClients) {
      return;
    }
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      unawaited(_loadOlderMessages());
    }
  }

  void _scheduleOlderMessagesCheck() {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _loadOlderMessagesIfNeeded(),
    );
  }

  Future<void> _loadOlderMessages() async {
    if (_isLoadingOlderMessages ||
        _hasOlderMessagesError ||
        !_hasOlderMessages ||
        _messages.isEmpty) {
      return;
    }
    setState(() => _isLoadingOlderMessages = true);
    try {
      // Messages can share a timestamp, so the page continues with the ones at
      // the oldest loaded timestamp that are not loaded yet.
      final oldest = _sortedMessages.last.createdAt;
      final loadedAtOldest = _sortedMessages.reversed
          .takeWhile((message) => message.createdAt == oldest)
          .map((message) => message.id)
          .join(',');
      final createdAt = oldest.toUtc().toIso8601String();
      final data = await supabase
          .from(messagesTable)
          .select()
          .eq('chat_id', widget.chatId)
          .or(
            'created_at.lt.$createdAt,'
            'and(created_at.eq.$createdAt,id.not.in.($loadedAtOldest))',
          )
          .order('created_at')
          .order('id')
          .limit(_pageSize);
      if (!mounted) return;
      setState(() {
        _addMessages([
          for (final map in data)
            Message.fromMap(map: map, myUserId: _myUserId),
        ]);
        _hasOlderMessages = data.length == _pageSize;
      });
      _scheduleOlderMessagesCheck();
    } catch (_) {
      if (!mounted) return;
      setState(() => _hasOlderMessagesError = true);
    } finally {
      if (mounted) {
        setState(() => _isLoadingOlderMessages = false);
      }
    }
  }

  void _retryOlderMessages() {
    setState(() => _hasOlderMessagesError = false);
    unawaited(_loadOlderMessages());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.chatTitle),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => supabase.auth.signOut(),
          ),
        ],
      ),
      body: switch ((_hasReceivedMessages, _error)) {
        (_, final error?) => Center(
          child: Padding(
            padding: formPadding,
            child: Text(
              'Could not load messages.\n$error',
              textAlign: .center,
            ),
          ),
        ),
        (false, _) => preloader,
        (true, _) => Column(
          children: [
            Expanded(
              child: _messages.isEmpty
                  ? const Center(child: Text('Start your conversation now :)'))
                  : _MessageList(
                      messages: _sortedMessages,
                      messageIndexes: _messageIndexes,
                      hasOlderMessages: _hasOlderMessages,
                      onRetryOlderMessages: _hasOlderMessagesError
                          ? _retryOlderMessages
                          : null,
                      scrollController: _scrollController,
                    ),
            ),
            _MessageBar(chatId: widget.chatId),
          ],
        ),
      },
    );
  }
}

class const _MessageList({
  required final List<Message> messages,
  required final Map<String, int> messageIndexes,
  required final bool hasOlderMessages,
  required final VoidCallback? onRetryOlderMessages,
  required final ScrollController scrollController,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: scrollController,
      reverse: true,
      itemCount: messages.length + (hasOlderMessages ? 1 : 0),
      // Keeps the state of every bubble with its message when new messages
      // shift the positions in the list.
      findChildIndexCallback: (key) =>
          key is ValueKey<String> ? messageIndexes[key.value] : null,
      itemBuilder: (context, index) {
        if (index == messages.length) {
          return Padding(
            padding: const .all(16),
            child: onRetryOlderMessages == null
                ? preloader
                : Center(
                    child: TextButton.icon(
                      onPressed: onRetryOlderMessages,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Could not load older messages, retry'),
                    ),
                  ),
          );
        }
        final message = messages[index];
        return _ChatBubble(key: ValueKey(message.id), message: message);
      },
    );
  }
}

/// Set of widget that contains TextField and Button to submit message
class _MessageBar extends StatefulWidget {
  const _MessageBar({required this.chatId});

  /// ID of the chat the submitted messages belong to
  final String chatId;

  @override
  State<_MessageBar> createState() => _MessageBarState();
}

class _MessageBarState extends State<_MessageBar> {
  final _textController = TextEditingController();
  var _isCorrecting = false;

  /// Whether the text field currently holds the corrected version, in which
  /// case the button offers Send instead of Correct.
  var _isCorrected = false;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.grey[200],
      child: SafeArea(
        child: Padding(
          padding: const .all(8),
          child: Row(
            children: [
              Expanded(
                child: TextFormField(
                  keyboardType: .text,
                  maxLines: null,
                  autofocus: true,
                  controller: _textController,
                  // Manual edits invalidate the applied correction, so the
                  // button goes back to offering Correct.
                  onChanged: (_) => setState(() => _isCorrected = false),
                  decoration: const InputDecoration(
                    hintText: 'Type a message',
                    border: .none,
                    focusedBorder: .none,
                    contentPadding: .all(8),
                  ),
                ),
              ),
              TextButton(
                onPressed: _isCorrecting
                    ? null
                    : () => _isCorrected ? _submitMessage() : _correctMessage(),
                child: Text(_isCorrected ? 'Send' : 'Correct'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  /// Asks the ai-corrections edge function to correct the draft in the text
  /// field and replaces the draft with the corrected version.
  Future<void> _correctMessage() async {
    final draft = _textController.text.trim();
    if (draft.isEmpty || _isCorrecting) {
      return;
    }
    setState(() => _isCorrecting = true);
    try {
      final response = await supabase.functions.invoke(
        'ai-corrections',
        body: {'chat_id': widget.chatId, 'draft': draft},
      );
      if (!mounted) return;
      final data = response.data;
      final correction =
          data is Map && data['correction'] is String
              ? data['correction'] as String
              : null;
      if (correction == null || correction.isEmpty) {
        context.showErrorSnackBar(
          message: '$unexpectedErrorMessage (response: $data)',
        );
        return;
      }
      _textController.text = correction;
      _textController.selection = TextSelection.collapsed(
        offset: correction.length,
      );
      // Programmatic changes do not fire onChanged, so flag it explicitly.
      _isCorrected = true;
    } on FunctionException catch (error) {
      if (!mounted) return;
      context.showErrorSnackBar(message: _functionErrorMessage(error));
    } catch (error) {
      if (!mounted) return;
      context.showErrorSnackBar(message: '$unexpectedErrorMessage ($error)');
    } finally {
      if (mounted) {
        setState(() => _isCorrecting = false);
      }
    }
  }

  /// Builds a readable message from a failed edge function call, including
  /// the HTTP status and the response body the function returned.
  String _functionErrorMessage(FunctionException error) {
    final details = error.details;
    String? detail;
    if (details is Map) {
      final value = details['error'] ?? details['message'];
      if (value is String && value.isNotEmpty) {
        detail = value;
      }
    } else if (details is String && details.isNotEmpty) {
      detail = details;
    } else if (details != null) {
      detail = details.toString();
    }
    final status = error.status == 0 ? 'no response' : 'HTTP ${error.status}';
    final reason =
        error.reasonPhrase != null ? ' ${error.reasonPhrase}' : '';
    return detail == null
        ? '$unexpectedErrorMessage ($status$reason)'
        : '$detail ($status$reason)';
  }

  void _submitMessage() async {
    final text = _textController.text;
    final myUserId = supabase.auth.currentUser!.id;
    if (text.isEmpty) {
      return;
    }
    _textController.clear();
    _isCorrected = false;
    try {

      // insert the message into DB and save it
      final inserted_msg = await supabase.from(messagesTable).insert({
        'chat_id': widget.chatId,
        'role': 'user',
        'profile_id': myUserId,
        'content': text,
      })
      .select('id')
      .single();

      // trigger the Edge Function for an AI response
      await supabase.functions.invoke(
        'ai-chat',
        body: {'chat_id': widget.chatId, 'message_id': inserted_msg['id']},
      );
    } on PostgrestException catch (error) {
      if (!mounted) return;
      context.showErrorSnackBar(message: error.message);
    } on FunctionException catch (error) {
      if (!mounted) return;
      context.showErrorSnackBar(message: _functionErrorMessage(error));
    } catch (error) {
      if (!mounted) return;
      context.showErrorSnackBar(message: '$unexpectedErrorMessage ($error)');
    }
  }
}

class const _ChatBubble({super.key, required final Message message})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final chatContents = <Widget>[
      if (message.isAssistant)
        const CircleAvatar(child: Icon(Icons.smart_toy)),
      const SizedBox(width: 12),
      Flexible(
        child: Container(
          padding: const .symmetric(vertical: 8, horizontal: 12),
          decoration: BoxDecoration(
            color: message.isMine
                ? Theme.of(context).primaryColor
                : Colors.grey[300],
            borderRadius: .circular(8),
          ),
          child: Column(
            crossAxisAlignment: .start,
            mainAxisSize: .min,
            spacing: 8,
            children: [
              if (message.content.isNotEmpty) Text(message.content),
            ],
          ),
        ),
      ),
      const SizedBox(width: 12),
      Text(format(message.createdAt, locale: 'en_short')),
      const SizedBox(width: 60),
    ];
    return Padding(
      padding: const .symmetric(horizontal: 8, vertical: 18),
      child: Row(
        mainAxisAlignment: message.isMine ? .end : .start,
        children: message.isMine ? [...chatContents.reversed] : chatContents,
      ),
    );
  }
}
