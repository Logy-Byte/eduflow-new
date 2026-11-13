import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../state/auth_provider.dart';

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

  void _showPublishNoticeDialog() {
    final titleCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    String priority = 'normal';
    String audience = 'all';

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Broadcast Campus Circular', style: TextStyle(fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(labelText: 'Circular Title *'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: contentCtrl,
                      maxLines: 4,
                      decoration: const InputDecoration(labelText: 'Circular Details / Message *'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: priority,
                      decoration: const InputDecoration(labelText: 'Priority Level'),
                      items: const [
                        DropdownMenuItem(value: 'normal', child: Text('Normal Priority')),
                        DropdownMenuItem(value: 'high', child: Text('High Priority')),
                        DropdownMenuItem(value: 'urgent', child: Text('Urgent Notice')),
                      ],
                      onChanged: (val) => setDialogState(() => priority = val ?? 'normal'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: audience,
                      decoration: const InputDecoration(labelText: 'Target Audience'),
                      items: const [
                        DropdownMenuItem(value: 'all', child: Text('Entire Campus (All)')),
                        DropdownMenuItem(value: 'students', child: Text('Students Only')),
                        DropdownMenuItem(value: 'teachers', child: Text('Faculty Only')),
                        DropdownMenuItem(value: 'parents', child: Text('Parents Only')),
                      ],
                      onChanged: (val) => setDialogState(() => audience = val ?? 'all'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppConstants.primaryIndigo),
                  onPressed: () async {
                    if (titleCtrl.text.isEmpty || contentCtrl.text.isEmpty) return;
                    try {
                      await ApiService().post('/notices', {
                        'title': titleCtrl.text.trim(),
                        'content': contentCtrl.text.trim(),
                        'priority': priority,
                        'target_audience': audience,
                      });
                      Navigator.pop(ctx);
                      _loadNotices();
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
                    }
                  },
                  child: const Text('Publish Circular'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canPublish = auth.hasPermission('notices.manage');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Campus Notice Board & Circulars', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (canPublish)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppConstants.primaryIndigo),
                onPressed: _showPublishNoticeDialog,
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
                        final n = _notices[i];
                        final isUrgent = n['priority'] == 'urgent';
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: isUrgent ? Colors.red.shade50 : AppConstants.primaryLight,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        (n['priority'] ?? 'normal').toUpperCase(),
                                        style: TextStyle(
                                          color: isUrgent ? Colors.red.shade800 : AppConstants.primaryIndigo,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 10,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      'Audience: ${(n['target_audience'] ?? 'all').toUpperCase()}',
                                      style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  n['title'] ?? '',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  n['content'] ?? '',
                                  style: TextStyle(fontSize: 13, color: Colors.grey.shade700, height: 1.4),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Published by: ${n['publisher_name'] ?? 'Principal Office'}',
                                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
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
