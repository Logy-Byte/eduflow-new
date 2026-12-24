import '../core/responsive_layout.dart';
import '../widgets/eduflow_record_title.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_pull_refresh.dart';
import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/eduflow_module_scaffold.dart';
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
  final _searchController = TextEditingController();
  String _selectedFilter = 'All'; // 'All', 'General', 'Events', 'Exam'

  int _page = 0, _pageSize = 20;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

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

  Future<bool> _deleteNotice(Map<String, dynamic> n) async {
    if (!context.read<AuthProvider>().hasPermission('notices.manage'))
      return false;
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
            child: const EduFlowActionLabel(
                icon: Icons.delete_outline, label: 'Delete'),
          ),
        ],
      ),
    );
    if (ok != true ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('notices.manage'))
      return false;
    try {
      await ApiService().delete('/notices/${n['id']}');
      _toast('Notice deleted');
      await _loadNotices();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _showPublishNoticeDialog(
      {Map<String, dynamic>? existing}) async {
    if (!context.read<AuthProvider>().hasPermission('notices.manage'))
      return false;
    final body = await showNoticeForm(context, initial: existing);
    if (body == null ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('notices.manage'))
      return false;
    try {
      if (existing == null) {
        await ApiService().post('/notices', body);
      } else {
        await ApiService().put('/notices/${existing['id']}', body);
      }
      _toast(existing == null ? 'Notice published' : 'Notice saved');
      await _loadNotices();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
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
    await showReadOnlyRecord(context,
        heading: 'Notice details',
        titleHeroTag: notice['id'] == null ? null : 'notice-${notice['id']}',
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
        canDelete: canManage,
        onEdit:
            canManage ? () => _showPublishNoticeDialog(existing: notice) : null,
        onDelete: canManage ? () => _deleteNotice(notice) : null);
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
      floatingActionButtonLocation: const EduFlowBoundedFabLocation(1240),
      floatingActionButton: canPublish
          ? EduFlowAdaptiveFab(
              onPressed: _showPublishNoticeDialog,
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add notice'),
            )
          : null,
      body: EduFlowPullRefresh(
        onRefresh: _loadNotices,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: EduFlowResponsive.directoryMaxWidth),
            child: SizedBox(
              width: double.infinity,
              height: double.infinity,
              child: _isLoading
                  ? const Center(child: EduFlowLoadingIndicator())
                  : _loadError != null
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: ApiErrorNotice(
                              message: _loadError!, onRetry: _loadNotices))
                      : SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(
                              16,
                              14,
                              16,
                              AppShell.floatingFabPadding(context,
                                  hasFab: canPublish)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              RoundedExpandableSearch(
                                  key: const ValueKey('notice-search'),
                                  controller: _searchController,
                                  initiallyExpanded: true,
                                  hintText: 'Search announcements',
                                  tooltip: 'Search notices',
                                  onChanged: (q) => setState(() {
                                        _query = q;
                                        _page = 0;
                                      })),
                              const SizedBox(height: 10),
                              Text('${displayedList.length} matching notices',
                                  style: Theme.of(context).textTheme.bodySmall),
                              const SizedBox(height: 10),
                              // Filter Tabs (All, General, Events, Exam)
                              EduFlowFilterMenu<String>(
                                items: const [
                                  'All',
                                  'General',
                                  'Events',
                                  'Exam'
                                ],
                                selectedItem: _selectedFilter,
                                labelBuilder: (s) => s,
                                onSelected: (val) => setState(() {
                                  _selectedFilter = val;
                                  _page = 0;
                                }),
                              ),
                              const SizedBox(height: 16),

                              // Notice Cards List
                              if (displayedList.isEmpty)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 36),
                                  child: Center(
                                    child: Column(
                                      children: [
                                        EduFlowIcon(Icons.campaign_outlined,
                                            size: 48,
                                            color: Colors.grey.shade400),
                                        const SizedBox(height: 10),
                                        Text('No announcements found.',
                                            style: TextStyle(
                                                color: Colors.grey.shade500)),
                                      ],
                                    ),
                                  ),
                                )
                              else
                                EduFlowModuleListView.separated(
                                  adaptiveDirectory: true,
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: pageRows.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, i) {
                                    final n = Map<String, dynamic>.from(
                                        pageRows[i] as Map);
                                    final title = n['title'] ?? 'Notice';
                                    final parsedDate = DateTime.tryParse(
                                        '${n['created_at'] ?? ''}');
                                    final dateStr = parsedDate == null
                                        ? 'Date unavailable'
                                        : DateFormat('MMM d, yyyy')
                                            .format(parsedDate);

                                    // Category pill & icon based on content/priority
                                    final lowerTitle = title.toLowerCase();
                                    final isExam =
                                        lowerTitle.contains('exam') ||
                                            lowerTitle.contains('test');
                                    final isEvent = lowerTitle
                                            .contains('event') ||
                                        lowerTitle.contains('celebration') ||
                                        lowerTitle.contains('annual');

                                    Color iconBg = const Color(0xFFFEF3C7);
                                    Color iconColor = const Color(0xFFF59E0B);
                                    IconData iconData = Icons.campaign_outlined;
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
                                      onTap: () => _noticeDetails(
                                          n, canPublish, dateStr),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 8),
                                      child: Row(children: [
                                        CircleAvatar(
                                            radius: 20,
                                            backgroundColor: iconBg,
                                            child: EduFlowIcon(iconData,
                                                color: iconColor, size: 20)),
                                        const SizedBox(width: 10),
                                        Expanded(
                                            child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                              EduFlowRecordTitle(
                                                  title: title,
                                                  tag: n['id'] == null
                                                      ? null
                                                      : 'notice-${n['id']}',
                                                  maxLines: 2,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleSmall!
                                                      .copyWith(
                                                          fontWeight:
                                                              FontWeight.w700)),
                                              Text(
                                                  [
                                                    dateStr,
                                                    if (n['priority'] ==
                                                        'urgent')
                                                      'Urgent',
                                                    if (n['priority'] == 'high')
                                                      'High priority'
                                                  ].join(' · '),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall),
                                              if (tag == 'Event')
                                                EduFlowStatusBadge.event(
                                                    label: 'Event')
                                              else if (tag == 'Exam')
                                                EduFlowStatusBadge.exam(
                                                    label: 'Exam')
                                              else
                                                EduFlowStatusBadge.general(
                                                    label: 'General'),
                                            ])),
                                        PopupMenuButton<String>(
                                          tooltip: 'Notice actions',
                                          icon: const EduFlowIcon(
                                              Icons.more_vert_rounded,
                                              size: 22),
                                          onSelected: (v) async {
                                            if (v == 'share') {
                                              final ok =
                                                  await shareNoticeToWhatsApp(
                                                      n);
                                              if (!ok && context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(const SnackBar(
                                                        content: Text(
                                                            'Could not open WhatsApp.')));
                                              }
                                            } else if (v == 'edit') {
                                              await _showPublishNoticeDialog(
                                                  existing: n);
                                            } else if (v == 'delete') {
                                              await _deleteNotice(n);
                                            }
                                          },
                                          itemBuilder: (_) => [
                                            const PopupMenuItem(
                                                value: 'share',
                                                child: EduFlowActionLabel(
                                                    icon: Icons.share_outlined,
                                                    label:
                                                        'Share to WhatsApp')),
                                            if (canPublish) ...[
                                              const PopupMenuItem(
                                                  value: 'edit',
                                                  child: EduFlowActionLabel(
                                                      icon: Icons.edit_outlined,
                                                      label: 'Edit')),
                                              const PopupMenuItem(
                                                  value: 'delete',
                                                  child: EduFlowActionLabel(
                                                      icon:
                                                          Icons.delete_outline,
                                                      label: 'Delete')),
                                            ],
                                          ],
                                        ),
                                      ]),
                                    );
                                  },
                                ),
                              if (displayedList.length > 10)
                                EduFlowPaginator(
                                    totalItems: displayedList.length,
                                    page: currentPage,
                                    pageSize: _pageSize,
                                    onPageChanged: (v) =>
                                        setState(() => _page = v),
                                    onPageSizeChanged: (v) => setState(() {
                                          _pageSize = v;
                                          _page = 0;
                                        })),
                            ],
                          ),
                        ),
            ),
          ),
        ),
      ),
    );
  }
}
