import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../widgets/notice_form.dart';
import '../widgets/notice_share.dart';
import '../core/friendly_error.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/api_error_notice.dart';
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
  String? _loadError;
  String _query = '';
  String _selectedFilter = 'All'; // 'All', 'General', 'Events', 'Exam'

  int _page = 0, _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _loadNotices();
  }

  Future<void> _loadNotices() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final res = await ApiService().get('/notices');
      if (!mounted) return;
      setState(() {
        _notices = res is List ? res : [];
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

  List<dynamic> get _filteredNotices {
    final q = _query.trim().toLowerCase();
    final matches = _notices
        .whereType<Map>()
        .where((n) =>
            q.isEmpty ||
            [n['title'], n['content'], n['priority']]
                .any((v) => v?.toString().toLowerCase().contains(q) == true))
        .toList();
    if (_selectedFilter == 'All') return matches;
    final f = _selectedFilter.toLowerCase();
    return matches.where((n) {
      final priority = (n['priority'] ?? '').toString().toLowerCase();
      final title = (n['title'] ?? '').toString().toLowerCase();
      if (f == 'events') {
        return priority == 'event' ||
            title.contains('event') ||
            title.contains('annual') ||
            title.contains('celebration');
      }
      if (f == 'exam') {
        return priority == 'exam' ||
            title.contains('exam') ||
            title.contains('schedule');
      }
      // General
      return priority == 'normal' ||
          priority == 'general' ||
          (!title.contains('exam') && !title.contains('event'));
    }).toList();
  }

  Future<void> _noticeDetails(
      Map<String, dynamic> notice, bool canManage, String date) async {
    final action = await showReadOnlyRecord(context,
        heading: 'Notice details',
        title: '${notice['title'] ?? 'Notice'}',
        icon: Icons.campaign_outlined,
        fields: {
          'Announcement': notice['content'],
          'Date': date,
          'Priority': notice['priority'],
          if (notice['target_audience'] != null)
            'Audience': notice['target_audience']
        },
        canEdit: canManage,
        canDelete: canManage);
    if (!mounted) return;
    if (action == RecordPageAction.edit)
      await _showPublishNoticeDialog(existing: notice);
    if (action == RecordPageAction.delete) await _deleteNotice(notice);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canPublish = auth.hasPermission('notices.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final displayedList = _filteredNotices;
    final currentPage = _page.clamp(
        0, displayedList.isEmpty ? 0 : (displayedList.length - 1) ~/ _pageSize);
    final pageRows =
        displayedList.skip(currentPage * _pageSize).take(_pageSize).toList();

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      floatingActionButton: canPublish
          ? EduFlowAdaptiveFab(
              onPressed: _showPublishNoticeDialog,
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add notice'),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: ApiErrorNotice(
                      message: _loadError!, onRetry: _loadNotices))
              : SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(16, 14, 16,
                      AppShell.floatingFabPadding(context, hasFab: canPublish)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      EduFlowCard(
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: .10),
                                  borderRadius: BorderRadius.circular(10)),
                              child: EduFlowIcon(Icons.campaign_outlined,
                                  size: 20,
                                  color:
                                      Theme.of(context).colorScheme.primary)),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text('Announcements',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                            fontWeight: FontWeight.w700)),
                                const SizedBox(height: 3),
                                Text('${displayedList.length} matching notices',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant))
                              ]))
                        ]),
                      ),
                      const SizedBox(height: 10),
                      // Filter Tabs (All, General, Events, Exam)
                      EduFlowFilterMenu<String>(
                        items: const ['All', 'General', 'Events', 'Exam'],
                        selectedItem: _selectedFilter,
                        labelBuilder: (s) => s,
                        onSelected: (val) => setState(() {
                          _selectedFilter = val;
                          _page = 0;
                        }),
                      ),
                      const SizedBox(height: 16),

                      RoundedExpandableSearch(
                          key: const ValueKey('notice-search'),
                          initiallyExpanded: true,
                          hintText: 'Search announcements',
                          tooltip: 'Search notices',
                          onChanged: (q) => setState(() {
                                _query = q;
                                _page = 0;
                              })),
                      const SizedBox(height: 10),

                      // Notice Cards List
                      if (displayedList.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 36),
                          child: Center(
                            child: Column(
                              children: [
                                EduFlowIcon(Icons.campaign_outlined,
                                    size: 48, color: Colors.grey.shade400),
                                const SizedBox(height: 10),
                                Text('No announcements found.',
                                    style:
                                        TextStyle(color: Colors.grey.shade500)),
                              ],
                            ),
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: pageRows.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final n =
                                Map<String, dynamic>.from(pageRows[i] as Map);
                            final title = n['title'] ?? 'Notice';
                            final content = n['content'] ?? '';
                            final parsedDate =
                                DateTime.tryParse('${n['created_at'] ?? ''}');
                            final dateStr = parsedDate == null
                                ? 'Date unavailable'
                                : DateFormat('MMM d, yyyy').format(parsedDate);

                            // Category pill & icon based on content/priority
                            final lowerTitle = title.toLowerCase();
                            final isExam = lowerTitle.contains('exam') ||
                                lowerTitle.contains('test');
                            final isEvent = lowerTitle.contains('event') ||
                                lowerTitle.contains('celebration') ||
                                lowerTitle.contains('annual');

                            Color iconBg = const Color(0xFFFEF3C7);
                            Color iconColor = const Color(0xFFF59E0B);
                            IconData iconData = Icons.warning_amber_rounded;
                            String tag = 'General';

                            if (isEvent) {
                              iconBg = const Color(0xFFE9F1FC);
                              iconColor = const Color(0xFF2563D8);
                              iconData = Icons.campaign_rounded;
                              tag = 'Event';
                            } else if (isExam) {
                              iconBg = const Color(0xFFE0F2FE);
                              iconColor = const Color(0xFF0284C7);
                              iconData = Icons.info_outline_rounded;
                              tag = 'Exam';
                            }

                            return EduFlowCard(
                              onTap: () =>
                                  _noticeDetails(n, canPublish, dateStr),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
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
                                    child: EduFlowIcon(iconData,
                                        color: iconColor, size: 22),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                            color: isDark
                                                ? Colors.white
                                                : const Color(0xFF152238),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          content,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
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
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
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
                                        EduFlowStatusBadge.general(
                                            label: 'General'),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: 'Share to WhatsApp',
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(),
                                            icon: const EduFlowIcon(
                                                Icons.share_outlined,
                                                size: 16),
                                            onPressed: () async {
                                              final ok =
                                                  await shareNoticeToWhatsApp(
                                                      n);
                                              if (!ok && context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                        'Could not open WhatsApp.'),
                                                  ),
                                                );
                                              }
                                            },
                                          ),
                                          if (canPublish)
                                            PopupMenuButton<String>(
                                              padding: EdgeInsets.zero,
                                              icon: const EduFlowIcon(
                                                  Icons.more_vert,
                                                  size: 16),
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
                                ],
                              ),
                            );
                          },
                        ),
                      if (displayedList.length > 10)
                        EduFlowPaginator(
                            totalItems: displayedList.length,
                            page: currentPage,
                            pageSize: _pageSize,
                            onPageChanged: (v) => setState(() => _page = v),
                            onPageSizeChanged: (v) => setState(() {
                                  _pageSize = v;
                                  _page = 0;
                                })),
                    ],
                  ),
                ),
    );
  }
}
