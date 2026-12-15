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
  String _selectedFilter = 'All'; // 'All', 'Pending', 'Completed'

  @override
  void initState() {
    super.initState();
    _loadAssignments();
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

  Future<void> _saveAssignment({Map<String, dynamic>? existing}) async {
    try {
      final classes = await ApiService().get('/classes');
      final subjects = await ApiService().get('/subjects');
      if (!mounted) return;
      final values = await showAssignmentForm(
        context,
        classes: classes is List ? classes : [],
        subjects: subjects is List ? subjects : [],
        initial: existing,
      );
      if (values == null) return;
      if (existing == null) {
        await ApiService().post('/assignments', values);
      } else {
        await ApiService().put('/assignments/${existing['id']}', values);
      }
      _toast(existing == null ? 'Assignment published' : 'Assignment saved');
      await _loadAssignments();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _deleteAssignment(Map<String, dynamic> a) async {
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
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().delete('/assignments/${a['id']}');
      _toast('Assignment deleted');
      await _loadAssignments();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _submitWork(Map<String, dynamic> a) async {
    final body = await showSubmitWorkForm(context, title: '${a['title']}');
    if (body == null) return;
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
    final canGrade =
        context.read<AuthProvider>().hasPermission('assignments.grade');
    final max = ((a['max_marks'] ?? 100) as num).toDouble();
    try {
      while (mounted) {
        final subs =
            await ApiService().get('/assignments/${a['id']}/submissions');
        if (!mounted) return;
        final picked = await showSubmissionsDialog(
          context,
          title: '${a['title']}: submissions',
          maxMarks: max,
          submissions: subs is List ? subs : [],
          canGrade: canGrade,
        );
        if (picked == null || !mounted) return;
        final body = await showGradeSubmissionForm(context,
            maxMarks: max, current: picked);
        if (body == null) continue;
        await ApiService()
            .put('/assignments/submissions/${picked['id']}/grade', body);
        if (!mounted) return;
        _toast('Grade saved.');
      }
    } catch (e) {
      if (mounted) {
        _toast(friendlyError(e));
      }
    }
  }

  List<dynamic> get _filteredAssignments {
    if (_selectedFilter == 'All') return _assignments;
    if (_selectedFilter == 'Completed') {
      return _assignments
          .where((a) => (a['submissions_count'] ?? 0) > 0)
          .toList();
    }
    // Pending
    return _assignments
        .where((a) => (a['submissions_count'] ?? 0) == 0)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canCreate = auth.hasPermission('assignments.create');
    final canGradeSubs = auth.hasPermission('assignments.grade');
    final canSubmit = auth.hasPermission('assignments.submit');
    final myId = auth.user?.id;
    final isAdmin = auth.hasPermission('settings.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final displayedList = _filteredAssignments;

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: () => _saveAssignment(),
              icon: const Icon(Icons.add),
              label: const Text('Add assignment'),
            )
          : null,
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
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
                // Filter Tabs (All, Pending, Completed)
                EduFlowFilterTabs<String>(
                  items: const ['All', 'Pending', 'Completed'],
                  selectedItem: _selectedFilter,
                  labelBuilder: (s) => s,
                  onSelected: (val) => setState(() => _selectedFilter = val),
                ),
                const SizedBox(height: 16),

                // Assignment List
                if (displayedList.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(Icons.assignment_outlined,
                              size: 48, color: Colors.grey.shade400),
                          const SizedBox(height: 10),
                          Text('No assignments in this category.',
                              style: TextStyle(color: Colors.grey.shade500)),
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
                      final a = displayedList[i] as Map<String, dynamic>;
                      final canChange =
                          canCreate && (a['teacher_id'] == myId || isAdmin);
                      final title = a['title'] ?? 'Assignment';
                      final className =
                          a['class_name'] ?? 'Class not specified';
                      final dueDateStr = a['due_date'] != null
                          ? DateFormat('MMM d, yyyy').format(
                              DateTime.tryParse(a['due_date'].toString()) ??
                                  DateTime.now())
                          : 'No due date';
                      final isCompleted = (a['submissions_count'] ?? 0) > 0;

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

                      return EduFlowCard(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        onTap: () {
                          if (canGradeSubs) {
                            _openSubmissions(a);
                          } else if (canSubmit) {
                            _submitWork(a);
                          }
                        },
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: iconBgs[colorIndex],
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(icons[colorIndex],
                                  color: iconColors[colorIndex], size: 22),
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
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF1E1B4B),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$className • Due: $dueDateStr',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade500,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  if (canGradeSubs) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      '${a['submissions_count'] ?? 0} Submissions',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Theme.of(context).colorScheme.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (canGradeSubs)
                              TextButton(
                                onPressed: () => _openSubmissions(a),
                                child: Text('Submissions (${a['submissions_count'] ?? 0})'),
                              )
                            else if (canSubmit)
                              TextButton(
                                onPressed: () => _submitWork(a),
                                child: const Text('My work'),
                              )
                            else if (isCompleted)
                              EduFlowStatusBadge.completed(label: 'Completed')
                            else
                              EduFlowStatusBadge.pending(
                                  label: 'Pending', showArrow: false),
                            if (canChange)
                              PopupMenuButton<String>(
                                padding: EdgeInsets.zero,
                                icon: const Icon(Icons.more_vert, size: 18),
                                onSelected: (v) => v == 'edit'
                                    ? _saveAssignment(existing: a)
                                    : _deleteAssignment(a),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                      value: 'edit', child: Text('Edit')),
                                  PopupMenuItem(
                                      value: 'delete', child: Text('Delete')),
                                ],
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                const SizedBox(height: 20),
                
                // Motivational Banner Card (Matching Figma "Submit Homework On Time")
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E293B)
                        : const Color(0xFFF0EEFE),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFF5038ED).withValues(alpha: 0.15),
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
                                    : const Color(0xFF1E1B4B),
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
    );
  }

}
