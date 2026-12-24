import '../widgets/eduflow_date_picker.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/eduflow_pull_refresh.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_paginator.dart';

import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';

import '../widgets/app_shell.dart';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../state/hierarchy_provider.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_edit_guard.dart';
import '../widgets/eduflow_scroll_fab.dart';
import '../widgets/student_form_controls.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/student_registration_wizard.dart';
import '../widgets/tier_architecture_widgets.dart';

class StudentServicesScreen extends StatefulWidget {
  const StudentServicesScreen({super.key});

  @override
  State<StudentServicesScreen> createState() => _StudentServicesScreenState();
}

class _StudentServicesScreenState extends State<StudentServicesScreen> {
  int _selectedModule = 0;
  bool _isLoading = true;
  bool _loadingTranscript = false;
  int _transcriptRequest = 0;
  int _dataRequest = 0;

  List<dynamic> _students = [];
  List<dynamic> _classes = [];
  List<dynamic> _exams = [];
  List<dynamic> _examGrades = [];
  List<dynamic> _apiCertificates = [];
  Map<String, dynamic>? _attSummary;
  Map<String, dynamic>? _dashOverview;
  Map<String, dynamic>? _reportAtt;
  Map<String, dynamic>? _reportFees;
  Map<String, dynamic>? _reportAcademics;
  Map<String, dynamic>? _reportPayroll;

  int? _selectedStudentId;
  bool _editingKyc = false;
  bool _issuingCredential = false;
  String _studentQuery = "";
  String _credentialQuery = '';
  final _activityQueries = <String, String>{};
  final _studentSearchController = TextEditingController();
  int? _selectedExamId;
  String _certType = 'id_card';

  // Local fallbacks when mounted without HierarchyProvider in isolated tests
  final Map<String, Map<String, String>> _localKyc = {};
  final List<Map<String, dynamic>> _localIssued = [];
  final List<Map<String, dynamic>> _localSports = [];
  final List<Map<String, dynamic>> _localMatches = [];
  final List<Map<String, dynamic>> _localPeSessions = [];
  final List<Map<String, dynamic>> _localClubs = [];
  final List<Map<String, dynamic>> _localClubEvents = [];

  static const List<String> _modules = [
    'Registration & KYC',
    'Reports & Analytics',
    'Certifications',
    'Sports & Athletics',
    'Clubs & Awards',
  ];

  static const List<String> _kycDocs = [
    'Birth Certificate',
    'Transfer Certificate',
    'Address Proof',
    'Photo ID',
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _studentSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final request = ++_dataRequest;
    setState(() => _isLoading = true);
    await HierarchyProvider.maybeOf(
      context,
      listen: false,
    )?.ensureLocalLoaded();
    final results = await Future.wait<dynamic>([
      ApiService().get('/students').catchError((_) => const []),
      ApiService().get('/classes').catchError((_) => const []),
      ApiService().get('/exams').catchError((_) => const []),
      ApiService().get('/attendance/summary').catchError((_) => null),
      ApiService().get('/dashboard/overview').catchError((_) => null),
      ApiService().get('/certificates').catchError((_) => const []),
      ApiService().get('/reports/attendance').catchError((_) => null),
      ApiService().get('/reports/fees').catchError((_) => null),
      ApiService().get('/reports/academics').catchError((_) => null),
      ApiService().get('/reports/payroll').catchError((_) => null),
    ]);
    if (!mounted || request != _dataRequest) return;
    final examsList = results[2] is List ? results[2] as List : const [];
    final availableExams = examsList.whereType<Map>();
    final initialExamId =
        availableExams.any(
          (exam) => HierarchyAdapter.asInt(exam['id']) == _selectedExamId,
        )
        ? _selectedExamId
        : (availableExams.isNotEmpty
              ? HierarchyAdapter.asInt(availableExams.first['id'])
              : null);

    setState(() {
      _students = results[0] is List ? results[0] as List : [];
      _classes = results[1] is List ? results[1] as List : [];
      _exams = examsList;
      _attSummary = results[3] is Map
          ? Map<String, dynamic>.from(results[3] as Map)
          : null;
      _dashOverview = results[4] is Map
          ? Map<String, dynamic>.from(results[4] as Map)
          : null;
      _apiCertificates = results[5] is List ? results[5] as List : [];
      _reportAtt = results[6] is Map
          ? Map<String, dynamic>.from(results[6] as Map)
          : null;
      _reportFees = results[7] is Map
          ? Map<String, dynamic>.from(results[7] as Map)
          : null;
      _reportAcademics = results[8] is Map
          ? Map<String, dynamic>.from(results[8] as Map)
          : null;
      _reportPayroll = results[9] is Map
          ? Map<String, dynamic>.from(results[9] as Map)
          : null;
      final availableStudents = _students.whereType<Map>();
      if (!availableStudents.any(
        (student) =>
            HierarchyAdapter.asInt(student['id']) == _selectedStudentId,
      )) {
        _selectedStudentId = null;
      }
      _selectedExamId = initialExamId;
      _isLoading = false;
    });

    if (initialExamId != null) {
      await _loadExamGrades(initialExamId);
    } else if (mounted) {
      _transcriptRequest++;
      setState(() {
        _examGrades = const [];
        _loadingTranscript = false;
      });
    }
  }

  Future<void> _loadExamGrades(int examId) async {
    final request = ++_transcriptRequest;
    setState(() => _loadingTranscript = true);
    try {
      final res = await ApiService().get('/exams/$examId/grades');
      if (!mounted || request != _transcriptRequest) return;
      setState(() {
        _examGrades = res is List ? res : const [];
        _loadingTranscript = false;
      });
    } catch (_) {
      if (!mounted || request != _transcriptRequest) return;
      setState(() {
        _examGrades = const [];
        _loadingTranscript = false;
      });
    }
  }

  Map<String, dynamic>? get _selectedStudent {
    for (final s in _students) {
      if (s is Map && HierarchyAdapter.asInt(s['id']) == _selectedStudentId) {
        return Map<String, dynamic>.from(s);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final hierarchy = HierarchyProvider.maybeOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop =
        MediaQuery.of(context).size.width >= 1024 &&
        MediaQuery.textScalerOf(context).scale(14) <= 18;

    return Scaffold(
      backgroundColor: isDark
          ? AppConstants.darkBackground
          : AppConstants.lightBackground,
      appBar: context.findAncestorWidgetOfExactType<AppShell>() != null
          ? null
          : AppBar(
              leading: EduFlowBackButton.maybe(context),
              title: const Text(
                'Student Services & Credentials',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
      floatingActionButton:
          _selectedModule == 0 &&
              _selectedStudentId == null &&
              auth.hasPermission('students.manage')
          ? EduFlowAdaptiveFab(
              onPressed: _openQuickAdmissionSheet,
              icon: const EduFlowIcon(Icons.add_rounded),
              label: const Text('New Admission'),
            )
          : null,
      body: EduFlowPullRefresh(
        onRefresh: _loadData,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isLoading) const LinearProgressIndicator(minHeight: 2),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: EduFlowFilterTabs<int>(
                items: List.generate(_modules.length, (i) => i),
                selectedItem: _selectedModule,
                labelBuilder: (i) => _modules[i],
                onSelected: (i) => setState(() {
                  _selectedModule = i;
                  _editingKyc = false;
                  _issuingCredential = false;
                }),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                key: ValueKey('student-module-scroll-$_selectedModule'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  isDesktop ? 24 : 16,
                  8,
                  isDesktop ? 24 : 16,
                  AppShell.floatingFabPadding(
                    context,
                    hasFab:
                        _selectedModule == 0 &&
                        _selectedStudentId == null &&
                        auth.hasPermission('students.manage'),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KeyedSubtree(
                      key: ValueKey('student-module-$_selectedModule'),
                      child: _buildModule(auth, hierarchy, isDark, isDesktop),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModule(
    AuthProvider auth,
    HierarchyProvider? hierarchy,
    bool isDark,
    bool isDesktop,
  ) {
    switch (_selectedModule) {
      case 0:
        return _buildRegistrationKyc(auth, hierarchy, isDark, isDesktop);
      case 1:
        return _buildReportsAnalytics(auth, isDark, isDesktop);
      case 2:
        return _buildCertifications(auth, hierarchy, isDark, isDesktop);
      case 3:
        return _buildSportsAthletics(hierarchy, isDark);
      case 4:
      default:
        return _buildClubsAwards(hierarchy, isDark);
    }
  }

  void _chooseStudent(Map student) {
    setState(() {
      _selectedStudentId = HierarchyAdapter.asInt(student['id']);
      _editingKyc = false;
    });
  }

  Widget _studentDirectory() {
    final rows = filterServiceDirectory(_students, _studentQuery, [
      'full_name',
      'class_name',
      'roll_number',
      'admission_number',
    ]).whereType<Map>().toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ServiceDirectorySearch(
          hint: 'Search students…',
          controller: _studentSearchController,
          onChanged: (q) => setState(() => _studentQuery = q),
        ),
        const SizedBox(height: 10),
        if (rows.isEmpty)
          const ServiceDirectoryEmpty(
            icon: Icons.people_outline,
            title: 'No matching students',
          )
        else
          _PagedServiceRecords<Map>(
            key: ValueKey(
              'student-service-directory-$_selectedModule-$_studentQuery',
            ),
            records: rows,
            adaptiveDirectory: true,
            rowBuilder: (student) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ModuleDirectoryRow(
                title: student['full_name']?.toString() ?? 'Student',
                caption: student['class_name']?.toString(),
                icon: Icons.person_outline,
                menuTooltip: 'Student actions',
                onOpen: () => _chooseStudent(student),
              ),
            ),
          ),
      ],
    );
  }

  Widget _studentBack() => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: () => setState(() {
        _selectedStudentId = null;
        _editingKyc = false;
      }),
      icon: const EduFlowIcon(Icons.arrow_back_rounded),
      label: const Text('All students'),
    ),
  );

  // ---- Module 1: Registration, Online Admissions, KYC & Digital ID ----
  Widget _buildRegistrationKyc(
    AuthProvider auth,
    HierarchyProvider? hierarchy,
    bool isDark,
    bool isDesktop,
  ) {
    final s = _selectedStudent;
    final orgName = auth.org?.name ?? 'EduFlow Institution';
    final orgSlug = auth.org?.slug ?? 'EDU';
    final canAdmit = auth.hasPermission('students.manage');

    final controlsPane = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (s == null) ...[
          _studentDirectory(),
        ] else ...[
          _studentBack(),
          Text(
            s['full_name']?.toString() ?? 'Student',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (s != null) ...[
            const SizedBox(height: 14),
            EduFlowCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Document Verification & KYC Checklist',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: TierPalette.textPrimary(isDark),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _editingKyc
                        ? 'Mark each admission document as Verified or Flagged for follow-up.'
                        : 'Document verification status',
                    style: TextStyle(
                      fontSize: 12,
                      color: TierPalette.textSecondary(isDark),
                    ),
                  ),
                  if (canAdmit)
                    TextButton.icon(
                      onPressed: () =>
                          setState(() => _editingKyc = !_editingKyc),
                      icon: EduFlowIcon(
                        _editingKyc ? Icons.check_rounded : Icons.edit_outlined,
                      ),
                      label: Text(
                        _editingKyc ? 'Done editing' : 'Edit checklist',
                      ),
                    ),
                  const SizedBox(height: 10),
                  ..._kycDocs.map((doc) {
                    final key = '${s['id']}';
                    final map =
                        hierarchy?.kycStatusForStudent(key) ??
                        _localKyc[key] ??
                        const {};
                    final status = map[doc] ?? 'pending';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: TierPalette.subtleSurface(isDark),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: TierPalette.hairlineBorder(isDark),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const EduFlowIcon(
                                Icons.description_outlined,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      doc,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                        color: TierPalette.textPrimary(isDark),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    status == 'verified'
                                        ? EduFlowStatusBadge.active(
                                            label: 'VERIFIED',
                                            showArrow: false,
                                          )
                                        : (status == 'flagged'
                                              ? EduFlowStatusBadge.general(
                                                  label: 'FLAGGED',
                                                )
                                              : EduFlowStatusBadge.pending(
                                                  label: 'PENDING',
                                                  showArrow: false,
                                                )),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (canAdmit && _editingKyc)
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton(
                                  onPressed: () async {
                                    final next = status == 'verified'
                                        ? 'pending'
                                        : 'verified';
                                    if (hierarchy != null) {
                                      await hierarchy.setStudentKycStatus(
                                        key,
                                        doc,
                                        next,
                                      );
                                    } else {
                                      setState(() {
                                        final cur = Map<String, String>.from(
                                          _localKyc[key] ?? {},
                                        );
                                        cur[doc] = next;
                                        _localKyc[key] = cur;
                                      });
                                    }
                                  },
                                  child: Text(
                                    status == 'verified'
                                        ? 'Unverify'
                                        : 'Verify',
                                  ),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    final next = status == 'flagged'
                                        ? 'pending'
                                        : 'flagged';
                                    if (hierarchy != null) {
                                      await hierarchy.setStudentKycStatus(
                                        key,
                                        doc,
                                        next,
                                      );
                                    } else {
                                      setState(() {
                                        final cur = Map<String, String>.from(
                                          _localKyc[key] ?? {},
                                        );
                                        cur[doc] = next;
                                        _localKyc[key] = cur;
                                      });
                                    }
                                  },
                                  child: Text(
                                    status == 'flagged' ? 'Clear' : 'Flag',
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ],
    );

    final idPreview = s != null
        ? DigitalIdAndCertificateCard(
            mode: 'id_card',
            institutionName: orgName,
            studentName: '${s['full_name'] ?? 'Student'}',
            classLabel: '${s['class_name'] ?? 'Assigned Class'}',
            admissionNumber: HierarchyAdapter.asStr(
              s['admission_number'] ?? s['roll_number'],
              'ADM-${s['id']}',
            ),
            serialNumber: HierarchyAdapter.generateCredentialSerial(
              orgSlug: orgSlug,
              admissionOrRoll: HierarchyAdapter.asStr(
                s['admission_number'] ?? s['roll_number'],
                '${s['id']}',
              ),
              kind: 'IDC',
            ),
            bloodGroup: s['blood_group']?.toString(),
            emergencyContact: s['phone']?.toString(),
          )
        : const EduFlowCard(
            child: Text(
              'Enroll or select a student to preview their Digital ID Card.',
            ),
          );

    if (isDesktop && s != null) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 6, child: controlsPane),
          const SizedBox(width: 16),
          Expanded(flex: 5, child: idPreview),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        controlsPane,
        if (s != null) ...[const SizedBox(height: 14), idPreview],
      ],
    );
  }

  Future<void> _openQuickAdmissionSheet() async {
    final changed = await showStudentRegistrationWizard(
      context,
      classes: _classes,
    );
    if (!changed || !mounted) return;
    await _loadData();
    if (!mounted) return;
    await HierarchyProvider.maybeOf(
      context,
      listen: false,
    )?.refreshAll(force: true);
  }

  // ---- Module 2: Reports, Academic Transcripts, Attendance Analytics & Branch Reports ----
  Widget _buildReportsAnalytics(
    AuthProvider auth,
    bool isDark,
    bool isDesktop,
  ) {
    final summaries = HierarchyAdapter.buildWingSummaries(
      classes: _classes,
      students: _students,
      faculty: const [],
      exams: _exams,
      institutionType: auth.org?.institutionType,
    );
    final attRate = HierarchyAdapter.asDouble(
      _attSummary?['attendance_rate_percent'] ??
          _dashOverview?['kpis']?['today_attendance_percent'],
      0.0,
    );
    final maxCount = summaries.fold<int>(
      1,
      (m, w) => w.studentCount > m ? w.studentCount : m,
    );

    final s = _selectedStudent;
    final filteredGrades = s == null
        ? _examGrades
        : _examGrades
              .whereType<Map>()
              .where(
                (g) =>
                    HierarchyAdapter.asInt(g['student_id']) ==
                    HierarchyAdapter.asInt(s['id']),
              )
              .toList();
    // A selected student's transcript must never fall back to another
    // student's grades when no results exist for the selected examination.
    final effectiveGrades = s == null ? const <dynamic>[] : filteredGrades;
    final transcriptSummary = HierarchyAdapter.buildStudentTranscriptSummary(
      effectiveGrades,
    );

    final analyticsPane = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EduFlowCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(
            children: [
              _serviceRecord(
                Icons.fact_check_rounded,
                '${attRate.toStringAsFixed(1)}%',
                'Attendance Analytics',
              ),
              const Divider(height: 1),
              _serviceRecord(
                Icons.people_alt_rounded,
                '${_students.length} enrolled',
                '${_classes.length} Classes',
              ),
              const Divider(height: 1),
              _serviceRecord(
                Icons.assignment_turned_in_rounded,
                '${_exams.length} Exam Cycles',
                'Transcripts',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Wing Enrollment & Performance Distribution',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: TierPalette.textPrimary(isDark),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 200,
                child: BarChart(
                  BarChartData(
                    maxY: ((maxCount / 5).ceil() * 5 + 5).toDouble(),
                    borderData: FlBorderData(show: false),
                    gridData: const FlGridData(
                      show: true,
                      drawVerticalLine: false,
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 42,
                          interval: ((maxCount / 4).ceil().clamp(
                            1,
                            100000,
                          )).toDouble(),
                          getTitlesWidget: (value, meta) {
                            final interval = (maxCount / 4).ceil().clamp(
                              1,
                              100000,
                            );
                            if (value != 0 &&
                                (value % interval != 0 ||
                                    meta.max - value < interval * .5))
                              return const SizedBox.shrink();
                            return Text(
                              value.toInt().toString(),
                              style: const TextStyle(fontSize: 10),
                            );
                          },
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          getTitlesWidget: (val, _) {
                            final idx = val.toInt();
                            if (idx < 0 || idx >= summaries.length) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                summaries[idx].wing.label.split(' ').first,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: TierPalette.textSecondary(isDark),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: List.generate(summaries.length, (i) {
                      return BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: summaries[i].studentCount.toDouble(),
                            color: summaries[i].wing.color,
                            width: 26,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(8),
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Branch & Wing Performance Reports',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: TierPalette.textPrimary(isDark),
                ),
              ),
              const SizedBox(height: 10),
              if (auth.campuses.isNotEmpty)
                _PagedServiceRecords(
                  key: const ValueKey('student-service-branches'),
                  records: auth.campuses,
                  rowBuilder: (c) => _serviceRecord(
                    c.isMain ? Icons.star_rounded : Icons.apartment_rounded,
                    '${c.name}${c.isMain ? ' (Main Branch)' : ''}',
                    '${_classes.length} classes · ${attRate.toStringAsFixed(0)}% attendance',
                  ),
                ),
              Divider(color: TierPalette.hairlineBorder(isDark)),
              if (_reportAtt != null ||
                  _reportFees != null ||
                  _reportAcademics != null ||
                  _reportPayroll != null) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (_reportFees != null)
                        Chip(
                          label: Text(
                            'Fee Collection: ${_reportFees!['collection_rate_percent'] ?? 0}%',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      if (_reportAcademics != null)
                        Chip(
                          label: Text(
                            'Exam Pass Rate: ${_reportAcademics!['overall_pass_rate_percent'] ?? 0}%',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      if (_reportPayroll != null)
                        Chip(
                          label: Text(
                            'Payroll Net: ${auth.org?.currency ?? 'INR'} ${_reportPayroll!['total_net'] ?? 0}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              ...summaries.map(
                (w) => _serviceRecord(
                  Icons.school_rounded,
                  '${w.wing.label} (${w.wing.gradeBand})',
                  '${w.studentCount} students · ${w.classCount} sections',
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final transcriptPane = EduFlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Academic Transcript Studio',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15.5,
              color: TierPalette.textPrimary(isDark),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            s != null
                ? 'Student: ${s['full_name']} (${s['class_name'] ?? 'Enrolled'})'
                : 'Cumulative exam marksheet & grade average',
            style: TextStyle(
              fontSize: 12,
              color: TierPalette.textSecondary(isDark),
            ),
          ),
          const SizedBox(height: 12),
          if (s == null)
            _studentDirectory()
          else ...[
            _studentBack(),
            if (_exams.isNotEmpty)
              EduFlowSearchSelect<int>(
                value:
                    _exams.any(
                      (e) => HierarchyAdapter.asInt(e['id']) == _selectedExamId,
                    )
                    ? _selectedExamId
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Examination Cycle',
                ),
                items: _exams
                    .map(
                      (e) => DropdownMenuItem<int>(
                        value: HierarchyAdapter.asInt(e['id']),
                        child: Text(
                          '${e['name']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _selectedExamId = v);
                  _loadExamGrades(v);
                },
              ),
            const SizedBox(height: 12),
            if (_loadingTranscript)
              const LinearProgressIndicator(minHeight: 2)
            else if (effectiveGrades.isEmpty)
              Text(
                'No published marks recorded for this examination cycle yet.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: TierPalette.textSecondary(isDark),
                ),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: _transcriptBadge(
                      'Average Score',
                      '${transcriptSummary['average_marks']}',
                      Theme.of(context).colorScheme.primary,
                      isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _transcriptBadge(
                      'Overall Grade',
                      '${transcriptSummary['overall_grade']}',
                      const Color(0xFF10B981),
                      isDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _PagedServiceRecords(
                key: ValueKey(
                  'student-service-transcript-$_selectedStudentId-$_selectedExamId',
                ),
                records: effectiveGrades,
                rowBuilder: (g) => Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: TierPalette.subtleSurface(isDark),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: TierPalette.hairlineBorder(isDark),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${g['subject_name'] ?? 'Subject'}',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                            color: TierPalette.textPrimary(isDark),
                          ),
                        ),
                      ),
                      Text(
                        '${g['marks_obtained'] ?? '-'} (${g['grade_letter'] ?? 'N/A'})',
                        style: TierPalette.tabular(
                          TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );

    if (isDesktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 6, child: analyticsPane),
          const SizedBox(width: 16),
          Expanded(flex: 5, child: transcriptPane),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [analyticsPane, const SizedBox(height: 14), transcriptPane],
    );
  }

  Widget _transcriptBadge(
    String label,
    String value,
    Color accent,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: TierPalette.softTint(accent, isDark),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: TierPalette.textSecondary(isDark),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TierPalette.tabular(
              TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---- Module 3: Certifications & Verifiable Credentials ----
  Widget _buildCertifications(
    AuthProvider auth,
    HierarchyProvider? hierarchy,
    bool isDark,
    bool isDesktop,
  ) {
    final s = _selectedStudent;
    final orgName = auth.org?.name ?? 'EduFlow Institution';
    final orgSlug = auth.org?.slug ?? 'EDU';
    final issued = hierarchy?.issuedCredentials ?? _localIssued;
    final shownCredentials = filterServiceDirectory(
      _apiCertificates,
      _credentialQuery,
      [
        'recipient_name',
        'certificate_type',
        'certificate_number',
        'verification_code',
        'status',
      ],
    );
    final shownLocal = filterServiceDirectory(issued, _credentialQuery, [
      'student_name',
      'type',
      'serial',
    ]);

    final admNo = s != null
        ? HierarchyAdapter.asStr(
            s['admission_number'] ?? s['roll_number'],
            'ADM-${s['id']}',
          )
        : 'Not selected';
    final serial = HierarchyAdapter.generateCredentialSerial(
      orgSlug: orgSlug,
      admissionOrRoll: admNo,
      kind: _certType == 'tc'
          ? 'TC'
          : (_certType == 'graduation'
                ? 'GRD'
                : (_certType == 'badge' ? 'BDG' : 'IDC')),
    );

    final previewCard = DigitalIdAndCertificateCard(
      mode: _certType,
      institutionName: orgName,
      studentName: s != null ? '${s['full_name']}' : 'No student selected',
      classLabel: s != null
          ? '${s['class_name'] ?? 'Class'}'
          : 'Select a student',
      admissionNumber: admNo,
      serialNumber: serial,
      bloodGroup: s?['blood_group']?.toString(),
      emergencyContact: s?['phone']?.toString(),
      subtitle: _certType == 'tc'
          ? 'Certifies good conduct and academic clearance for institution transfer.'
          : (_certType == 'graduation'
                ? 'Awarded for successful completion of curriculum and exemplary character.'
                : (_certType == 'badge'
                      ? 'Verified Academic Excellence, STEM & Leadership Digital Credential.'
                      : null)),
    );

    final controlsPane = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (auth.hasPermission('certificates.manage'))
              FilledButton.icon(
                onPressed: () =>
                    setState(() => _issuingCredential = !_issuingCredential),
                icon: EduFlowIcon(
                  _issuingCredential ? Icons.close_rounded : Icons.add_rounded,
                ),
                label: Text(
                  _issuingCredential ? 'Cancel issuance' : 'Issue credential',
                ),
              ),
            OutlinedButton.icon(
              onPressed: _openVerifyCertificateDialog,
              icon: const EduFlowIcon(Icons.qr_code_scanner_rounded),
              label: const Text('Verify Certificate'),
            ),
          ],
        ),
        if (_issuingCredential) ...[
          const SizedBox(height: 12),
          EduFlowFilterTabs<String>(
            items: const ['id_card', 'tc', 'graduation', 'badge'],
            selectedItem: _certType,
            labelBuilder: (k) {
              switch (k) {
                case 'tc':
                  return 'Transfer Cert (TC)';
                case 'graduation':
                  return 'Graduation';
                case 'badge':
                  return 'Digital Badge';
                case 'id_card':
                default:
                  return 'Student ID';
              }
            },
            onSelected: (v) => setState(() => _certType = v),
          ),
          const SizedBox(height: 12),
          if (s == null)
            _studentDirectory()
          else ...[
            _studentBack(),
            Text(s['full_name']?.toString() ?? 'Student'),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: s == null || s['id'] == null
                    ? null
                    : () async {
                        final name = '${s['full_name']}';
                        final cls = '${s['class_name'] ?? 'Class'}';
                        final apiCertType = _certType == 'tc'
                            ? 'transfer_certificate'
                            : (_certType == 'graduation'
                                  ? 'study'
                                  : (_certType == 'badge'
                                        ? 'achievement'
                                        : 'id_card'));
                        String issuedNumber = serial;
                        bool apiOk = false;
                        if (s != null && s['id'] != null) {
                          try {
                            final resp = await ApiService().post(
                              '/certificates/issue',
                              {
                                'student_id': s['id'],
                                'certificate_type': apiCertType,
                                'purpose': 'Issued from Student Services',
                                'notify_recipient': true,
                              },
                            );
                            if (resp is Map &&
                                resp['certificate_number'] != null) {
                              issuedNumber = '${resp['certificate_number']}';
                            }
                            apiOk = true;
                          } catch (_) {}
                        }
                        if (!apiOk) {
                          if (hierarchy != null) {
                            await hierarchy.recordCredential(
                              studentName: name,
                              classLabel: cls,
                              type: _certType,
                              serial: issuedNumber,
                            );
                          } else {
                            setState(() {
                              _localIssued.insert(0, {
                                'student_name': name,
                                'class_label': cls,
                                'type': _certType,
                                'serial': issuedNumber,
                              });
                            });
                          }
                        } else {
                          await _loadData();
                        }
                        if (mounted) {
                          if (apiOk) {
                            EduFlowToast.showSuccess(
                              context,
                              'Credential $issuedNumber issued.',
                            );
                          } else {
                            EduFlowToast.show(
                              context,
                              'Saved locally only. Server issuance was not confirmed.',
                            );
                          }
                        }
                      },
                icon: const EduFlowIcon(Icons.verified_rounded, size: 18),
                label: const Text('Issue & Log Verifiable Credential'),
              ),
            ],
          ),
        ],
        if (_apiCertificates.isNotEmpty || issued.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Issued Credentials Log',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: TierPalette.textPrimary(isDark),
            ),
          ),
          const SizedBox(height: 8),
          ServiceDirectorySearch(
            hint: 'Search credentials…',
            onChanged: (q) => setState(() => _credentialQuery = q),
          ),
          const SizedBox(height: 8),
          if (shownCredentials.isEmpty && shownLocal.isEmpty)
            const ServiceDirectoryEmpty(
              icon: Icons.verified_outlined,
              title: 'No matching credentials',
            ),
          if (shownCredentials.isNotEmpty) ...[
            Text(
              'Server credentials',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            _PagedServiceRecords(
              key: ValueKey(
                _credentialQuery.isEmpty
                    ? 'student-service-server-credentials'
                    : 'student-service-server-credentials-$_credentialQuery',
              ),
              records: shownCredentials,
              adaptiveDirectory: true,
              rowBuilder: (c) {
                final revoked = c['status'] == 'revoked';
                Future<bool> copyVerifyLink() async {
                  final code = '${c['verification_code'] ?? ''}'.trim();
                  if (code.isEmpty) return false;
                  final link = Uri.base
                      .replace(
                        path: '/',
                        queryParameters: {'verify': code},
                        fragment: '',
                      )
                      .toString();
                  await Clipboard.setData(ClipboardData(text: link));
                  if (mounted)
                    EduFlowToast.showSuccess(context, 'Verify link copied.');
                  return false;
                }

                final actions = <ModuleDirectoryAction>[
                  if ('${c['verification_code'] ?? ''}'.trim().isNotEmpty)
                    ModuleDirectoryAction(
                      Icons.link_rounded,
                      'Verify link',
                      copyVerifyLink,
                      runFromDetail: copyVerifyLink,
                    ),
                  if (!revoked && auth.hasPermission('certificates.manage'))
                    ModuleDirectoryAction(
                      Icons.block_rounded,
                      'Revoke',
                      () => _revokeCertificate(c['id'] as int),
                      runFromDetail: () => _revokeCertificate(c['id'] as int),
                      destructive: true,
                    ),
                ];
                final title =
                    '${c['recipient_name'] ?? 'Student'} ·  ${(c['certificate_type'] ?? 'Credential').toString().replaceAll('_', ' ')}';
                void open([Object? identity]) => showReadOnlyRecord(
                  context,
                  titleHeroTag: identity,
                  heading: 'Credential details',
                  title: title,
                  icon: Icons.verified_outlined,
                  fields: {
                    'Certificate number': c['certificate_number'],
                    'Verification code': c['verification_code'],
                    'Status': revoked ? 'Revoked' : 'Valid',
                  },
                  actions: actions,
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ModuleDirectoryRow(
                    title: title,
                    caption: '${c['certificate_number']}',
                    icon: Icons.verified_outlined,
                    menuTooltip: 'Credential actions',
                    onOpenWithIdentity: open,
                    actions: actions,
                  ),
                );
              },
            ),
          ],
          if (shownLocal.isNotEmpty) ...[
            Text(
              'Local credential records',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            _PagedServiceRecords(
              key: ValueKey(
                'student-service-local-credentials-$_credentialQuery',
              ),
              records: shownLocal,
              rowBuilder: (c) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${c['student_name']} · ${'${c['type']}'.toUpperCase()}',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: TierPalette.textPrimary(isDark),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${c['serial']}',
                        style: TierPalette.tabular(
                          TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ],
    );

    if (isDesktop && _issuingCredential && s != null) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 5, child: controlsPane),
          const SizedBox(width: 16),
          Expanded(flex: 6, child: previewCard),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        controlsPane,
        if (_issuingCredential && s != null) ...[
          const SizedBox(height: 14),
          previewCard,
        ],
      ],
    );
  }

  Future<bool> _revokeCertificate(int certId) async {
    if (!context.read<AuthProvider>().hasPermission('certificates.manage'))
      return false;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Revoke credential?'),
        content: const Text(
          'This credential will no longer be valid. Continue only if revocation is intended.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const EduFlowIcon(Icons.block_rounded),
            label: const Text('Revoke'),
          ),
        ],
      ),
    );
    if (yes != true ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('certificates.manage'))
      return false;
    try {
      await ApiService().post('/certificates/$certId/revoke', {
        'reason': 'Revoked by administrator',
      });
      if (mounted) {
        EduFlowToast.showSuccess(context, 'Certificate revoked.');
        await _loadData();
      }
      return true;
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
      return false;
    }
  }

  Future<void> _openVerifyCertificateDialog() async {
    final codeCtrl = TextEditingController();
    Map<String, dynamic>? result;
    String? errText;
    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Verify Certificate Authenticity',
          icon: Icons.qr_code_scanner_rounded,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: codeCtrl,
                onChanged: (_) => setModal(() {
                  result = null;
                  errText = null;
                }),
                decoration: const InputDecoration(
                  label: StudentFormLabel('Verification Code', required: true),
                ),
              ),
              if (errText != null) ...[
                const SizedBox(height: 8),
                Text(errText!, style: const TextStyle(color: Colors.red)),
              ],
              if (result != null) ...[
                const SizedBox(height: 12),
                Text(
                  result!['valid'] == true
                      ? 'VALID · ${result!['title']} (${result!['recipient_name']})'
                      : result!['status'] == 'not_found'
                      ? 'Verification code not found'
                      : result!['status'] == 'revoked'
                      ? 'Credential revoked'
                      : 'Credential invalid',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: result!['valid'] == true
                        ? const Color(0xFF10B981)
                        : const Color(0xFFEF4444),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            FilledButton.icon(
              icon: const EduFlowIcon(Icons.verified_outlined),
              onPressed: codeCtrl.text.trim().isEmpty
                  ? null
                  : () async {
                      final code = codeCtrl.text.trim();
                      if (code.isEmpty) return;
                      try {
                        final res = await ApiService().get(
                          '/certificates/verify/${Uri.encodeComponent(code)}',
                        );
                        setModal(() {
                          result = res is Map
                              ? Map<String, dynamic>.from(res)
                              : null;
                          errText = null;
                        });
                      } catch (e) {
                        setModal(() {
                          result = null;
                          errText = friendlyError(e);
                        });
                      }
                    },
              label: const Text('Verify'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _serviceRecord(
    IconData icon,
    String title,
    String subtitle, {
    String? status,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 40,
            height: 40,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Center(
                child: EduFlowIcon(
                  icon,
                  color: theme.colorScheme.primary,
                  size: 20,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (status != null) ...[
                  const SizedBox(height: 6),
                  EduFlowStatusBadge.active(label: status, showArrow: false),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---- Modules 4 & 5: Local sports and club activity records ----
  bool _canManageActivities(AuthProvider auth) =>
      auth.hasPermission('students.manage') ||
      auth.hasPermission('events.manage');

  Widget _serviceSection({
    required String title,
    required String emptyText,
    required IconData icon,
    required String action,
    required VoidCallback onPressed,
    required List<Map<String, dynamic>> records,
    required Widget Function(Map<String, dynamic>) rowBuilder,
    required List<String> searchKeys,
  }) {
    final theme = Theme.of(context);
    final canManage = _canManageActivities(context.watch<AuthProvider>());
    final query = _activityQueries[title] ?? '';
    final shown = filterServiceDirectory(
      records,
      query,
      searchKeys,
    ).whereType<Map<String, dynamic>>().toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
          child: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        ServiceDirectorySearch(
          hint: 'Search $title',
          key: ValueKey('activity-search-$title'),
          onChanged: (v) => setState(() => _activityQueries[title] = v),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                '${shown.length} records',
                style: theme.textTheme.bodySmall,
              ),
            ),
            if (canManage)
              Flexible(
                child: FilledButton.icon(
                  onPressed: onPressed,
                  icon: EduFlowIcon(icon, size: 18),
                  label: Text(action),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          EduFlowCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                query.trim().isEmpty ? emptyText : 'No matching records.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          _PagedServiceRecords(
            key: ValueKey(
              query.isEmpty
                  ? 'student-service-$title'
                  : 'student-service-$title-$query',
            ),
            records: shown,
            adaptiveDirectory: true,
            rowBuilder: (row) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: rowBuilder(row),
            ),
          ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _activityRecord(
    IconData icon,
    String title,
    String subtitle, {
    required String heading,
    required Map<String, Object?> fields,
  }) {
    return ModuleDirectoryRow(
      title: title,
      icon: icon,
      caption: subtitle,
      menuTooltip: '$heading actions',
      onOpenWithIdentity: (identity) => showReadOnlyRecord(
        context,
        titleHeroTag: identity,
        heading: heading,
        title: title,
        icon: icon,
        fields: {...fields, 'Storage': 'Saved on this device'},
      ),
    );
  }

  Widget _buildSportsAthletics(HierarchyProvider? hierarchy, bool isDark) {
    final rosters = hierarchy?.sportsRosters ?? _localSports;
    final matches = hierarchy?.sportsMatches ?? _localMatches;
    final peSessions = hierarchy?.peSessions ?? _localPeSessions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _serviceSection(
          title: 'Team Rosters',
          emptyText:
              'No roster entries yet. Add athletes from enrolled students.',
          icon: Icons.person_add_alt_1_rounded,
          action: 'Add Player',
          onPressed: () => _openActivityForm(hierarchy, _ActivityKind.player),
          records: rosters,
          searchKeys: ['student_name', 'sport', 'role'],
          rowBuilder: (r) => _activityRecord(
            Icons.sports_soccer_rounded,
            '${r['student_name']}',
            '${r['sport']} · ${r['role']}',
            heading: 'Player details',
            fields: {
              'Student': r['student_name'],
              'Sport / Team': r['sport'],
              'Squad role': r['role'],
            },
          ),
        ),
        _serviceSection(
          title: 'Match & Tournament Schedules',
          emptyText: 'No inter-school matches scheduled yet.',
          icon: Icons.event_available_rounded,
          action: 'Add Match',
          onPressed: () => _openActivityForm(hierarchy, _ActivityKind.match),
          records: matches,
          searchKeys: ['title', 'date_label', 'venue'],
          rowBuilder: (m) => _activityRecord(
            Icons.stadium_rounded,
            '${m['title']}',
            '${m['date_label']} · ${m['venue']}',
            heading: 'Fixture details',
            fields: {
              'Match / Tournament': m['title'],
              'Schedule': m['date_label'],
              'Venue': m['venue'],
            },
          ),
        ),
        _serviceSection(
          title: 'Coaching & Physical Education (PE)',
          emptyText: 'No PE or coaching sessions scheduled yet.',
          icon: Icons.fitness_center_rounded,
          action: 'Add PE Session',
          onPressed: () => _openActivityForm(hierarchy, _ActivityKind.pe),
          records: peSessions,
          searchKeys: ['activity', 'schedule', 'coach'],
          rowBuilder: (pe) => _activityRecord(
            Icons.directions_run_rounded,
            '${pe['activity']}',
            '${pe['schedule']} · Coach: ${pe['coach']}',
            heading: 'PE session details',
            fields: {
              'Activity': pe['activity'],
              'Schedule': pe['schedule'],
              'Coach': pe['coach'],
            },
          ),
        ),
      ],
    );
  }

  Widget _buildClubsAwards(HierarchyProvider? hierarchy, bool isDark) {
    final clubs = hierarchy?.clubEnrollments ?? _localClubs;
    final events = hierarchy?.clubEvents ?? _localClubEvents;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _serviceSection(
          title: 'Club Memberships & Student Honors',
          emptyText: 'No club enrollments yet.',
          icon: Icons.person_add_alt_1_rounded,
          action: 'Enroll',
          onPressed: () => _openActivityForm(hierarchy, _ActivityKind.member),
          records: clubs,
          searchKeys: ['student_name', 'club', 'achievement'],
          rowBuilder: (c) => _activityRecord(
            Icons.workspace_premium_rounded,
            '${c['student_name']} · ${c['club']}',
            '${c['achievement']}',
            heading: 'Membership details',
            fields: {
              'Student': c['student_name'],
              'Club': c['club'],
              'Role / award note': c['achievement'],
            },
          ),
        ),
        _serviceSection(
          title: 'Upcoming Club Events & Competitions',
          emptyText: 'No club events registered yet.',
          icon: Icons.event_available_rounded,
          action: 'Register Event',
          onPressed: () => _openActivityForm(hierarchy, _ActivityKind.event),
          records: events,
          searchKeys: ['title', 'club', 'date_label'],
          rowBuilder: (ev) => _activityRecord(
            Icons.event_available_rounded,
            '${ev['title']}',
            '${ev['club']} · ${ev['date_label']}',
            heading: 'Club event details',
            fields: {
              'Club': ev['club'],
              'Schedule & venue': ev['date_label'],
              'Registration': ev['registered'] == true
                  ? 'Registered locally'
                  : 'Not registered',
            },
          ),
        ),
      ],
    );
  }

  Future<void> _openActivityForm(
    HierarchyProvider? hierarchy,
    _ActivityKind kind,
  ) async {
    if (!_canManageActivities(context.read<AuthProvider>())) return;
    final values = await showEduFlowForm<Map<String, String>>(
      context: context,
      builder: (_) => _ActivityForm(
        kind: kind,
        students: _students.whereType<Map>().toList(),
      ),
    );
    if (values == null ||
        !mounted ||
        !_canManageActivities(context.read<AuthProvider>()))
      return;
    // Existing HierarchyProvider operations persist only on this device. Preserve
    // their established payload keys; never claim a server registration.
    switch (kind) {
      case _ActivityKind.player:
        if (hierarchy != null) {
          await hierarchy.addSportsMembership(
            sport: values['choice']!,
            studentName: values['student']!,
            role: values['detail']!,
          );
        } else {
          setState(
            () => _localSports.insert(0, {
              'sport': values['choice'],
              'student_name': values['student'],
              'role': values['detail'],
            }),
          );
        }
        break;
      case _ActivityKind.match:
        if (hierarchy != null) {
          await hierarchy.addSportsMatch(
            title: values['title']!,
            dateLabel: values['schedule']!,
            venue: values['detail']!,
          );
        } else {
          setState(
            () => _localMatches.insert(0, {
              'title': values['title'],
              'date_label': values['schedule'],
              'venue': values['detail'],
            }),
          );
        }
        break;
      case _ActivityKind.pe:
        if (hierarchy != null) {
          await hierarchy.addPeSession(
            activity: values['title']!,
            schedule: values['schedule']!,
            coach: values['detail']!,
          );
        } else {
          setState(
            () => _localPeSessions.insert(0, {
              'activity': values['title'],
              'schedule': values['schedule'],
              'coach': values['detail'],
            }),
          );
        }
        break;
      case _ActivityKind.member:
        if (hierarchy != null) {
          await hierarchy.addClubEnrollment(
            clubName: values['choice']!,
            studentName: values['student']!,
            achievement: values['detail']!,
          );
        } else {
          setState(
            () => _localClubs.insert(0, {
              'club': values['choice'],
              'student_name': values['student'],
              'achievement': values['detail'],
            }),
          );
        }
        break;
      case _ActivityKind.event:
        final dateLabel = "${values['schedule']} · ${values['detail']}";
        if (hierarchy != null) {
          await hierarchy.addClubEvent(
            title: values['title']!,
            clubName: values['choice']!,
            dateLabel: dateLabel,
          );
        } else {
          setState(
            () => _localClubEvents.insert(0, {
              'title': values['title'],
              'club': values['choice'],
              'date_label': dateLabel,
              'registered': true,
            }),
          );
        }
        break;
    }
    if (mounted)
      EduFlowToast.showSuccess(
        context,
        hierarchy == null
            ? 'Added to this preview session only.'
            : 'Saved locally on this device.',
      );
  }
}

enum _ActivityKind { player, match, pe, member, event }

class _ActivityForm extends StatefulWidget {
  const _ActivityForm({required this.kind, required this.students});
  final _ActivityKind kind;
  final List<Map> students;

  @override
  State<_ActivityForm> createState() => _ActivityFormState();
}

class _ActivityFormState extends State<_ActivityForm> {
  final _title = TextEditingController();
  final _schedule = TextEditingController();
  final _detail = TextEditingController();
  String? _choice;
  int? _studentId;
  DateTime? _date;
  TimeOfDay? _time;

  _ActivityKind get kind => widget.kind;
  bool get _needsStudent =>
      kind == _ActivityKind.player || kind == _ActivityKind.member;
  bool get _needsChoice => _needsStudent || kind == _ActivityKind.event;
  bool get _needsTitle => !_needsStudent;
  bool get _needsDate =>
      kind == _ActivityKind.match || kind == _ActivityKind.event;
  bool get _valid =>
      (!_needsStudent || _studentId != null) &&
      (!_needsChoice || _choice != null) &&
      (!_needsTitle || _title.text.trim().isNotEmpty) &&
      (!_needsDate || (_date != null && _time != null)) &&
      (kind != _ActivityKind.pe || _schedule.text.trim().isNotEmpty) &&
      _detail.text.trim().isNotEmpty;
  bool get _dirty =>
      _title.text.isNotEmpty ||
      _schedule.text.isNotEmpty ||
      _detail.text.isNotEmpty ||
      _choice != null ||
      _studentId != null ||
      _date != null ||
      _time != null;

  @override
  void dispose() {
    _title.dispose();
    _schedule.dispose();
    _detail.dispose();
    super.dispose();
  }

  String get _heading => switch (kind) {
    _ActivityKind.player => 'Add Student to Sports Roster',
    _ActivityKind.match => 'Schedule Sports Fixture',
    _ActivityKind.pe => 'Add Coaching & PE Session',
    _ActivityKind.member => 'Enroll in Club / Honor Roll',
    _ActivityKind.event => 'Register Extracurricular Event',
  };
  String get _detailLabel => switch (kind) {
    _ActivityKind.player => 'Squad Role',
    _ActivityKind.member => 'Role / Award Note',
    _ActivityKind.pe => 'Coach',
    _ => 'Venue',
  };
  String get _titleLabel => switch (kind) {
    _ActivityKind.match => 'Tournament / Match',
    _ActivityKind.pe => 'Drill / Activity',
    _ => 'Event Title',
  };
  List<String> get _choices => kind == _ActivityKind.player
      ? const ['Athletics', 'Basketball', 'Cricket', 'Football', 'Badminton']
      : const [
          'Robotics & AI Club',
          'Science & Olympiad Society',
          'Music & Cultural Guild',
          'Debate & Model UN',
        ];

  String _formatDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final value = await showEduFlowDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (value != null && mounted) setState(() => _date = value);
  }

  Future<void> _pickTime() async {
    final value = await showTimePicker(
      context: context,
      initialTime: _time ?? TimeOfDay.now(),
    );
    if (value != null && mounted) setState(() => _time = value);
  }

  void _save() {
    if (!_valid) return;
    final student = widget.students
        .where((s) => HierarchyAdapter.asInt(s['id']) == _studentId)
        .firstOrNull;
    if (_needsStudent && student == null) return;
    Navigator.pop(context, <String, String>{
      if (_needsTitle) 'title': _title.text.trim(),
      if (_needsStudent) 'student': student!['full_name'].toString(),
      if (_needsChoice) 'choice': _choice!,
      'detail': _detail.text.trim(),
      if (_needsDate)
        'schedule': '${_formatDate(_date!)} · ${_time!.format(context)}',
      if (kind == _ActivityKind.pe) 'schedule': _schedule.text.trim(),
    });
  }

  Widget _requiredField(TextEditingController ctrl, String label) =>
      TextFormField(
        controller: ctrl,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        validator: (v) => (v ?? '').trim().isEmpty ? 'Enter $label' : null,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          label: StudentFormLabel(label, required: true),
        ),
      );

  @override
  Widget build(BuildContext context) => EduFlowDirtyGuard(
    dirty: _dirty,
    child: EduFlowFormSheet(
      title: _heading,
      subtitle: 'Records in this section are stored on this device.',
      icon: kind == _ActivityKind.player
          ? Icons.sports_soccer_rounded
          : kind == _ActivityKind.pe
          ? Icons.fitness_center_rounded
          : Icons.event_available_rounded,
      onClose: () => Navigator.maybePop(context),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_needsTitle) ...[
            _requiredField(_title, _titleLabel),
            const SizedBox(height: 14),
          ],
          if (_needsChoice) ...[
            EduFlowSearchSelect<String>(
              value: _choice,
              isExpanded: true,
              decoration: InputDecoration(
                label: StudentFormLabel(
                  kind == _ActivityKind.player ? 'Sport / Team' : 'Club',
                  required: true,
                ),
              ),
              items: _choices
                  .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                  .toList(),
              onChanged: (v) => setState(() => _choice = v),
            ),
            const SizedBox(height: 14),
          ],
          if (_needsStudent) ...[
            EduFlowSearchSelect<int>(
              value: _studentId,
              searchTitle: 'Choose student',
              isExpanded: true,
              decoration: const InputDecoration(
                label: StudentFormLabel('Student', required: true),
              ),
              items: [
                for (final s in widget.students)
                  if (HierarchyAdapter.asInt(s['id']) != null)
                    DropdownMenuItem<int>(
                      value: HierarchyAdapter.asInt(s['id']),
                      child: Text(
                        [
                          s['full_name'],
                          s['class_name'],
                        ].where((v) => v != null).join(' · '),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
              ],
              onChanged: (v) => setState(() => _studentId = v),
            ),
            const SizedBox(height: 14),
          ],
          if (_needsDate) ...[
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const EduFlowIcon(Icons.calendar_month_rounded),
              label: Text(
                _date == null ? 'Choose date *' : _formatDate(_date!),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _pickTime,
              icon: const EduFlowIcon(Icons.schedule_rounded),
              label: Text(
                _time == null ? 'Choose time *' : _time!.format(context),
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (kind == _ActivityKind.pe) ...[
            _requiredField(_schedule, 'Schedule'),
            const SizedBox(height: 14),
          ],
          _requiredField(_detail, _detailLabel),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.maybePop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _valid ? _save : null,
          icon: const EduFlowIcon(Icons.save_outlined),
          label: Text(switch (kind) {
            _ActivityKind.match => 'Save Fixture',
            _ActivityKind.pe => 'Save Session',
            _ActivityKind.event => 'Register Event',
            _ => 'Save',
          }),
        ),
      ],
    ),
  );
}

/// Render a bounded section of an already loaded list. The shared paginator
/// provides next/previous, row count and a direct page jump. Widget factories
/// are invoked only for visible page data, never for the whole collection.
class _PagedServiceRecords<T> extends StatefulWidget {
  const _PagedServiceRecords({
    super.key,
    required this.records,
    required this.rowBuilder,
    this.separated = false,
    this.adaptiveDirectory = false,
  });

  final List<T> records;
  final Widget Function(T) rowBuilder;
  final bool separated;
  final bool adaptiveDirectory;

  @override
  State<_PagedServiceRecords<T>> createState() =>
      _PagedServiceRecordsState<T>();
}

class _PagedServiceRecordsState<T> extends State<_PagedServiceRecords<T>> {
  int _page = 0, _size = 10;
  int get _lastPage =>
      widget.records.isEmpty ? 0 : (widget.records.length - 1) ~/ _size;

  @override
  void didUpdateWidget(covariant _PagedServiceRecords<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _page = _page.clamp(0, _lastPage);
  }

  @override
  Widget build(BuildContext context) {
    final page = _page.clamp(0, _lastPage);
    final start = page * _size;
    final end = (start + _size).clamp(0, widget.records.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.adaptiveDirectory)
          EduFlowModuleListView.separated(
            adaptiveDirectory: true,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: end - start,
            itemBuilder: (_, i) => widget.rowBuilder(widget.records[start + i]),
            separatorBuilder: (_, __) => const SizedBox.shrink(),
          )
        else
          for (int i = start; i < end; i++) ...[
            if (widget.separated && i > start) const Divider(height: 1),
            widget.rowBuilder(widget.records[i]),
          ],
        if (widget.records.length > 10 || _size != 10)
          EduFlowPaginator(
            totalItems: widget.records.length,
            page: page,
            pageSize: _size,
            onPageChanged: (v) => setState(() => _page = v),
            onPageSizeChanged: (v) => setState(() {
              _size = v;
              _page = 0;
            }),
          ),
      ],
    );
  }
}
