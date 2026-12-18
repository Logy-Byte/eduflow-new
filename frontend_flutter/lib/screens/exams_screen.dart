import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../widgets/crud_dialogs.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/exam_form.dart';
import '../widgets/exam_schedule_grades.dart';

class ExamsScreen extends StatefulWidget {
  const ExamsScreen({super.key});

  @override
  State<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends State<ExamsScreen> {
  List<dynamic> _exams = [];
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadExams();
  }

  Future<void> _loadExams() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final res = await ApiService().get('/exams');
      if (!mounted) return;
      setState(() {
        _exams = res is List ? res : [];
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

  Future<void> _saveExam({Map<String, dynamic>? existing}) async {
    final values = await showExamForm(context, initial: existing);
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/exams', values);
      } else {
        await ApiService().put('/exams/${existing['id']}', values);
      }
      _toast(existing == null ? 'Exam added' : 'Exam saved');
      await _loadExams();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _deleteExam(Map<String, dynamic> ex) async {
    final ok = await confirmDelete(
      context,
      title: 'Delete exam?',
      message:
          'Delete "${ex['name']}"? This cannot be undone. It is blocked while the exam has subject schedules.',
    );
    if (!ok) return;
    try {
      await ApiService().delete('/exams/${ex['id']}');
      _toast('Exam deleted');
      await _loadExams();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _togglePublish(Map<String, dynamic> exam) async {
    final next = !(exam['is_published'] == true);
    try {
      await ApiService()
          .post('/exams/${exam['id']}/publish', null, {'published': next});
      _toast(next ? 'Exam results published!' : 'Exam results unpublished.');
      await _loadExams();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _openResultsSheet(Map<String, dynamic> exam) async {
    try {
      final res = await ApiService().get('/exams/${exam['id']}/results');
      final results =
          (res is Map && res['results'] is List) ? res['results'] as List : const [];
      if (!mounted) return;
      await showEduFlowModal<void>(
        context: context,
        builder: (ctx) => EduFlowFormSheet(
          title: '${exam['name']} · Results & Rank Sheet',
          subtitle: res is Map && res['is_published'] == true
              ? 'Published to Students & Parents'
              : 'Draft Preview (Unpublished)',
          icon: Icons.leaderboard_rounded,
          body: results.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('No computed results available yet.'),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: results.map((r) {
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 14,
                        child: Text('#${r['rank'] ?? '-'}',
                            style: const TextStyle(fontSize: 11)),
                      ),
                      title: Text('${r['student_name'] ?? 'Student'}',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                          '${r['total_obtained']}/${r['total_max']} (${r['percentage']}%) · Grade ${r['overall_grade']}'),
                      trailing: Text(
                        '${r['result']}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: r['result'] == 'PASS'
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                        ),
                      ),
                    );
                  }).toList(),
                ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _openReportCard(Map<String, dynamic> exam) async {
    try {
      final gradesRes = await ApiService().get('/exams/${exam['id']}/grades');
      final grades = gradesRes is List ? gradesRes : [];
      final summary = HierarchyAdapter.buildStudentTranscriptSummary(grades);
      if (!mounted) return;
      await showEduFlowModal<void>(
        context: context,
        builder: (ctx) => EduFlowFormSheet(
          title: '${exam['name']} · Report Card',
          subtitle: 'Tier 6 · Academic Progress & Subject Grades',
          icon: Icons.workspace_premium_rounded,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Subjects: ${summary['subject_count']}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    'Avg: ${summary['average_marks']} (${summary['overall_grade']})',
                    style: TierPalette.tabular(
                      TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 18),
              if (grades.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('No marks published for this examination yet.'),
                )
              else
                ...grades.map((g) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${g['subject_name'] ?? 'Subject'}',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: (g['remarks'] ?? '').toString().isNotEmpty
                          ? Text('${g['remarks']}')
                          : null,
                      trailing: Text(
                        '${g['marks_obtained']} (${g['grade_letter']})',
                        style: TierPalette.tabular(
                          const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    )),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _openSchedule(Map<String, dynamic> exam) async {
    final auth = context.read<AuthProvider>();
    final canManage = auth.hasPermission('exams.manage');
    final canGrade = auth.hasPermission('exams.grade');
    try {
      while (mounted) {
        final schedules =
            await ApiService().get('/exams/${exam['id']}/schedules');
        final classes = await ApiService().get('/classes');
        final subjects = await ApiService().get('/subjects');
        if (!mounted) return;
        final action = await showSchedulesDialog(
          context,
          examName: '${exam['name']}',
          schedules: schedules is List ? schedules : [],
          classes: classes is List ? classes : [],
          subjects: subjects is List ? subjects : [],
          canManage: canManage,
          canGrade: canGrade,
        );
        if (action == null || !mounted) return;
        if (action.add) {
          final values = await showScheduleForm(context,
              classes: classes is List ? classes : [],
              subjects: subjects is List ? subjects : []);
          if (values == null) continue;
          await ApiService()
              .post('/exams/schedules', {...values, 'exam_id': exam['id']});
          _toast('Paper added.');
        } else {
          final sch = action.gradesFor!;
          final students = await ApiService()
              .get('/students', queryParams: {'class_id': sch['class_id']});
          final grades = await ApiService().get('/exams/${exam['id']}/grades',
              queryParams: {'class_id': sch['class_id']});
          if (!mounted) return;
          final existing = (grades is List ? grades : [])
              .where((g) => g['exam_schedule_id'] == sch['id'])
              .toList();
          final entered = await showGradeEntry(
            context,
            title: 'Marks',
            maxMarks: (sch['max_marks'] as num).toDouble(),
            students: students is List ? students : [],
            existing: existing,
          );
          if (entered == null || entered.isEmpty) continue;
          await ApiService().post('/exams/grades/batch', {
            'exam_schedule_id': sch['id'],
            'grades': entered,
          });
          _toast('Marks saved for ${entered.length} students.');
        }
      }
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth0 = context.watch<AuthProvider>();
    final canSchedule =
        auth0.hasPermission('exams.manage') || auth0.hasPermission('exams.grade');
    final canManage = auth0.hasPermission('exams.manage');
    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _saveExam(),
              icon: const Icon(Icons.add),
              label: const Text('Add exam'),
            )
          : null,
      appBar: AppBar(
        title: const Text('Examinations, Schedules & Gradebook',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_loadError!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        OutlinedButton(
                            onPressed: _loadExams,
                            child: const Text('Try again')),
                      ],
                    ),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: _exams.isEmpty
                      ? const Center(child: Text('No examinations scheduled.'))
                      : ListView.separated(
                          itemCount: _exams.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, i) {
                            final ex =
                                Map<String, dynamic>.from(_exams[i] as Map);
                            final published = ex['is_published'] == true;
                            return Card(
                              child: ListTile(
                                leading: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(Icons.assignment_turned_in_outlined,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary),
                                ),
                                title: Text(ex['name'] ?? '',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                    '${ex['start_date']} to ${ex['end_date']} • ${(ex['exam_type'] ?? 'term').toString().toUpperCase()} • ${published ? 'Published' : 'Not published'}'),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (canSchedule) ...[
                                      TextButton(
                                        onPressed: () => _openSchedule(ex),
                                        child: const Text('Schedule & marks'),
                                      ),
                                      TextButton(
                                        onPressed: () => _openResultsSheet(ex),
                                        child: const Text('Results'),
                                      ),
                                    ] else
                                      TextButton(
                                        onPressed: () => _openReportCard(ex),
                                        child: const Text('Report card'),
                                      ),
                                    if (canManage) ...[
                                      TextButton(
                                        onPressed: () => _togglePublish(ex),
                                        child: Text(
                                            published ? 'Unpublish' : 'Publish'),
                                      ),
                                      PopupMenuButton<String>(
                                        onSelected: (v) => v == 'edit'
                                            ? _saveExam(existing: ex)
                                            : _deleteExam(ex),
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
