import '../core/responsive_layout.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_pull_refresh.dart';
import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/app_shell.dart';
import '../widgets/academic_page.dart';
import '../widgets/eduflow_paginator.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../widgets/submissions_grading.dart';
import '../widgets/submit_work_form.dart';
import '../state/auth_provider.dart';
import '../widgets/assignment_form.dart';
import '../core/friendly_error.dart';
import '../core/constants.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_illustrations.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/record_feedback_motion.dart';

class AssignmentsScreen extends StatefulWidget {
  const AssignmentsScreen({super.key});

  @override
  State<AssignmentsScreen> createState() => _AssignmentsScreenState();
}

class _AssignmentsScreenState extends State<AssignmentsScreen> {
  List<dynamic> _assignments = [];
  bool _isLoading = true;
  String? _error;
  bool _requiresSignIn = false;
  String _query = '';
  int _page = 0, _pageSize = 20;
  final _searchController = TextEditingController();
  final _revisions = <Object, int>{};
  Object? _removing;
  String _selectedFilter = 'All'; // 'All', 'Pending', 'Completed'

  @override
  void initState() {
    super.initState();
    _loadAssignments();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAssignments() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _requiresSignIn = false;
    });
    try {
      final res = await ApiService().get('/assignments');
      if (!mounted) return;
      setState(() {
        _assignments = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _requiresSignIn = e is ApiException && e.statusCode == 401;
        _isLoading = false;
      });
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    EduFlowToast.show(context, msg);
  }

  bool _mayChange(Map<String, dynamic>? a) {
    final auth = context.read<AuthProvider>();
    return auth.hasPermission('assignments.create') &&
        (a == null ||
            a['teacher_id'] == auth.user?.id ||
            auth.hasPermission('settings.manage'));
  }

  Future<bool> _saveAssignment({Map<String, dynamic>? existing}) async {
    if (!_mayChange(existing)) return false;
    try {
      final classes = await ApiService().get('/classes');
      final subjects = await ApiService().get('/subjects');
      if (!mounted) return false;
      final values = await showAssignmentForm(
        context,
        classes: classes is List ? classes : [],
        subjects: subjects is List ? subjects : [],
        initial: existing,
      );
      if (values == null || !mounted || !_mayChange(existing)) return false;
      if (existing == null) {
        await ApiService().post('/assignments', values);
      } else {
        await ApiService().put('/assignments/${existing['id']}', values);
        if (!mounted) return false;
        final id = existing['id'];
        if (id != null) _revisions[id] = (_revisions[id] ?? 0) + 1;
      }
      _toast(existing == null ? 'Assignment published' : 'Assignment saved');
      await _loadAssignments();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _deleteAssignment(Map<String, dynamic> a) async {
    if (!_mayChange(a)) return false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete assignment?'),
        content: Text('Delete "${a['title']}"? This cannot be undone.'),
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
    if (ok != true || !mounted || !_mayChange(a)) return false;
    try {
      await ApiService().delete('/assignments/${a['id']}');
      if (!mounted) return false;
      setState(() => _removing = a['id']);
      await Future<void>.delayed(RecordFeedbackMotion.removalDelay(context));
      if (!mounted) return false;
      setState(() {
        _assignments.removeWhere((row) => row['id'] == a['id']);
        _removing = null;
      });
      _toast('Assignment deleted');
      await _loadAssignments();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  bool _canSubmit() {
    final auth = context.read<AuthProvider>();
    if (!auth.hasPermission('assignments.submit')) return false;
    final user = auth.user;
    // No authenticated user normally has zero permissions; injected permission-only
    // test providers lack a profile. Real profiles must be a student.
    return user == null
        ? !auth.hasPermission('assignments.grade') &&
            !auth.hasPermission('settings.manage')
        : user.userType.toLowerCase() == 'student' && user.roleKey != 'owner';
  }

  Future<void> _submitWork(Map<String, dynamic> a) async {
    if (!_canSubmit()) return;
    final body = await showSubmitWorkForm(context, title: '${a['title']}');
    if (body == null || !mounted || !_canSubmit()) return;
    try {
      await ApiService().post('/assignments/${a['id']}/submit', body);
      if (mounted) {
        _toast('Work submitted.');
      }
    } catch (e) {
      if (mounted) {
        _toast(friendlyError(e));
      }
    }
  }

  Future<void> _openSubmissions(Map<String, dynamic> a) async {
    if (!context.read<AuthProvider>().hasPermission('assignments.grade'))
      return;
    final max = num.tryParse('${a['max_marks']}');
    if (max == null || !max.isFinite || max <= 0) {
      _toast('Maximum marks unavailable.');
      return;
    }
    try {
      final subs =
          await ApiService().get('/assignments/${a['id']}/submissions');
      if (!mounted ||
          !context.read<AuthProvider>().hasPermission('assignments.grade'))
        return;
      await showSubmissionsDialog(context,
          title: '${a['title']}: submissions',
          maxMarks: max.toDouble(),
          submissions: subs is List ? subs : [],
          canGrade: true, onGrade: (detail, picked) async {
        if (!mounted ||
            !context.read<AuthProvider>().hasPermission('assignments.grade') ||
            picked['id'] == null) return null;
        final body = await showGradeSubmissionForm(detail,
            maxMarks: max.toDouble(),
            current: picked,
            assignmentTitle: '${a['title']}');
        if (body == null ||
            !mounted ||
            !context.read<AuthProvider>().hasPermission('assignments.grade'))
          return null;
        try {
          await ApiService()
              .put('/assignments/submissions/${picked['id']}/grade', body);
          _toast('Grade saved.');
          return body;
        } catch (e) {
          _toast(friendlyError(e));
          return null;
        }
      });
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _openAssignmentDetail(Map<String, dynamic> assignment) async {
    final auth = context.read<AuthProvider>();
    final canGrade = auth.hasPermission('assignments.grade');
    final canSubmit = _canSubmit();
    final title = (assignment['title'] ?? 'Assignment').toString();
    final canChange = assignment['id'] != null && _mayChange(assignment);
    final action = await openAcademicPage<String>(
        context,
        (ctx) => AcademicPage(
                title: title,
                subtitle: 'Assignment details',
                actions: [
                  if (canChange) ...[
                    IconButton(
                        tooltip: 'Edit assignment record',
                        icon: const EduFlowIcon(Icons.edit_outlined),
                        onPressed: () async {
                          final changed =
                              await _saveAssignment(existing: assignment);
                          if (changed && ctx.mounted) Navigator.pop(ctx);
                        }),
                    IconButton(
                        tooltip: 'Delete assignment record',
                        icon: EduFlowIcon(Icons.delete_outline,
                            color: Theme.of(ctx).colorScheme.error),
                        onPressed: () async {
                          final changed = await _deleteAssignment(assignment);
                          if (changed && ctx.mounted) Navigator.pop(ctx);
                        }),
                  ],
                ],
                children: [
                  LayoutBuilder(builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 480;
                    final facts = [
                      AcademicFact(
                          'Class',
                          (assignment['class_name'] ?? 'Not specified')
                              .toString()),
                      AcademicFact(
                          'Subject',
                          (assignment['subject_name'] ?? 'Not specified')
                              .toString()),
                      AcademicFact(
                          'Due date',
                          (assignment['due_date'] ?? 'Not specified')
                              .toString()),
                      AcademicFact(
                          'Maximum marks',
                          (assignment['max_marks'] ?? 'Not specified')
                              .toString()),
                    ];
                    return Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                        child: Wrap(
                          spacing: 16,
                          children: [
                            for (final fact in facts)
                              SizedBox(
                                width: wide
                                    ? (constraints.maxWidth - 48) / 2
                                    : constraints.maxWidth,
                                child: fact,
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 20),
                  Text('Instructions',
                      style: Theme.of(ctx).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                          (assignment['description'] ?? '')
                                  .toString()
                                  .trim()
                                  .isEmpty
                              ? 'No instructions provided.'
                              : assignment['description'].toString(),
                          style: Theme.of(ctx).textTheme.bodyLarge),
                    ),
                  ),
                  if (canGrade) ...[
                    const SizedBox(height: 20),
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: LayoutBuilder(builder: (context, constraints) {
                          final count = assignment['submissions_count'];
                          final summary = AcademicFact(
                              'Submissions',
                              count == null
                                  ? 'Not available'
                                  : count.toString());
                          final button = FilledButton.icon(
                              onPressed: () => _openSubmissions(assignment),
                              icon:
                                  const EduFlowIcon(Icons.assignment_outlined),
                              label: const Text('View submissions'));
                          if (constraints.maxWidth >= 400) {
                            return Row(
                                children: [Expanded(child: summary), button]);
                          }
                          return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [summary, button]);
                        }),
                      ),
                    ),
                  ],
                  if (canSubmit) ...[
                    const SizedBox(height: 16),
                    Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                            onPressed: () => _submitWork(assignment),
                            icon: const EduFlowIcon(Icons.upload_file_outlined),
                            label: const Text('My work / Submit work'))),
                  ],
                ]));
    if (!mounted) return;
    if (action == 'edit') await _saveAssignment(existing: assignment);
    if (action == 'delete') await _deleteAssignment(assignment);
  }

  List<dynamic> get _filteredAssignments {
    final q = _query.trim().toLowerCase();
    return _assignments.whereType<Map>().where((a) {
      final count =
          a['submissions_count'] is num ? a['submissions_count'] as num : 0;
      final matchesFilter = _selectedFilter == 'All' ||
          (_selectedFilter == 'Completed' ? count > 0 : count == 0);
      return matchesFilter &&
          (q.isEmpty ||
              [a['title'], a['class_name'], a['subject_name'], a['description']]
                  .any((value) =>
                      value?.toString().toLowerCase().contains(q) == true));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canCreate = auth.hasPermission('assignments.create');
    final canGradeSubs = auth.hasPermission('assignments.grade');
    final myId = auth.user?.id;
    final isAdmin = auth.hasPermission('settings.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final filtered = _filteredAssignments;
    final page = _page
        .clamp(0, filtered.isEmpty ? 0 : (filtered.length - 1) ~/ _pageSize)
        .toInt();
    final displayedList =
        filtered.skip(page * _pageSize).take(_pageSize).toList();

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      floatingActionButtonLocation: const EduFlowBoundedFabLocation(1120),
      floatingActionButton: canCreate
          ? EduFlowAdaptiveFab(
              onPressed: () => _saveAssignment(),
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add assignment'),
            )
          : null,
      body: EduFlowPullRefresh(
        onRefresh: _loadAssignments,
        child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: EduFlowResponsive.directoryMaxWidth),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16, 14, 16,
                    AppShell.floatingFabPadding(context, hasFab: canCreate)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_isLoading) ...[
                      const LinearProgressIndicator(minHeight: 2),
                      const SizedBox(height: 12),
                    ],
                    if (_error != null) ...[
                      ApiErrorNotice(
                        message: _error!,
                        onRetry: _loadAssignments,
                        requiresSignIn: _requiresSignIn,
                      ),
                      const SizedBox(height: 12),
                    ],
                    RoundedExpandableSearch(
                        key: const ValueKey('assignment-search'),
                        hintText: 'Search assignments',
                        tooltip: 'Search assignments',
                        initiallyExpanded: true,
                        controller: _searchController,
                        onChanged: (q) => setState(() {
                              _query = q;
                              _page = 0;
                            })),
                    const SizedBox(height: 8),
                    // Filter Tabs (All, Pending, Completed)
                    EduFlowFilterMenu<String>(
                      items: const ['All', 'Pending', 'Completed'],
                      selectedItem: _selectedFilter,
                      labelBuilder: (s) => s,
                      onSelected: (val) => setState(() {
                        _selectedFilter = val;
                        _page = 0;
                      }),
                    ),
                    const SizedBox(height: 16),

                    Row(children: [
                      Expanded(
                          child: Text('${filtered.length} assignments',
                              style: Theme.of(context).textTheme.labelLarge)),
                    ]),
                    // Assignment List
                    if (displayedList.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 36),
                        child: Center(
                          child: Column(
                            children: [
                              EduFlowIcon(Icons.assignment_outlined,
                                  size: 48, color: Colors.grey.shade400),
                              const SizedBox(height: 10),
                              Text(
                                  _query.trim().isNotEmpty
                                      ? 'No matching assignments.'
                                      : 'No assignments in this category.',
                                  style:
                                      TextStyle(color: Colors.grey.shade500)),
                            ],
                          ),
                        ),
                      )
                    else
                      EduFlowModuleListView.separated(
                        adaptiveDirectory: true,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: displayedList.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final a = displayedList[i] as Map<String, dynamic>;
                          final canChange =
                              canCreate && (a['teacher_id'] == myId || isAdmin);
                          final title = a['title'] ?? 'Assignment';
                          final className =
                              a['class_name'] ?? 'Class not specified';
                          final due = DateTime.tryParse('${a['due_date']}');
                          final dueDateStr = due == null
                              ? 'No due date'
                              : DateFormat('MMM d, yyyy').format(due);

                          // Dynamic icon color & styling
                          final iconBgs = [
                            const Color(0xFFE0F2FE),
                            const Color(0xFFE8F8F0),
                            const Color(0xFFFFF7ED),
                          ];
                          final iconColors = [
                            const Color(0xFF0284C7),
                            const Color(0xFF10B981),
                            const Color(0xFFF59E0B),
                          ];
                          final icons = [
                            Icons.description_rounded,
                            Icons.science_rounded,
                            Icons.menu_book_rounded,
                          ];
                          final colorIndex = i % iconBgs.length;

                          return RecordFeedbackMotion(
                              key: ValueKey('assignment-${a['id']}'),
                              shineRevision: _revisions[a['id']] ?? 0,
                              removing:
                                  _removing != null && _removing == a['id'],
                              child: EduFlowCard(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 12),
                                onTap: () => _openAssignmentDetail(a),
                                child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                              color: iconBgs[colorIndex],
                                              borderRadius:
                                                  BorderRadius.circular(10)),
                                          child: EduFlowIcon(icons[colorIndex],
                                              color: iconColors[colorIndex],
                                              size: 20)),
                                      const SizedBox(width: 10),
                                      Expanded(
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                            Text('$title',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w700),
                                                maxLines: 2,
                                                overflow:
                                                    TextOverflow.ellipsis),
                                            const SizedBox(height: 3),
                                            Text('$className · $dueDateStr',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                                maxLines: 2,
                                                overflow:
                                                    TextOverflow.ellipsis),
                                            if (canGradeSubs)
                                              Text(
                                                  '${a['submissions_count'] ?? 0} submissions',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelSmall),
                                          ])),
                                      if (canChange)
                                        PopupMenuButton<String>(
                                          tooltip: 'Assignment actions',
                                          icon: const EduFlowIcon(
                                              Icons.more_vert_rounded,
                                              size: 22),
                                          onSelected: (action) {
                                            if (action == 'edit')
                                              _saveAssignment(existing: a);
                                            if (action == 'delete')
                                              _deleteAssignment(a);
                                          },
                                          itemBuilder: (_) => const [
                                            PopupMenuItem(
                                                value: 'edit',
                                                child: EduFlowActionLabel(
                                                    icon: Icons.edit_outlined,
                                                    label: 'Edit assignment')),
                                            PopupMenuItem(
                                                value: 'delete',
                                                child: EduFlowActionLabel(
                                                    icon: Icons.delete_outline,
                                                    label:
                                                        'Delete assignment')),
                                          ],
                                        )
                                      else
                                        const EduFlowIcon(
                                            Icons.chevron_right_rounded,
                                            size: 20),
                                    ]),
                              ));
                        },
                      ),
                    if (filtered.isNotEmpty)
                      EduFlowPaginator(
                          totalItems: filtered.length,
                          page: page,
                          pageSize: _pageSize,
                          onPageChanged: (p) => setState(() => _page = p),
                          onPageSizeChanged: (n) => setState(() {
                                _pageSize = n;
                                _page = 0;
                              })),
                    const SizedBox(height: 20),

                    // Motivational Banner Card (Matching Figma "Submit Homework On Time")
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 16),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1B242E)
                            : const Color(0xFFE8F0FC),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color:
                              const Color(0xFF174EAF).withValues(alpha: 0.15),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Submit Homework\nOn Time',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF152238),
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Stay on Track for Success',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Notebook3DIllustration(size: 70),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )),
      ),
    );
  }
}
