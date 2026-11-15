import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../widgets/notice_form.dart';
import '../core/friendly_error.dart';
import '../widgets/notice_share.dart';

class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key});

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  List<dynamic> _notices = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadNotices();
  }

  Future<void> _loadNotices() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/notices');
      setState(() {
        _notices = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _deleteNotice(Map<String, dynamic> n) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete notice?'),
        content: Text(
            'Delete "${n['title']}"? It disappears for everyone and this cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().delete('/notices/${n['id']}');
      _toast('Notice deleted');
      await _loadNotices();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _showPublishNoticeDialog(
      {Map<String, dynamic>? existing}) async {
    final body = await showNoticeForm(context, initial: existing);
    if (body == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/notices', body);
      } else {
        await ApiService().put('/notices/${existing['id']}', body);
      }
      _toast(existing == null ? 'Notice published' : 'Notice saved');
      await _loadNotices();
    } catch (e) {
      _toast('Failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canPublish = auth.hasPermission('notices.manage');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Campus Notice Board & Circulars',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (canPublish)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary),
                onPressed: () => _showPublishNoticeDialog(),
                icon: const Icon(Icons.add_alert_outlined, size: 18),
                label: const Text('Publish Notice'),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: _notices.isEmpty
                  ? const Center(child: Text('No announcements posted.'))
                  : ListView.separated(
                      itemCount: _notices.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, i) {
                        final n = _notices[i] as Map<String, dynamic>;
                        final isUrgent = n['priority'] == 'urgent';
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: isUrgent
                                            ? Colors.red.shade50
                                            : Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        (n['priority'] ?? 'normal')
                                            .toUpperCase(),
                                        style: TextStyle(
                                          color: isUrgent
                                              ? Colors.red.shade800
                                              : Theme.of(context).colorScheme.primary,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 10,
                                        ),
                                      ),
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Audience: ${(n['target_audience'] ?? 'all').toUpperCase()}',
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.grey.shade500),
                                        ),
                                        IconButton(
                                          tooltip: 'Share to WhatsApp',
                                          visualDensity: VisualDensity.compact,
                                          icon: const Icon(Icons.share_outlined, size: 18),
                                          onPressed: () async {
                                            final ok = await shareNoticeToWhatsApp(n);
                                            if (!ok && mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                  const SnackBar(content: Text('Could not open WhatsApp.')));
                                            }
                                          },
                                        ),
                                        if (canPublish)
                                          PopupMenuButton<String>(
                                            tooltip: 'Notice actions',
                                            padding: EdgeInsets.zero,
                                            onSelected: (v) => v == 'edit'
                                                ? _showPublishNoticeDialog(
                                                    existing: n)
                                                : _deleteNotice(n),
                                            itemBuilder: (_) => const [
                                              PopupMenuItem(
                                                  value: 'edit',
                                                  child: Text('Edit')),
                                              PopupMenuItem(
                                                  value: 'delete',
                                                  child: Text('Delete')),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  n['title'] ?? '',
                                  style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  n['content'] ?? '',
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: Colors.grey.shade700,
                                      height: 1.4),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Published by: ${n['publisher_name'] ?? 'Principal Office'}',
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey.shade500),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
