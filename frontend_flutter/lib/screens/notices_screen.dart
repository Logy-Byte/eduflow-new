import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../widgets/notice_form.dart';
import '../widgets/notice_share.dart';
import '../core/friendly_error.dart';
import '../widgets/notice_share.dart';
import '../widgets/eduflow_toast.dart';
import '../core/constants.dart';
import '../widgets/eduflow_ui_components.dart';

class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key});

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  List<dynamic> _notices = [];
  bool _isLoading = true;
  String _selectedFilter = 'All'; // 'All', 'General', 'Events', 'Exam'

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
    EduFlowToast.show(context, msg);
  }

  Future<void> _deleteNotice(Map<String, dynamic> n) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete notice?'),
        content: Text('Delete "${n['title']}"? It disappears for everyone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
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

  Future<void> _showPublishNoticeDialog({Map<String, dynamic>? existing}) async {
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

  List<dynamic> get _filteredNotices {
    if (_selectedFilter == 'All') return _notices;
    final f = _selectedFilter.toLowerCase();
    return _notices.where((n) {
      final priority = (n['priority'] ?? '').toString().toLowerCase();
      final title = (n['title'] ?? '').toString().toLowerCase();
      if (f == 'events') {
        return priority == 'event' || title.contains('event') || title.contains('annual') || title.contains('celebration');
      }
      if (f == 'exam') {
        return priority == 'exam' || title.contains('exam') || title.contains('schedule');
      }
      // General
      return priority == 'normal' || priority == 'general' || (!title.contains('exam') && !title.contains('event'));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canPublish = auth.hasPermission('notices.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final displayedList = _filteredNotices;

    return Scaffold(
      backgroundColor: isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      floatingActionButton: canPublish
          ? FloatingActionButton.extended(
              onPressed: _showPublishNoticeDialog,
              icon: const Icon(Icons.add),
              label: const Text('Add notice'),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Filter Tabs (All, General, Events, Exam)
                      EduFlowFilterTabs<String>(
                        items: const ['All', 'General', 'Events', 'Exam'],
                        selectedItem: _selectedFilter,
                        labelBuilder: (s) => s,
                        onSelected: (val) => setState(() => _selectedFilter = val),
                      ),
                      const SizedBox(height: 16),

                      // Notice Cards List
                      if (displayedList.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 36),
                          child: Center(
                            child: Column(
                              children: [
                                Icon(Icons.campaign_outlined, size: 48, color: Colors.grey.shade400),
                                const SizedBox(height: 10),
                                Text('No announcements found.', style: TextStyle(color: Colors.grey.shade500)),
                              ],
                            ),
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: displayedList.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final n = displayedList[i] as Map<String, dynamic>;
                            final title = n['title'] ?? 'Notice';
                            final content = n['content'] ?? '';
                            final dateStr = n['created_at'] != null
                                ? DateFormat('MMM d, yyyy').format(DateTime.tryParse(n['created_at'].toString()) ?? DateTime.now())
                                : 'Nov 18, 2025';

                            // Category pill & icon based on content/priority
                            final lowerTitle = title.toLowerCase();
                            final isExam = lowerTitle.contains('exam') || lowerTitle.contains('test');
                            final isEvent = lowerTitle.contains('event') || lowerTitle.contains('celebration') || lowerTitle.contains('annual');

                            Color iconBg = const Color(0xFFFEF3C7);
                            Color iconColor = const Color(0xFFF59E0B);
                            IconData iconData = Icons.warning_amber_rounded;
                            String tag = 'General';

                            if (isEvent) {
                              iconBg = const Color(0xFFF0EDFF);
                              iconColor = const Color(0xFF6B51FF);
                              iconData = Icons.campaign_rounded;
                              tag = 'Event';
                            } else if (isExam) {
                              iconBg = const Color(0xFFE0F2FE);
                              iconColor = const Color(0xFF0284C7);
                              iconData = Icons.info_outline_rounded;
                              tag = 'Exam';
                            }

                            return EduFlowCard(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: iconBg,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(iconData, color: iconColor, size: 22),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                            color: isDark ? Colors.white : const Color(0xFF1E1B4B),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          content,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey.shade600,
                                            height: 1.3,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          dateStr,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey.shade400,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      if (tag == 'Event')
                                        EduFlowStatusBadge.event(label: 'Event')
                                      else if (tag == 'Exam')
                                        EduFlowStatusBadge.exam(label: 'Exam')
                                      else
                                        EduFlowStatusBadge.general(label: 'General'),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: 'Share to WhatsApp',
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(),
                                            icon: const Icon(Icons.share_outlined, size: 16),
                                            onPressed: () async {
                                              final ok = await shareNoticeToWhatsApp(n);
                                              if (!ok && context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  const SnackBar(
                                                    content: Text('Could not open WhatsApp.'),
                                                  ),
                                                );
                                              }
                                            },
                                          ),
                                          if (canPublish)
                                            PopupMenuButton<String>(
                                              padding: EdgeInsets.zero,
                                              icon: const Icon(Icons.more_vert, size: 16),
                                              onSelected: (v) => v == 'edit'
                                                  ? _showPublishNoticeDialog(existing: n)
                                                  : _deleteNotice(n),
                                              itemBuilder: (_) => const [
                                                PopupMenuItem(value: 'edit', child: Text('Edit')),
                                                PopupMenuItem(value: 'delete', child: Text('Delete')),
                                              ],
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
    );
  }
}
