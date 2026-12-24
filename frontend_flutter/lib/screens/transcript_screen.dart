import '../core/responsive_layout.dart';
import '../widgets/eduflow_value_bar.dart';
import 'package:intl/intl.dart';
import '../widgets/eduflow_record_title.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/service_directory_controls.dart';
import '../state/auth_provider.dart';
import 'package:provider/provider.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/eduflow_pull_refresh.dart';
import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/eduflow_toast.dart';

/// A student's transcript: every exam they sat, by year, with marks, grade and result.
///
/// This is the paper a transfer certificate or a board application needs, so it reads
/// as a document rather than a dashboard.
class TranscriptScreen extends StatefulWidget {
  const TranscriptScreen({super.key, this.selectFirstStudent = false})
      : _initialStudent = null,
        _titleHeroTag = null;
  const TranscriptScreen._forStudent(this._initialStudent, this._titleHeroTag)
      : selectFirstStudent = false;
  final bool selectFirstStudent;
  final Map<String, dynamic>? _initialStudent;
  final Object? _titleHeroTag;

  @override
  State<TranscriptScreen> createState() => _TranscriptScreenState();
}

class _TranscriptScreenState extends State<TranscriptScreen> {
  List<dynamic> _students = [];
  Map<String, dynamic>? _student;
  Map<String, dynamic>? _transcript;
  bool _includeUnpublished = false;
  String _query = '';
  bool _isLoading = false;
  int _requestGeneration = 0;
  bool _loadingStudents = true;
  int _page = 0, _pageSize = 20;
  final _scroll = ScrollController();
  String? _studentError;
  bool get _directory =>
      widget._initialStudent == null && !widget.selectFirstStudent;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget._initialStudent != null) {
      _student = widget._initialStudent;
      _loadingStudents = false;
      _load();
    } else {
      _loadStudents();
    }
  }

  Future<void> _loadStudents() async {
    setState(() {
      _loadingStudents = true;
      _studentError = null;
    });
    try {
      final res = await ApiService().get('/students');
      if (!mounted) return;
      setState(() {
        _students =
            res is List ? res.whereType<Map<String, dynamic>>().toList() : [];
        _loadingStudents = false;
        if (widget.selectFirstStudent &&
            _student == null &&
            _students.isNotEmpty) {
          _student = _students.whereType<Map<String, dynamic>>().firstOrNull;
        }
      });
      if (_student != null) await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingStudents = false;
        _studentError = friendlyError(e);
      });
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  bool get _mayIncludeUnpublished {
    final auth = Provider.of<AuthProvider?>(context, listen: false);
    final user = auth?.user;
    final type = user?.userType.toLowerCase();
    final role = user?.roleKey.toLowerCase();
    return !const ['student', 'parent', 'guardian'].contains(type) &&
        !const ['student', 'parent', 'guardian'].contains(role);
  }

  Future<void> _load() async {
    final student = _student;
    if (student == null) return;
    final generation = ++_requestGeneration;
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get(
        '/exams/students/${student['id']}/transcript',
        queryParams: {
          if (_includeUnpublished && _mayIncludeUnpublished)
            'include_unpublished': true
        },
      );
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _transcript = res is Map<String, dynamic> ? res : null;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _transcript = null;
        _isLoading = false;
      });
      _toast(friendlyError(e));
    }
  }

  String _label(Map<String, dynamic> s) {
    final cls = s['class_name']?.toString();
    final name = _human(s['full_name']) ?? _human(s['name']) ?? 'Student';
    return cls == null || cls.isEmpty ? name : '$name · $cls';
  }

  void _search(String value) {
    setState(() {
      _query = value;
      _page = 0;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _openStudent(Map<String, dynamic> student, [Object? identity]) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => TranscriptScreen._forStudent(student, identity),
    ));
  }

  Widget _studentDirectory() {
    final students = _students
        .whereType<Map<String, dynamic>>()
        .where((s) => [
              s['full_name'],
              s['name'],
              s['class_name'],
              s['roll_number'],
              s['admission_number']
            ]
                .where((v) => v != null)
                .join(' ')
                .toLowerCase()
                .contains(_query.trim().toLowerCase()))
        .toList();
    final page = _page.clamp(
        0, students.isEmpty ? 0 : (students.length - 1) ~/ _pageSize);
    final shown = students.skip(page * _pageSize).take(_pageSize).toList();
    return EduFlowModuleScaffold(
      title: 'Transcripts',
      subtitle: 'Student exam results and academic history',
      icon: Icons.description_outlined,
      refreshEnabled: !_loadingStudents,
      onReload: _loadStudents,
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ServiceDirectorySearch(
                hint: 'Search students…', onChanged: _search),
            const SizedBox(height: 10),
            if (!_loadingStudents)
              Text('Students: ${students.length}',
                  style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Expanded(
                child: _loadingStudents
                    ? const Center(child: EduFlowLoadingIndicator())
                    : _studentError != null
                        ? Center(
                            child: TextButton(
                                onPressed: _loadStudents,
                                child: const Text(
                                    'Could not load students. Retry')))
                        : students.isEmpty
                            ? const ServiceDirectoryEmpty(
                                icon: Icons.person_search_outlined,
                                title: 'No students found')
                            : EduFlowAdaptiveDirectoryList(
                                controller: _scroll,
                                itemCount: shown.length,
                                itemBuilder: (context, index) {
                                  final student = shown[index];
                                  return ModuleDirectoryRow(
                                    title: _human(student['full_name']) ??
                                        _human(student['name']) ??
                                        'Student',
                                    icon: Icons.person_outline,
                                    caption: _human(student['class_name']),
                                    menuTooltip: 'Student transcript actions',
                                    onOpenWithIdentity: (identity) =>
                                        _openStudent(student, identity),
                                  );
                                },
                                footer: EduFlowPaginator(
                                  totalItems: students.length,
                                  page: page,
                                  pageSize: _pageSize,
                                  onPageChanged: (p) =>
                                      setState(() => _page = p),
                                  onPageSizeChanged: (s) => setState(() {
                                    _pageSize = s;
                                    _page = 0;
                                  }),
                                ),
                              )),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_directory) return _studentDirectory();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final exams = _transcript?['exams'] is List
        ? _transcript!['exams'] as List
        : <dynamic>[];
    final shown = exams
        .whereType<Map<String, dynamic>>()
        .where((e) =>
            (_mayIncludeUnpublished && _includeUnpublished) || _published(e))
        .where((e) =>
            _examName(e).toLowerCase().contains(_query.trim().toLowerCase()))
        .toList();
    final page =
        _page.clamp(0, shown.isEmpty ? 0 : (shown.length - 1) ~/ _pageSize);
    final pageExams = shown.skip(page * _pageSize).take(_pageSize).toList();
    final years = _transcript?['years'] is List
        ? _transcript!['years'] as List
        : <dynamic>[];
    final rawStudent = _transcript?['student'];
    final student = rawStudent is Map<String, dynamic> ? rawStudent : _student;

    final content = _loadingStudents
        ? const Center(child: EduFlowLoadingIndicator())
        : Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ServiceDirectorySearch(
                  key: ValueKey(_student?['id']),
                  hint: 'Search exam results…',
                  onChanged: _search,
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, bounds) => Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (widget._initialStudent == null)
                        SizedBox(
                          // Use the actual column width after its parent gutter;
                          // two fluid columns only when the content can fit.
                          width: bounds.maxWidth < 640
                              ? bounds.maxWidth
                              : (bounds.maxWidth - 8) / 2,
                          child: EduFlowSearchSelect<Map<String, dynamic>>(
                            value: _student,
                            decoration: const InputDecoration(
                              labelText: 'Student',
                              prefixIcon: EduFlowIcon(
                                  Icons.person_search_rounded,
                                  size: 20),
                            ),
                            items: [
                              for (final raw in _students
                                  .whereType<Map<String, dynamic>>())
                                DropdownMenuItem<Map<String, dynamic>>(
                                  value: raw,
                                  child: Text(_label(raw)),
                                ),
                            ],
                            onChanged: (s) {
                              setState(() {
                                _requestGeneration++;
                                _isLoading = false;
                                _student = s;
                                _transcript = null;
                                _query = '';
                                _page = 0;
                              });
                              if (s != null) _load();
                            },
                            searchLabelBuilder: (item) =>
                                "${_label(item.value!)} ${item.value!['admission_number'] ?? ''}",
                          ),
                        ),
                      if (_mayIncludeUnpublished)
                        EduFlowFilterMenu<bool>(
                          items: const [false, true],
                          selectedItem: _includeUnpublished,
                          prefix: 'Exams',
                          labelBuilder: (v) => v
                              ? 'Include unpublished exams'
                              : 'Published only',
                          onSelected: (v) {
                            setState(() {
                              _includeUnpublished = v;
                              _page = 0;
                            });
                            if (_student != null) _load();
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: _student == null
                      ? Center(
                          child: Text(
                            'Pick a student to see their transcript: every exam, subject, mark and the grade on your own scale.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 13,
                                color:
                                    isDark ? Colors.white60 : Colors.black54),
                          ),
                        )
                      : _isLoading
                          ? const Center(child: EduFlowLoadingIndicator())
                          : _transcript == null
                              ? Center(
                                  child: Text(
                                    'Could not load this transcript.',
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: isDark
                                            ? Colors.white60
                                            : Colors.black54),
                                  ),
                                )
                              : EduFlowAdaptiveDirectoryList(
                                  controller: _scroll,
                                  itemCount: pageExams.length,
                                  header: [
                                    _header(student, years),
                                    if (shown.isEmpty)
                                      ServiceDirectoryEmpty(
                                          icon: Icons.search,
                                          title: _query.trim().isEmpty
                                              ? 'No published exam results for this student yet.'
                                              : 'No matching exam results'),
                                  ],
                                  itemBuilder: (context, index) =>
                                      _examCard(pageExams[index], isDark),
                                  footer: shown.isNotEmpty
                                      ? EduFlowPaginator(
                                          totalItems: shown.length,
                                          page: page,
                                          pageSize: _pageSize,
                                          onPageChanged: (p) =>
                                              setState(() => _page = p),
                                          onPageSizeChanged: (size) =>
                                              setState(() {
                                            _pageSize = size;
                                            _page = 0;
                                          }),
                                        )
                                      : null,
                                ),
                ),
              ],
            ),
          );
    if (widget._initialStudent != null) {
      return Scaffold(
        appBar: AppBar(
            leading: const EduFlowBackButton(),
            title: EduFlowRecordTitle(
                title: _human(widget._initialStudent!['full_name']) ??
                    _human(widget._initialStudent!['name']) ??
                    'Student',
                tag: widget._titleHeroTag,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge!
                    .copyWith(fontWeight: FontWeight.w700))),
        body: SafeArea(
            top: false,
            child: EduFlowPullRefresh(
                onRefresh: _load,
                enabled: !_isLoading,
                child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: EduFlowResponsive.recordMaxWidth),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 10, 16, 0),
                                  child: Text('Transcript',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge)),
                              Expanded(child: content)
                            ]))))),
      );
    }
    return EduFlowModuleScaffold(
        title: 'Transcripts',
        subtitle: 'Student exam results and academic history',
        icon: Icons.description_outlined,
        refreshEnabled: !_loadingStudents && !_isLoading,
        onReload: _student == null ? _loadStudents : _load,
        body: content);
  }

  static String? _human(dynamic value) {
    if (value is Map) {
      return _human(value['name']) ??
          _human(value['full_name']) ??
          _human(value['grade']) ??
          _human(value['grade_letter']);
    }
    if (value is num || value is String) {
      final v = value.toString().trim();
      if (v.isNotEmpty && !v.startsWith('{')) return v;
    }
    return null;
  }

  static String? _displayDate(String? value) {
    if (value == null) return null;
    final parsed = DateTime.tryParse(value);
    return parsed == null ? value : DateFormat('d MMM yyyy').format(parsed);
  }

  static String? _readableType(String? value) {
    if (value == null || value.isEmpty) return value;
    final label = value.replaceAll('_', ' ');
    return label[0].toUpperCase() + label.substring(1);
  }

  static String _examName(Map<String, dynamic> exam) =>
      _human(exam['exam']) ?? _human(exam['name']) ?? 'Exam';

  static bool _published(Map<String, dynamic> exam) => exam['published'] is bool
      ? exam['published'] == true
      : exam['exam'] is Map && exam['exam']['is_published'] == true;

  Widget _header(Map<String, dynamic>? student, List<dynamic> years) {
    final name = _human(student?['full_name']) ??
        _human(student?['name']) ??
        _human(_student?['full_name']) ??
        _human(_student?['name']) ??
        'Student';
    final className =
        _human(student?['class_name']) ?? _human(_student?['class_name']);
    return ModuleDirectoryRow(
      title: name,
      icon: Icons.person_outline,
      menuTooltip: 'Transcript student actions',
      caption: className,
      onOpenWithIdentity: (identity) => showReadOnlyRecord(context,
          titleHeroTag: identity,
          heading: 'Transcript student',
          title: name,
          icon: Icons.person_outline,
          fields: {
            'Class': className,
            'Roll number': student?['roll_number'],
            'Admission number': student?['admission_number'],
            'Date of birth':
                _human(student?['date_of_birth']) ?? _human(student?['dob']),
            'Grade scale': _human(_transcript?['grade_scale']),
            for (final year in years.whereType<Map>())
              '${_human(year['academic_year']) != null ? 'Academic year' : 'Year'} ${_human(year['academic_year']) ?? _human(year['year']) ?? ''}':
                  '${year['exams'] ?? 0} exam(s)${year['best_percentage'] == null ? '' : ' · best ${year['best_percentage']}%'}',
          }),
    );
  }

  Widget _examCard(Map<String, dynamic> exam, bool isDark) {
    final subjects = exam['subjects'] is List
        ? (exam['subjects'] as List).whereType<Map>().toList()
        : <Map>[];
    final result = _human(exam['result']);
    final published = _published(exam);
    final source = exam['exam'];
    final start = _human(exam['start_date']) ??
        (source is Map ? _human(source['start_date']) : null);
    final name = _examName(exam);
    final normalized = result?.toLowerCase();
    final statusColor = normalized == 'pass' || normalized == 'passed'
        ? (isDark ? Colors.green.shade300 : Colors.green.shade800)
        : normalized == 'fail' || normalized == 'failed'
            ? (isDark ? Colors.red.shade300 : Colors.red.shade800)
            : null;
    return ModuleDirectoryRow(
      icon: Icons.description_outlined,
      title: name,
      menuTooltip: 'Exam result actions',
      captionColor: statusColor,
      caption: [
        if (!published) 'Unpublished',
        if (result != null) result.toUpperCase(),
        if (start != null) _displayDate(start)!,
      ].join(' · '),
      onOpenWithIdentity: (identity) => showReadOnlyRecord(context,
          titleHeroTag: identity,
          heading: 'Exam result',
          metricLabel: 'Percentage',
          supplementalBuilder: (ctx) =>
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Subject scores',
                    style: Theme.of(ctx).textTheme.titleMedium),
                const SizedBox(height: 10),
                LayoutBuilder(builder: (context, bounds) {
                  final columns = EduFlowResponsive.directoryColumns(
                      bounds.maxWidth,
                      MediaQuery.textScalerOf(context).scale(14),
                      minimumCardWidth: 226,
                      maxColumns: 3);
                  final width = EduFlowResponsive.directoryCardWidth(
                      bounds.maxWidth, columns);
                  return Wrap(
                    alignment: subjects.length < columns
                        ? WrapAlignment.start
                        : WrapAlignment.center,
                    spacing: EduFlowResponsive.directoryGap,
                    runSpacing: 10,
                    children: [
                      for (final sub in subjects)
                        SizedBox(
                            width: width,
                            child: EduFlowCard(
                              padding: const EdgeInsets.all(12),
                              child: Row(children: [
                                if (EduFlowValueBar.fraction(
                                        sub['marks_obtained'],
                                        sub['max_marks']) !=
                                    null) ...[
                                  EduFlowValueBar(
                                      value: sub['marks_obtained'],
                                      total: sub['max_marks'],
                                      label: 'Subject marks',
                                      size: 56),
                                  const SizedBox(width: 12),
                                ],
                                Expanded(
                                    child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        _human(sub['subject']) ??
                                            _human(sub['subject_name']) ??
                                            'Subject',
                                        style:
                                            Theme.of(ctx).textTheme.titleSmall),
                                    const SizedBox(height: 4),
                                    Text(
                                        '${sub['marks_obtained'] ?? '—'} / ${sub['max_marks'] ?? '—'} marks',
                                        style:
                                            Theme.of(ctx).textTheme.bodySmall),
                                  ],
                                )),
                              ]),
                            )),
                    ],
                  );
                }),
              ]),
          title: name,
          icon: Icons.description_outlined,
          fields: {
            'Publication': published ? 'Published' : 'Unpublished',
            'Result': result,
            'Date': _displayDate(start),
            'Exam type': _readableType(_human(exam['exam_type']) ??
                (source is Map ? _human(source['exam_type']) : null)),
            'End date': _displayDate(_human(exam['end_date']) ??
                (source is Map ? _human(source['end_date']) : null)),
            for (var i = 0; i < subjects.length; i++)
              '${i + 1}. ${_human(subjects[i]['subject']) ?? _human(subjects[i]['subject_name']) ?? 'Subject'}':
                  'Marks ${subjects[i]['marks_obtained'] ?? '-'} / ${subjects[i]['max_marks'] ?? '-'}'
                      '${_human(subjects[i]['grade_letter']) == null ? '' : ' · Grade ${_human(subjects[i]['grade_letter'])}'}'
                      '${subjects[i]['passed'] is! bool ? '' : subjects[i]['passed'] == true ? ' · Passed' : ' · Not passed'}',
            'Total marks':
                '${exam['total_obtained'] ?? '-'} / ${exam['total_max'] ?? '-'}',
            'Percentage':
                exam['percentage'] == null ? null : "${exam['percentage']}%",
            'Grade': _human(exam['grade']),
            if (exam['grade'] is Map) 'Grade points': exam['grade']['points'],
            if (exam['grade'] is Map && exam['grade']['passed'] is bool)
              'Grade criterion':
                  exam['grade']['passed'] == true ? 'Passed' : 'Not passed',
          }),
    );
  }
}
