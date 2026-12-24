import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_pull_refresh.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../core/friendly_error.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/api_error_notice.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  List<dynamic> _messages = [];
  final _messageController = TextEditingController();
  final _messagesScroll = ScrollController();
  bool _sending = false;
  String _query = '';
  final String _currentChannel = 'general';
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadMessages();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _messagesScroll.dispose();
    super.dispose();
  }

  void _latest() {
    if (_messagesScroll.hasClients)
      _messagesScroll.animateTo(_messagesScroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 240), curve: Curves.easeOut);
  }

  Future<void> _loadMessages() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final res = await ApiService()
          .get('/chat/messages', queryParams: {'channel': _currentChannel});
      if (!mounted) return;
      setState(() {
        _messages = res is List ? res.whereType<Map>().toList() : [];
        _messages.sort((a, b) =>
            '${a['created_at'] ?? ''}'.compareTo('${b['created_at'] ?? ''}'));
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = friendlyError(e);
      });
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty ||
        _sending ||
        !context.read<AuthProvider>().hasPermission('chat.use')) return;
    setState(() => _sending = true);
    try {
      await ApiService().post('/chat/messages', {
        'channel': _currentChannel,
        'message': text,
      });
      if (!mounted) return;
      if (_messageController.text.trim() == text) _messageController.clear();
      await _loadMessages();
      if (mounted)
        WidgetsBinding.instance.addPostFrameCallback((_) => _latest());
    } catch (e) {
      if (mounted) {
        EduFlowToast.showError(context, 'Send failed: ${friendlyError(e)}');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final myUserId = auth.user?.id;
    final canChat = auth.hasPermission('chat.use');
    final shown = _messages
        .where((m) =>
            _query.trim().isEmpty ||
            [m['message'], m['sender_name']].any((v) =>
                v
                    ?.toString()
                    .toLowerCase()
                    .contains(_query.trim().toLowerCase()) ==
                true))
        .toList();

    return Scaffold(
      appBar: context.findAncestorWidgetOfExactType<AppShell>() != null
          ? null
          : AppBar(
              leading: EduFlowBackButton.maybe(context),
              title: const Text('Campus channels',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
      body: EduFlowPullRefresh(
        onRefresh: _loadMessages,
        enabled: !_isLoading,
        child: Column(
          children: [
            // Channel Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                border: Border(
                    bottom: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant)),
              ),
              child: Row(
                children: [
                  EduFlowIcon(Icons.tag,
                      color: Theme.of(context).colorScheme.primary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        const Text('general-announcements',
                            style: TextStyle(fontWeight: FontWeight.w700),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        if (auth.org?.name != null)
                          Text('${auth.org?.name}',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)
                      ])),
                ],
              ),
            ),

            Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Row(children: [
                  Expanded(
                      child: TextField(
                          decoration: const InputDecoration(
                              hintText: 'Search messages',
                              prefixIcon: EduFlowIcon(Icons.search)),
                          onChanged: (v) => setState(() => _query = v))),
                  IconButton(
                      tooltip: 'Latest messages',
                      icon: const EduFlowIcon(Icons.arrow_downward_rounded),
                      onPressed: _latest)
                ])),
            // Message Stream
            Expanded(
              child: _isLoading
                  ? const Center(child: EduFlowLoadingIndicator())
                  : _loadError != null
                      ? Center(
                          child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: ApiErrorNotice(
                                  message: _loadError!,
                                  onRetry: _loadMessages)))
                      : shown.isEmpty
                          ? Center(
                              child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                      _query.isEmpty
                                          ? 'No messages yet.'
                                          : 'No matching messages.',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant))))
                          : ListView.builder(
                              controller: _messagesScroll,
                              padding: const EdgeInsets.all(20),
                              itemCount: shown.length,
                              itemBuilder: (context, i) {
                                final m = shown[i];
                                final isMe = myUserId != null &&
                                    m['sender_id'] == myUserId;
                                final author =
                                    m['sender_name']?.toString().trim() ?? '';
                                final stamp = DateTime.tryParse(
                                    '${m['created_at'] ?? ''}');

                                return Align(
                                  alignment: isMe
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    constraints:
                                        const BoxConstraints(maxWidth: 480),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 12),
                                    decoration: BoxDecoration(
                                      color: isMe
                                          ? Theme.of(context)
                                              .colorScheme
                                              .primary
                                          : Theme.of(context).cardColor,
                                      borderRadius: BorderRadius.circular(12),
                                      border: isMe
                                          ? null
                                          : Border.all(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .outlineVariant),
                                      boxShadow: [
                                        BoxShadow(
                                            color:
                                                Colors.black.withOpacity(0.04),
                                            blurRadius: 4,
                                            offset: const Offset(0, 2)),
                                      ],
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (!isMe) ...[
                                          Text(
                                            author.isEmpty
                                                ? 'Sender unavailable'
                                                : author,
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 11,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .primary),
                                          ),
                                          const SizedBox(height: 4),
                                        ],
                                        Text(
                                          m['message'] ?? '',
                                          style: TextStyle(
                                            color: isMe ? Colors.white : null,
                                            fontSize: 14,
                                          ),
                                        ),
                                        if (stamp != null) ...[
                                          const SizedBox(height: 5),
                                          Text(
                                              DateFormat('d MMM, h:mm a')
                                                  .format(stamp.toLocal()),
                                              style: TextStyle(
                                                  fontSize: 11,
                                                  color: isMe
                                                      ? Theme.of(context)
                                                          .colorScheme
                                                          .onPrimary
                                                          .withValues(
                                                              alpha: .85)
                                                      : Theme.of(context)
                                                          .colorScheme
                                                          .onSurfaceVariant))
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
            ),

            // Input field
            Container(
              padding: EdgeInsets.fromLTRB(
                  16, 16, 16, 16 + AppShell.floatingBarInset(context)),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                border: Border(
                    top: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('campus-chat-composer'),
                      controller: _messageController,
                      enabled: canChat && !_sending,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Write a campus message…',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary),
                    icon: const EduFlowIcon(Icons.send,
                        size: 20, color: Colors.white),
                    tooltip: 'Send message',
                    onPressed: !canChat ||
                            _sending ||
                            _messageController.text.trim().isEmpty
                        ? null
                        : _sendMessage,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
