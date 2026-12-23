import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/app_shell.dart';
import '../widgets/academic_page.dart';
import '../widgets/eduflow_paginator.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../widgets/crud_dialogs.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/exam_form.dart';
import '../widgets/exam_schedule_grades.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/record_feedback_motion.dart';
import '../widgets/eduflow_ui_components.dart';

class ExamsScreen extends StatefulWidget {
  const ExamsScreen({super.key});

  @override
  State<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends State<ExamsScreen> {
  List<dynamic> _exams = [];
  String _query = '';
  int _page = 0, _pageSize = 20;
  final _searchController = TextEditingController();
  final _revisions = <Object, int>{};
  Object? _removing;
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadExams();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
    if (!context.read<AuthProvider>().hasPermission('exams.manage')) return;
    final values = await showExamForm(context, initial: existing);
    if (values == null ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('exams.manage')) return;
    try {
      if (existing == null) {
        await ApiService().post('/exams', values);
      } else {
        await ApiService().put('/exams/${existing['id']}', values);
        if (!mounted) return;
        final id = existing['id'];
        if (id != null) _revisions[id] = (_revisions[id] ?? 0) + 1;
      }
      _toast(existing == null ? 'Exam added' : 'Exam saved');
      await _loadExams();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _deleteExam(Map<String, dynamic> ex) async {
    if (!context.read<AuthProvider>().hasPermission('exams.manage')) return;
    final ok = await confirmDelete(
      context,
      title: 'Delete exam?',
      message:
          'Delete "${ex['name']}"? This cannot be undone. It is blocked while the exam has subject schedules.',
    );
    if (!ok ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('exams.manage')) return;
    try {
      await ApiService().delete('/exams/${ex['id']}');
      if (!mounted) return;
      setState(() => _removing = ex['id']);
      await Future<void>.delayed(RecordFeedbackMotion.removalDelay(context));
      if (!mounted) return;
      setState(() {
        _exams.removeWhere((row) => row['id'] == ex['id']);
        _removing = null;
      });
      _toast('Exam deleted');
      await _loadExams();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _togglePublish(Map<String, dynamic> exam) async {
    if (!context.read<AuthProvider>().hasPermission('exams.manage')) return;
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
    final auth = context.read<AuthProvider>();
    if (!auth.hasPermission('exams.manage') &&
        !auth.hasPermission('exams.grade')) return;
    try {
      final res = await ApiService().get('/exams/${exam['id']}/results');
      final results = (res is Map && res['results'] is List)
          ? res['results'] as List
          : const [];
      if (!mounted) return;
      await openAcademicPage<void>(
        context,
        (ctx) => AcademicPage(
          title: '${exam['name']} · Results & Rank Sheet',
          subtitle: res is Map && res['is_published'] == true
              ? 'Published to Students & Parents'
              : 'Draft Preview (Unpublished)',
          children: [
            results.isEmpty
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
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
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
      await openAcademicPage<void>(
        context,
        (ctx) => AcademicPage(
          title: '${exam['name']} · Report Card',
          subtitle: 'Tier 6 · Academic Progress & Subject Grades',
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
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
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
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
    if (!canManage && !canGrade) return;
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
          if (!context.read<AuthProvider>().hasPermission('exams.manage'))
            return;
          final values = await showScheduleForm(context,
              classes: classes is List ? classes : [],
              subjects: subjects is List ? subjects : []);
          if (values == null) continue;
          if (!mounted ||
              !context.read<AuthProvider>().hasPermission('exams.manage'))
            return;
          await ApiService()
              .post('/exams/schedules', {...values, 'exam_id': exam['id']});
          _toast('Paper added.');
        } else {
          if (!context.read<AuthProvider>().hasPermission('exams.grade'))
            return;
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
          if (!mounted ||
              !context.read<AuthProvider>().hasPermission('exams.grade'))
            return;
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

  Future<void> _openExamDetail(Map<String, dynamic> ex) async {
    final auth = context.read<AuthProvider>();
    final canManage = auth.hasPermission('exams.manage');
    final canSchedule = canManage || auth.hasPermission('exams.grade');
    final published = ex['is_published'] == true;
    await openAcademicPage<void>(
        context,
        (ctx) => AcademicPage(
                title: (ex['name'] ?? 'Examination').toString(),
                subtitle: 'Examination details',
                children: [
                  AcademicFact('Type', (ex['exam_type'] ?? '—').toString()),
                  AcademicFact(
                      'Start date', (ex['start_date'] ?? '—').toString()),
                  AcademicFact('End date', (ex['end_date'] ?? '—').toString()),
                  AcademicFact('Results status',
                      published ? 'Published' : 'Not published'),
                  if (canSchedule) ...[
                    FilledButton.icon(
                        onPressed: () => _openSchedule(ex),
                        icon: const EduFlowIcon(Icons.schedule_rounded),
                        label: const Text('Schedule & marks')),
                    OutlinedButton.icon(
                        onPressed: () => _openResultsSheet(ex),
                        icon: const EduFlowIcon(Icons.leaderboard_outlined),
                        label: const Text('Results')),
                  ] else
                    OutlinedButton.icon(
                        onPressed: () => _openReportCard(ex),
                        icon:
                            const EduFlowIcon(Icons.workspace_premium_outlined),
                        label: const Text('Report card')),
                  if (canManage)
                    OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _togglePublish(ex);
                        },
                        child: Text(published
                            ? 'Unpublish results'
                            : 'Publish results')),
                ]));
  }

  @override
  Widget build(BuildContext context) {
    final auth0 = context.watch<AuthProvider>();
    final canManage = auth0.hasPermission('exams.manage');
    final q = _query.trim().toLowerCase();
    final shown = _exams
        .whereType<Map>()
        .where((ex) =>
            q.isEmpty ||
            [ex['name'], ex['exam_type'], ex['start_date'], ex['end_date']]
                .any((v) => v?.toString().toLowerCase().contains(q) == true))
        .toList();
    final page = _page
        .clamp(0, shown.isEmpty ? 0 : (shown.length - 1) ~/ _pageSize)
        .toInt();
    final pageRows = shown.skip(page * _pageSize).take(_pageSize).toList();
    return Scaffold(
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: () => _saveExam(),
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add exam'),
            )
          : null,
      appBar: AppBar(leading: EduFlowBackButton.maybe(context), 
        title: const Text('Exams & Gradebook',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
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
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('${shown.length} examinations',
                            style: Theme.of(context).textTheme.labelLarge),
                        const SizedBox(height: 8),
                        RoundedExpandableSearch(
                            key: const ValueKey('exam-search'),
                            initiallyExpanded: true,
                            controller: _searchController,
                            hintText: 'Search examinations',
                            tooltip: 'Search examinations',
                            onChanged: (q) => setState(() {
                                  _query = q;
                                  _page = 0;
                                })),
                        const SizedBox(height: 10),
                        Expanded(
                            child: shown.isEmpty
                                ? Center(
                                    child: Text(q.isEmpty
                                        ? 'No examinations scheduled.'
                                        : 'No matching examinations.'))
                                : ListView.separated(
                                    padding: EdgeInsets.only(
                                        bottom: AppShell.floatingFabPadding(
                                            context,
                                            hasFab: canManage)),
                                    itemCount: pageRows.length + 1,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 12),
                                    itemBuilder: (context, i) {
                                      if (i == pageRows.length)
                                        return EduFlowPaginator(
                                            totalItems: shown.length,
                                            page: page,
                                            pageSize: _pageSize,
                                            onPageChanged: (p) =>
                                                setState(() => _page = p),
                                            onPageSizeChanged: (n) =>
                                                setState(() {
                                                  _pageSize = n;
                                                  _page = 0;
                                                }));
                                      final ex = Map<String, dynamic>.from(
                                          pageRows[i]);
                                      final published =
                                          ex['is_published'] == true;
                                      return RecordFeedbackMotion(
                                          key: ValueKey('exam-${ex['id']}'),
                                          shineRevision:
                                              _revisions[ex['id']] ?? 0,
                                          removing: _removing != null &&
                                              _removing == ex['id'],
                                          child: EduFlowCard(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 12, vertical: 10),
                                            onTap: () => _openExamDetail(ex),
                                            child: Row(children: [
                                              Container(
                                                  width: 40,
                                                  height: 40,
                                                  decoration: BoxDecoration(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .primaryContainer,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              10)),
                                                  child: EduFlowIcon(
                                                      Icons
                                                          .assignment_turned_in_outlined,
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onPrimaryContainer)),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                  child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                    Text('${ex['name'] ?? ''}',
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .titleSmall
                                                            ?.copyWith(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700),
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis),
                                                    const SizedBox(height: 3),
                                                    Text(
                                                        '${ex['start_date']} to ${ex['end_date']} · ${published ? 'Published' : 'Not published'}',
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .bodySmall,
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis),
                                                  ])),
                                              if (canManage) ...[
                                                IconButton(
                                                    tooltip: 'Edit exam',
                                                    onPressed: () =>
                                                        _saveExam(existing: ex),
                                                    icon: const EduFlowIcon(
                                                        Icons.edit_outlined,
                                                        size: 19)),
                                                IconButton(
                                                    tooltip: 'Delete exam',
                                                    onPressed: () =>
                                                        _deleteExam(ex),
                                                    icon: EduFlowIcon(
                                                        Icons
                                                            .delete_outline_rounded,
                                                        size: 19,
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .error)),
                                              ] else
                                                const EduFlowIcon(
                                                    Icons.chevron_right_rounded,
                                                    size: 20),
                                            ]),
                                          ));
                                    },
                                  )),
                      ]),
                ),
    );
  }
}
