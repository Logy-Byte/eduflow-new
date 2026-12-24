import '../widgets/eduflow_content_width.dart';
import 'exams_screen.dart';
import '../widgets/eduflow_record_title.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/eduflow_pull_refresh.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/academic_page.dart';
import '../widgets/app_shell.dart';

import '../widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/save_bytes_file.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';

/// Report cards: one printable PDF per student per term, from the marks already held.
class ReportCardsScreen extends StatefulWidget {
  const ReportCardsScreen(
      {super.key,
      this.selectFirstStudent = false,
      this.initialStudent,
      this.initialExamId,
      this.initialExamName,
      this.titleHeroTag});

  /// Explicit context (for a host opening a known student), not a preview default.
  final bool selectFirstStudent;
  final Map<String, dynamic>? initialStudent;
  final int? initialExamId;
  final String? initialExamName;
  final Object? titleHeroTag;

  @override
  State<ReportCardsScreen> createState() => _ReportCardsScreenState();
}

class _ReportCardsScreenState extends State<ReportCardsScreen> {
  bool _isLoading = true;
  bool _busy = false;
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _terms = [];
  Map<String, dynamic>? _card;
  int? _studentId;
  int? _examId;
  String _query = '';
  String? _error;
  int _page = 0, _pageSize = 20;
  int _studentGeneration = 0;

  Future<void> _refresh() async {
    if (widget.initialStudent != null) {
      await _pickStudent(widget.initialStudent!,
          preferredExamId: _examId ?? widget.initialExamId);
    } else if (_studentId != null && widget.selectFirstStudent) {
      final selected =
          _students.where((s) => s['id'] == _studentId).firstOrNull;
      if (selected != null) {
        await _pickStudent(selected, preferredExamId: _examId);
      } else {
        await _loadStudents();
      }
    } else {
      await _loadStudents();
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialStudent != null) {
      _students = [widget.initialStudent!];
      _isLoading = false;
      _pickStudent(widget.initialStudent!,
          preferredExamId: widget.initialExamId);
    } else {
      _loadStudents();
    }
  }

  Future<void> _loadStudents() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ApiService().get('/students');
      if (!mounted) return;
      setState(() {
        _students = (res is List ? res : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _isLoading = false;
      });
      if (widget.selectFirstStudent &&
          _studentId == null &&
          _students.isNotEmpty) await _pickStudent(_students.first);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = friendlyError(e);
      });
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<void> _pickStudent(Map<String, dynamic> student,
      {int? preferredExamId}) async {
    if (student['id'] is! int) return;
    final generation = ++_studentGeneration;
    setState(() {
      _isLoading = true;
      _error = null;
      _studentId = student['id'] as int;
      _card = null;
      _terms = [];
      _examId = null;
    });
    try {
      final res =
          await ApiService().get('/report-cards/students/${student['id']}');
      if (!mounted ||
          generation != _studentGeneration ||
          _studentId != student['id']) return;
      final terms = res is Map && res['terms'] is List
          ? (res['terms'] as List)
              .map((e) => e as Map<String, dynamic>)
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _terms = terms;
        _isLoading = false;
      });
      if (terms.isNotEmpty &&
          (widget.selectFirstStudent ||
              widget.initialExamId != null ||
              preferredExamId != null)) {
        final preferred =
            terms.where((t) => t['exam_id'] == preferredExamId).firstOrNull;
        final target =
            preferred ?? (widget.selectFirstStudent ? terms.first : null);
        if (target != null && target['exam_id'] is int) {
          await _pickTerm(target['exam_id'] as int);
        }
      }
    } catch (e) {
      if (!mounted || generation != _studentGeneration) return;
      setState(() {
        _isLoading = false;
        _error = friendlyError(e);
      });
      _toast(friendlyError(e));
    }
  }

  Future<void> _pickTerm(int examId) async {
    if (_studentId == null) return;
    final studentId = _studentId;
    final generation = _studentGeneration;
    setState(() {
      _error = null;
      _examId = examId;
      _card = null;
    });
    try {
      final res = await ApiService()
          .get('/report-cards/students/$_studentId/data?exam_id=$examId');
      if (!mounted ||
          generation != _studentGeneration ||
          _studentId != studentId ||
          _examId != examId) return;
      setState(() {
        _card = res is Map<String, dynamic> ? res : null;
        if (_card == null) _error = 'Report card data is unavailable.';
      });
    } catch (e) {
      if (!mounted ||
          generation != _studentGeneration ||
          _studentId != studentId ||
          _examId != examId) return;
      setState(() => _error = friendlyError(e));
      _toast(friendlyError(e));
    }
  }

  Future<void> _download() async {
    if (_studentId == null || _examId == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await ApiService()
          .getBytes('/report-cards/students/$_studentId/pdf?exam_id=$_examId');
      final name = (_card?['student']?['name'] ?? 'student')
          .toString()
          .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
          .toLowerCase();
      final saved = await saveBytesFile(
          'report-card-$name.pdf', bytes, 'application/pdf');
      if (!mounted) return;
      _toast('Saved $saved');
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canPrint = auth.hasPermission('reports.view') ||
        auth.hasPermission('exams.manage') ||
        auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final body = _isLoading
        ? const Center(child: EduFlowLoadingIndicator())
        : _error != null
            ? Center(
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      OutlinedButton(
                          onPressed: _refresh, child: const Text('Try again')),
                    ])))
            : _studentId == null
                ? _directory(students: true)
                : _examId == null
                    ? _directory(students: false)
                    : Padding(
                        padding: const EdgeInsets.all(12),
                        child: _detail(isDark, canPrint));
    if (widget.initialStudent != null) {
      final studentName =
          (widget.initialStudent!['full_name'] ?? 'Student').toString();
      return Scaffold(
        appBar: AppBar(
          leading: EduFlowBackButton.maybe(context),
          title: EduFlowRecordTitle(
              title: widget.initialExamName ?? studentName,
              tag: widget.titleHeroTag,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge!
                  .copyWith(fontWeight: FontWeight.w700)),
        ),
        body: EduFlowPullRefresh(
            onRefresh: _refresh,
            enabled: !_isLoading && !_busy,
            child: SafeArea(top: false, child: EduFlowContentWidth(child: body))),
      );
    }
    return EduFlowModuleScaffold(
      title: 'Report cards',
      subtitle: 'One printable card per student per term',
      icon: Icons.assignment_rounded,
      refreshEnabled: !_isLoading && !_busy,
      onReload: _refresh,
      body: body,
    );
  }

  Widget _directory({required bool students}) {
    final records = students ? _students : _terms;
    final fields = students
        ? ['full_name', 'class_name', 'roll_number']
        : ['name', 'exam_type', 'start_date', 'end_date'];
    final shown = filterServiceDirectory(records, _query, fields);
    final page = _page
        .clamp(0, shown.isEmpty ? 0 : (shown.length - 1) ~/ _pageSize)
        .toInt();
    final rows = shown.skip(page * _pageSize).take(_pageSize).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ServiceDirectorySearch(
              hint: students ? 'Search students…' : 'Search report cards…',
              onChanged: (q) => setState(() {
                    _query = q;
                    _page = 0;
                  })),
          const SizedBox(height: 8),
          if (!students &&
              context.watch<AuthProvider>().hasPermission('exams.manage')) ...[
            Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                    icon: const EduFlowIcon(Icons.edit_calendar_outlined),
                    label: const Text('Manage term exams'),
                    onPressed: () async {
                      await openAcademicPage<void>(
                          context, (_) => const ExamsScreen());
                      if (mounted) await _refresh();
                    })),
            Text(
                'Term exams are school-wide. Add, edit or delete an exam in Exams; report cards appear after published marks are recorded.',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
          ],
          Text('${shown.length} ${students ? 'students' : 'report cards'}',
              style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Expanded(
              child: shown.isEmpty
                  ? ServiceDirectoryEmpty(
                      icon: students
                          ? Icons.people_outline
                          : Icons.assignment_outlined,
                      title: _query.trim().isNotEmpty
                          ? 'No matching records'
                          : students
                              ? 'No students'
                              : 'No report cards yet',
                      message: _query.trim().isNotEmpty
                          ? 'Try another search.'
                          : students
                              ? 'Students accessible to your account will appear here.'
                              : 'A card is built from recorded marks for a published exam.',
                    )
                  : EduFlowAdaptiveDirectoryList(
                      key: ValueKey(
                          'report-cards-${students ? 'students' : 'terms'}-$page-$_pageSize'),
                      padding: EdgeInsets.only(
                          bottom: AppShell.floatingBarPadding(context, 16)),
                      itemCount: rows.length,
                      gap: 6,
                      footer: shown.length > 10
                          ? EduFlowPaginator(
                              totalItems: shown.length,
                              page: page,
                              pageSize: _pageSize,
                              onPageChanged: (n) => setState(() => _page = n),
                              onPageSizeChanged: (n) => setState(() {
                                    _pageSize = n;
                                    _page = 0;
                                  }))
                          : null,
                      itemBuilder: (ctx, index) {
                        final row =
                            Map<String, dynamic>.from(rows[index] as Map);
                        final title = (row[students ? 'full_name' : 'name'] ??
                                (students ? 'Student' : 'Report card'))
                            .toString();
                        final caption =
                            (students ? row['class_name'] : row['start_date'])
                                ?.toString();
                        return ModuleDirectoryRow(
                          title: title,
                          caption: caption,
                          icon: students
                              ? Icons.person_outline
                              : Icons.assignment_outlined,
                          menuTooltip: students
                              ? 'Student report card actions'
                              : 'Report card actions',
                          onOpenWithIdentity: (identity) {
                            if (students && row['id'] is int) {
                              openAcademicPage<void>(
                                  context,
                                  (_) => ReportCardsScreen(
                                      initialStudent: row,
                                      titleHeroTag: identity));
                            } else if (!students &&
                                row['exam_id'] is int &&
                                widget.initialStudent != null) {
                              openAcademicPage<void>(
                                  context,
                                  (_) => ReportCardsScreen(
                                      initialStudent: widget.initialStudent,
                                      initialExamId: row['exam_id'] as int,
                                      initialExamName: title,
                                      titleHeroTag: identity));
                            }
                          },
                        );
                      },
                    )),
        ],
      ),
    );
  }

  Widget _detail(bool isDark, bool canPrint) {
    if (_studentId == null) {
      return ServiceDirectoryEmpty(
          icon: Icons.assignment_outlined,
          title:
              'Pick a student to see their report cards. A card is built from the marks already recorded for a published exam.');
    }
    if (_terms.isEmpty) {
      return ServiceDirectoryEmpty(
          icon: Icons.assignment_outlined,
          title:
              'This student has no published marks yet, so there is no report card to print.');
    }
    return ListView(
      children: [
        if (widget.initialExamId == null)
          EduFlowFilterMenu<int>(
            prefix: 'Exam',
            items: _terms.map((t) => t['exam_id'] as int).toList(),
            selectedItem: _examId ?? _terms.first['exam_id'] as int,
            labelBuilder: (id) =>
                _terms
                    .firstWhere((t) => t['exam_id'] == id)['name']
                    ?.toString() ??
                'Exam',
            onSelected: _pickTerm,
          ),
        const SizedBox(height: 14),
        if (_card == null)
          const Padding(
            padding: EdgeInsets.only(top: 30),
            child: Center(child: EduFlowLoadingIndicator()),
          )
        else
          EduFlowModuleCard(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_card!['school']?['name']?.toString() ?? '',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    '${_card!['student']?['name'] ?? ''}'
                    '${_card!['student']?['class_name'] != null ? ' · ${_card!['student']['class_name']}' : ''}'
                    ' · ${_card!['exam']?['name'] ?? ''}',
                    style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white70 : Colors.black54),
                  ),
                  const SizedBox(height: 14),
                  LayoutBuilder(builder: (context, constraints) {
                    final subjects = (_card!['subjects'] is List
                            ? _card!['subjects'] as List
                            : const [])
                        .whereType<Map>()
                        .toList();
                    if (constraints.maxWidth <
                        520 * MediaQuery.textScalerOf(context).scale(1)) {
                      return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final subject in subjects) ...[
                              Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                            '${subject['subject'] ?? 'Subject'}',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700)),
                                        const SizedBox(height: 4),
                                        Wrap(
                                            spacing: 12,
                                            runSpacing: 4,
                                            children: [
                                              Text(
                                                  '${subject['marks_obtained'] ?? '—'} / ${subject['max_marks'] ?? '—'} marks'),
                                              Text(
                                                  'Grade ${subject['grade_letter'] ?? '—'}'),
                                              Text(subject['passed'] == true
                                                  ? 'Pass'
                                                  : subject['passed'] == false
                                                      ? 'Fail'
                                                      : 'Not graded')
                                            ]),
                                      ])),
                              const Divider(height: 1)
                            ],
                            const SizedBox(height: 12),
                            Text(
                                "Total: ${_card!['total_obtained'] ?? '—'} / ${_card!['total_max'] ?? '—'} marks · ${_card!['result'] ?? 'Not graded'}",
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                          ]);
                    }
                    return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: constraints.maxWidth,
                          child: Table(
                            columnWidths: const {
                              0: FlexColumnWidth(2),
                              1: FlexColumnWidth(1),
                              2: FlexColumnWidth(1),
                              3: FlexColumnWidth(1),
                              4: FlexColumnWidth(1)
                            },
                            border: TableBorder(
                              horizontalInside: BorderSide(
                                  color:
                                      isDark ? Colors.white12 : Colors.black12),
                              bottom: BorderSide(
                                  color:
                                      isDark ? Colors.white24 : Colors.black26),
                            ),
                            children: [
                              TableRow(
                                decoration: BoxDecoration(
                                    color:
                                        (isDark ? Colors.white : Colors.black)
                                            .withValues(alpha: 0.04)),
                                children: const [
                                  _Head('Subject'),
                                  _Head('Marks'),
                                  _Head('Out of'),
                                  _Head('Grade'),
                                  _Head('Result'),
                                ],
                              ),
                              ...(_card!['subjects'] is List
                                      ? (_card!['subjects'] as List)
                                      : const [])
                                  .map((raw) {
                                final subject = raw as Map<String, dynamic>;
                                return TableRow(children: [
                                  _Cell(subject['subject']?.toString() ?? ''),
                                  _Cell('${subject['marks_obtained']}'),
                                  _Cell('${subject['max_marks']}'),
                                  _Cell(subject['grade_letter']?.toString() ??
                                      ''),
                                  _Cell(subject['passed'] == true
                                      ? 'Pass'
                                      : 'Fail'),
                                ]);
                              }),
                              TableRow(children: [
                                _Cell('Total', bold: true),
                                _Cell('${_card!['total_obtained']}',
                                    bold: true),
                                _Cell('${_card!['total_max']}', bold: true),
                                _Cell('', bold: true),
                                _Cell('${_card!['result']}'.toUpperCase(),
                                    bold: true),
                              ]),
                            ],
                          ),
                        ));
                  }),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 24,
                    runSpacing: 6,
                    children: [
                      _Fact('Percentage', '${_card!['percentage']}%'),
                      _Fact('Grade',
                          _card!['grade']?['grade']?.toString() ?? '-'),
                      _Fact('Scale',
                          _card!['grade_scale']?.toString() ?? 'not set'),
                      _Fact(
                          'Position',
                          _card!['position'] == null
                              ? '-'
                              : '${_card!['position']['position']} of ${_card!['position']['of']}'),
                      _Fact(
                          'Attendance',
                          _card!['attendance'] == null
                              ? 'not marked'
                              : '${_card!['attendance']['present']}/${_card!['attendance']['days']} days (${_card!['attendance']['percent']}%)'),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (canPrint)
                    Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: _busy ? null : _download,
                          icon: const EduFlowIcon(Icons.picture_as_pdf_rounded,
                              size: 18),
                          label: Text(_busy ? 'Preparing' : 'Download PDF'),
                        )),
                ],
              ),
            ),
          ),
        const SizedBox(height: 40),
      ],
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      child: Text(text,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.text, {this.bold = false});
  final String text;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
      child: Text(text,
          style: TextStyle(
              fontSize: 12,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 10, color: isDark ? Colors.white54 : Colors.black45)),
        Text(value, style: const TextStyle(fontSize: 13)),
      ],
    );
  }
}
