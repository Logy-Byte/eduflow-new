import '../core/responsive_layout.dart';
import '../widgets/eduflow_module_scaffold.dart';
import 'package:intl/intl.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_record_title.dart';
import '../widgets/eduflow_value_bar.dart';
import '../widgets/eduflow_pull_refresh.dart';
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
import '../widgets/service_directory_controls.dart';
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

  Future<bool> _saveExam({Map<String, dynamic>? existing}) async {
    if (!context.read<AuthProvider>().hasPermission('exams.manage'))
      return false;
    final values = await showExamForm(context, initial: existing);
    if (values == null ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('exams.manage'))
      return false;
    try {
      if (existing == null) {
        await ApiService().post('/exams', values);
      } else {
        await ApiService().put('/exams/${existing['id']}', values);
        if (!mounted) return false;
        final id = existing['id'];
        if (id != null) _revisions[id] = (_revisions[id] ?? 0) + 1;
      }
      _toast(existing == null ? 'Exam added' : 'Exam saved');
      await _loadExams();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _deleteExam(Map<String, dynamic> ex) async {
    if (!context.read<AuthProvider>().hasPermission('exams.manage'))
      return false;
    final ok = await confirmDelete(
      context,
      title: 'Delete exam?',
      message:
          'Delete "${ex['name']}"? This cannot be undone. It is blocked while the exam has subject schedules.',
    );
    if (!ok ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('exams.manage'))
      return false;
    try {
      await ApiService().delete('/exams/${ex['id']}');
      if (!mounted) return false;
      setState(() => _removing = ex['id']);
      await Future<void>.delayed(RecordFeedbackMotion.removalDelay(context));
      if (!mounted) return false;
      setState(() {
        _exams.removeWhere((row) => row['id'] == ex['id']);
        _removing = null;
      });
      _toast('Exam deleted');
      await _loadExams();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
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
      var query = '';
      var page = 0, pageSize = 20;
      await openAcademicPage<void>(
        context,
        (ctx) => StatefulBuilder(builder: (ctx, refresh) {
          final shown = results
              .whereType<Map>()
              .where((r) => [
                    r['student_name'],
                    r['rank'],
                    r['overall_grade'],
                    r['result']
                  ].join(' ').toLowerCase().contains(query.toLowerCase()))
              .toList();
          final activePage = page
              .clamp(0, shown.isEmpty ? 0 : (shown.length - 1) ~/ pageSize)
              .toInt();
          return AcademicPage(
            title: '${exam['name']} · Results & Rank Sheet',
            subtitle: res is Map && res['is_published'] == true
                ? 'Published to Students & Parents'
                : 'Draft Preview (Unpublished)',
            children: [
              ServiceDirectorySearch(
                  hint: 'Search rank sheet…',
                  onChanged: (value) => refresh(() {
                        query = value;
                        page = 0;
                      })),
              const SizedBox(height: 12),
              shown.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('No matching computed results.'),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: shown
                          .skip(activePage * pageSize)
                          .take(pageSize)
                          .map((r) {
                        final status =
                            (r['result'] ?? '').toString().toUpperCase();
                        final display = status.isEmpty ? 'Pending' : status;
                        return ListTile(
                          onTap: () => openAcademicPage<void>(
                              ctx,
                              (_) => AcademicPage(
                                    title: (r['student_name'] ?? 'Student')
                                        .toString(),
                                    children: [
                                      EduFlowValueBar(
                                          value: r['total_obtained'],
                                          total: r['total_max'],
                                          label: 'Total marks'),
                                      const SizedBox(height: 20),
                                      AcademicFact('Result', display),
                                      AcademicFact('Rank',
                                          (r['rank'] ?? '—').toString()),
                                      AcademicFact('Total marks',
                                          '${r['total_obtained'] ?? '—'} / ${r['total_max'] ?? '—'}'),
                                      AcademicFact(
                                          'Percentage',
                                          r['percentage'] == null
                                              ? '—'
                                              : "${r['percentage']}%"),
                                      AcademicFact(
                                          'Grade',
                                          (r['overall_grade'] ?? '—')
                                              .toString()),
                                    ],
                                  )),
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
                            display,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: status == 'PASS'
                                  ? const Color(0xFF10B981)
                                  : status == 'FAIL'
                                      ? Theme.of(ctx).colorScheme.error
                                      : Theme.of(ctx)
                                          .colorScheme
                                          .onSurfaceVariant,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
              if (shown.isNotEmpty)
                EduFlowPaginator(
                    totalItems: shown.length,
                    page: activePage,
                    pageSize: pageSize,
                    onPageChanged: (p) => refresh(() => page = p),
                    onPageSizeChanged: (s) => refresh(() {
                          pageSize = s;
                          page = 0;
                        })),
            ],
          );
        }),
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

  Future<void> _enterPaperMarks(BuildContext detail, Map<String, dynamic> exam,
      Map<String, dynamic> sch) async {
    if (!mounted || !context.read<AuthProvider>().hasPermission('exams.grade'))
      return;
    try {
      final students = await ApiService()
          .get('/students', queryParams: {'class_id': sch['class_id']});
      final grades = await ApiService().get('/exams/${exam['id']}/grades',
          queryParams: {'class_id': sch['class_id']});
      if (!mounted ||
          !detail.mounted ||
          !context.read<AuthProvider>().hasPermission('exams.grade')) return;
      final existing = (grades is List ? grades : [])
          .where((g) => g['exam_schedule_id'] == sch['id'])
          .toList();
      final max = num.tryParse('${sch['max_marks']}');
      if (max == null || !max.isFinite || max <= 0) {
        _toast('Maximum marks unavailable.');
        return;
      }
      final entered = await showGradeEntry(detail,
          title: '${sch['subject_name'] ?? 'Paper'} · Marks',
          maxMarks: max.toDouble(),
          students: students is List ? students : [],
          existing: existing);
      if (entered == null ||
          entered.isEmpty ||
          !mounted ||
          !context.read<AuthProvider>().hasPermission('exams.grade')) return;
      await ApiService().post('/exams/grades/batch',
          {'exam_schedule_id': sch['id'], 'grades': entered});
      _toast('Marks saved for ${entered.length} students.');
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
          onGrades: (detail, paper) => _enterPaperMarks(detail, exam, paper),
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
          await _enterPaperMarks(context, exam, action.gradesFor!);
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
    final action = await openAcademicPage<String>(
        context,
        (ctx) => AcademicPage(
                title: (ex['name'] ?? 'Examination').toString(),
                titleHeroTag:
                    ex['id'] == null ? null : 'exam-title-${ex['id']}',
                subtitle: 'Examination details',
                actions: [
                  if (canManage && ex['id'] != null) ...[
                    IconButton(
                        tooltip: 'Edit exam record',
                        icon: const EduFlowIcon(Icons.edit_outlined),
                        onPressed: () async {
                          final changed = await _saveExam(existing: ex);
                          if (changed && ctx.mounted) Navigator.pop(ctx);
                        }),
                    IconButton(
                        tooltip: 'Delete exam record',
                        icon: EduFlowIcon(Icons.delete_outline,
                            color: Theme.of(ctx).colorScheme.error),
                        onPressed: () async {
                          final changed = await _deleteExam(ex);
                          if (changed && ctx.mounted) Navigator.pop(ctx);
                        }),
                  ],
                ],
                children: [
                  _ExamOverview(exam: ex, published: published),
                  const SizedBox(height: 12),
                  Text('Examination workflows',
                      style: Theme.of(ctx)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  LayoutBuilder(builder: (context, constraints) {
                    final buttons = <Widget>[
                      if (canSchedule) ...[
                        FilledButton.icon(
                            onPressed: () => _openSchedule(ex),
                            icon: const EduFlowIcon(Icons.schedule_rounded),
                            label: const Text('Schedule & marks')),
                        FilledButton.tonalIcon(
                            onPressed: () => _openResultsSheet(ex),
                            icon: const EduFlowIcon(Icons.leaderboard_outlined),
                            label: const Text('Results')),
                      ] else
                        FilledButton.tonalIcon(
                            onPressed: () => _openReportCard(ex),
                            icon: const EduFlowIcon(
                                Icons.workspace_premium_outlined),
                            label: const Text('Report card')),
                      if (canManage)
                        OutlinedButton(
                            onPressed: () {
                              Navigator.pop(ctx, 'publish');
                            },
                            child: Text(published
                                ? 'Unpublish results'
                                : 'Publish results')),
                    ];
                    if (constraints.maxWidth >= 480) {
                      return Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 12,
                          runSpacing: 12,
                          children: buttons);
                    }
                    return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < buttons.length; i++) ...[
                            if (i > 0) const SizedBox(height: 12),
                            buttons[i],
                          ],
                        ]);
                  }),
                ]));
    if (!mounted) return;
    if (action == 'edit') await _saveExam(existing: ex);
    if (action == 'delete') await _deleteExam(ex);
    if (action == 'publish') await _togglePublish(ex);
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
      floatingActionButtonLocation: const EduFlowBoundedFabLocation(1120),
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: () => _saveExam(),
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add exam'),
            )
          : null,
      appBar: context.findAncestorWidgetOfExactType<AppShell>() != null
          ? null
          : AppBar(
              leading: EduFlowBackButton.maybe(context),
              title: const Text('Exams & Gradebook',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
      body: EduFlowPullRefresh(
        onRefresh: _loadExams,
        child: _isLoading
            ? const Center(child: EduFlowLoadingIndicator())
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
                : Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: EduFlowResponsive.directoryMaxWidth),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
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
                                Text('${shown.length} examinations',
                                    style:
                                        Theme.of(context).textTheme.labelLarge),
                                const SizedBox(height: 8),
                                Expanded(
                                    child: shown.isEmpty
                                        ? Center(
                                            child: Text(q.isEmpty
                                                ? 'No examinations scheduled.'
                                                : 'No matching examinations.'))
                                        : EduFlowModuleListView.separated(
                                            adaptiveDirectory: true,
                                            fullWidthTrailingItems: 1,
                                            key: ValueKey(
                                                'exam-page-$page-$_pageSize'),
                                            padding: EdgeInsets.only(
                                                bottom:
                                                    AppShell.floatingFabPadding(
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
                                                        setState(
                                                            () => _page = p),
                                                    onPageSizeChanged: (n) =>
                                                        setState(() {
                                                          _pageSize = n;
                                                          _page = 0;
                                                        }));
                                              final ex =
                                                  Map<String, dynamic>.from(
                                                      pageRows[i]);
                                              final published =
                                                  ex['is_published'] == true;
                                              return RecordFeedbackMotion(
                                                  key: ValueKey(
                                                      'exam-${ex['id']}'),
                                                  shineRevision:
                                                      _revisions[ex['id']] ?? 0,
                                                  removing: _removing != null &&
                                                      _removing == ex['id'],
                                                  child: EduFlowCard(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 12,
                                                        vertical: 10),
                                                    onTap: () =>
                                                        _openExamDetail(ex),
                                                    child: Row(children: [
                                                      Container(
                                                          width: 40,
                                                          height: 40,
                                                          decoration: BoxDecoration(
                                                              color: Theme.of(
                                                                      context)
                                                                  .colorScheme
                                                                  .primaryContainer,
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          10)),
                                                          child: EduFlowIcon(
                                                              Icons
                                                                  .assignment_turned_in_outlined,
                                                              color: Theme.of(
                                                                      context)
                                                                  .colorScheme
                                                                  .onPrimaryContainer)),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                          child: Column(
                                                              crossAxisAlignment:
                                                                  CrossAxisAlignment
                                                                      .start,
                                                              children: [
                                                            EduFlowRecordTitle(
                                                                title:
                                                                    '${ex['name'] ?? ''}',
                                                                tag: ex['id'] ==
                                                                        null
                                                                    ? null
                                                                    : 'exam-title-${ex['id']}',
                                                                style: Theme.of(
                                                                        context)
                                                                    .textTheme
                                                                    .titleSmall!
                                                                    .copyWith(
                                                                        fontWeight:
                                                                            FontWeight.w700),
                                                                maxLines: 2),
                                                            const SizedBox(
                                                                height: 3),
                                                            Text(
                                                                '${ex['start_date']} to ${ex['end_date']} · ${published ? 'Published' : 'Not published'}',
                                                                style: Theme.of(
                                                                        context)
                                                                    .textTheme
                                                                    .bodySmall,
                                                                maxLines: 2,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis),
                                                          ])),
                                                      if (canManage)
                                                        PopupMenuButton<String>(
                                                          tooltip:
                                                              'Exam actions',
                                                          icon: const EduFlowIcon(
                                                              Icons
                                                                  .more_vert_rounded,
                                                              size: 22),
                                                          onSelected: (action) {
                                                            if (action ==
                                                                'edit')
                                                              _saveExam(
                                                                  existing: ex);
                                                            if (action ==
                                                                'delete')
                                                              _deleteExam(ex);
                                                          },
                                                          itemBuilder: (_) =>
                                                              const [
                                                            PopupMenuItem(
                                                                value: 'edit',
                                                                child: EduFlowActionLabel(
                                                                    icon: Icons
                                                                        .edit_outlined,
                                                                    label:
                                                                        'Edit exam')),
                                                            PopupMenuItem(
                                                                value: 'delete',
                                                                child: EduFlowActionLabel(
                                                                    icon: Icons
                                                                        .delete_outline,
                                                                    label:
                                                                        'Delete exam')),
                                                          ],
                                                        )
                                                      else
                                                        const EduFlowIcon(
                                                            Icons
                                                                .chevron_right_rounded,
                                                            size: 20),
                                                    ]),
                                                  ));
                                            },
                                          )),
                              ]),
                        ))),
      ),
    );
  }
}

/// Real date milestones and publication status, not a made-up progress bar.
class _ExamOverview extends StatelessWidget {
  const _ExamOverview({required this.exam, required this.published});
  final Map<String, dynamic> exam;
  final bool published;

  String _date(Object? value) {
    final parsed = DateTime.tryParse('${value ?? ''}');
    return parsed == null
        ? (value?.toString() ?? 'Not set')
        : DateFormat('d MMM yyyy').format(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final typography = Theme.of(context).textTheme;
    final type = switch (exam['exam_type']) {
      'term' => 'Term examination',
      'unit' => 'Unit assessment',
      'final' => 'Final examination',
      'midterm' => 'Midterm examination',
      null => 'Type not specified',
      final value => value.toString(),
    };
    final rawDescription = (exam['description'] ?? '').toString().trim();
    final start = DateTime.tryParse('${exam['start_date'] ?? ''}');
    final end = DateTime.tryParse('${exam['end_date'] ?? ''}');
    final duration = start != null && end != null && !end.isBefore(start)
        ? end.difference(start).inDays + 1
        : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      EduFlowCard(
        color: cs.primaryContainer.withValues(alpha: .40),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            EduFlowIcon(
                published
                    ? Icons.check_circle_outline_rounded
                    : Icons.schedule_rounded,
                size: 28,
                color: cs.primary),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('Results status',
                      style: typography.labelMedium
                          ?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  Text(published ? 'Published' : 'Not published',
                      style: typography.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 5),
                  Text(type,
                      style: typography.bodyMedium
                          ?.copyWith(color: cs.onSurfaceVariant)),
                ])),
          ]),
        ]),
      ),
      const SizedBox(height: 12),
      EduFlowCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          EduFlowIcon(Icons.calendar_month_outlined,
              size: 20, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(
              child: Text('Exam schedule',
                  style: typography.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700))),
          if (duration != null)
            Text('$duration ${duration == 1 ? 'day' : 'days'}',
                style: typography.labelMedium?.copyWith(color: cs.primary)),
        ]),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(children: [
            const SizedBox(height: 5),
            Container(
                width: 10,
                height: 10,
                decoration:
                    BoxDecoration(shape: BoxShape.circle, color: cs.primary)),
            Container(width: 2, height: 45, color: cs.outlineVariant),
            Container(
                width: 10,
                height: 10,
                decoration:
                    BoxDecoration(shape: BoxShape.circle, color: cs.primary)),
          ]),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Start date',
                    style: typography.labelMedium
                        ?.copyWith(color: cs.onSurfaceVariant)),
                Text(_date(exam['start_date']),
                    style: typography.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                Text('End date',
                    style: typography.labelMedium
                        ?.copyWith(color: cs.onSurfaceVariant)),
                Text(_date(exam['end_date']),
                    style: typography.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ])),
        ]),
        if (rawDescription.isNotEmpty) ...[
          const SizedBox(height: 14),
          Divider(height: 1, color: cs.outlineVariant),
          const SizedBox(height: 12),
          Text('Description',
              style:
                  typography.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 6),
          SelectableText(rawDescription, style: typography.bodyLarge),
        ],
      ])),
    ]);
  }
}
