import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../widgets/submissions_grading.dart';
import '../widgets/submit_work_form.dart';
import '../state/auth_provider.dart';
import '../widgets/assignment_form.dart';
import '../core/friendly_error.dart';

class AssignmentsScreen extends StatefulWidget {
  const AssignmentsScreen({super.key});

  @override
  State<AssignmentsScreen> createState() => _AssignmentsScreenState();
}

class _AssignmentsScreenState extends State<AssignmentsScreen> {
  List<dynamic> _assignments = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAssignments();
  }

  Future<void> _loadAssignments() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/assignments');
      setState(() {
        _assignments = res is List ? res : [];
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
        content: Text('Delete "${a['title']}"? This cannot be undone. It is blocked if students have already submitted.'),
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
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Work submitted.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  Future<void> _openSubmissions(Map<String, dynamic> a) async {
    final canGrade = context.read<AuthProvider>().hasPermission('assignments.grade');
    final max = (a['max_marks'] as num).toDouble();
    try {
      while (mounted) {
        final subs = await ApiService().get('/assignments/${a['id']}/submissions');
        if (!mounted) return;
        final picked = await showSubmissionsDialog(
          context,
          title: '${a['title']}: submissions',
          maxMarks: max,
          submissions: subs is List ? subs : [],
          canGrade: canGrade,
        );
        if (picked == null || !mounted) return;
        final body = await showGradeSubmissionForm(context, maxMarks: max, current: picked);
        if (body == null) continue;
        await ApiService().put('/assignments/submissions/${picked['id']}/grade', body);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Grade saved.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canCreate = auth.hasPermission('assignments.create');
    final canGradeSubs = auth.hasPermission('assignments.grade');
    final canSubmit = auth.hasPermission('assignments.submit');
    final myId = auth.user?.id;
    final isAdmin = auth.hasPermission('settings.manage');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Coursework & LMS Assignments', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (canCreate)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary),
                onPressed: () => _saveAssignment(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New Assignment'),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _assignments.isEmpty
              ? const Center(child: Text('No active assignments.'))
              : ListView.separated(
                  padding: const EdgeInsets.all(24),
                  itemCount: _assignments.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, i) {
                    final a = _assignments[i] as Map<String, dynamic>;
                    final canChange = canCreate && (a['teacher_id'] == myId || isAdmin);
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    a['subject_name'] ?? 'Coursework',
                                    style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold, fontSize: 11),
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Max Marks: ${a['max_marks']}',
                                      style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey.shade600, fontSize: 12),
                                    ),
                                    if (canSubmit && !canGradeSubs) ...[
                                      TextButton(
                                        onPressed: () => _submitWork(Map<String, dynamic>.from(a as Map)),
                                        child: const Text('Submit work'),
                                      ),
                                      TextButton(
                                        onPressed: () => _openSubmissions(Map<String, dynamic>.from(a as Map)),
                                        child: const Text('My work'),
                                      ),
                                    ],
                                    if (canGradeSubs)
                                      TextButton(
                                        onPressed: () => _openSubmissions(Map<String, dynamic>.from(a as Map)),
                                        child: Text('Submissions (${a['submissions_count'] ?? 0})'),
                                      ),
                                    if (canChange)
                                      PopupMenuButton<String>(
                                        tooltip: 'Assignment actions',
                                        padding: EdgeInsets.zero,
                                        onSelected: (v) => v == 'edit' ? _saveAssignment(existing: a) : _deleteAssignment(a),
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                                        ],
                                      ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              a['title'] ?? '',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            if (a['description'] != null && a['description'].toString().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                a['description'],
                                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Teacher: ${a['teacher_name'] ?? 'Faculty'} • Class: ${a['class_name'] ?? 'Class'}',
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                                ),
                                // The class-wide count is for staff. A student has "My work" instead.
                                if (!(canSubmit && !canGradeSubs))
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.shade50,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '${a['submissions_count'] ?? 0} Submissions',
                                    style: TextStyle(color: Colors.blue.shade800, fontWeight: FontWeight.bold, fontSize: 11),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
