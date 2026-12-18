import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../state/hierarchy_provider.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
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

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    await HierarchyProvider.maybeOf(context, listen: false)?.ensureLocalLoaded();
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
    if (!mounted) return;
    final examsList = results[2] is List ? results[2] as List : const [];
    final initialExamId = _selectedExamId ??
        (examsList.isNotEmpty
            ? HierarchyAdapter.asInt(examsList.first['id'])
            : null);

    setState(() {
      _students = results[0] is List ? results[0] as List : [];
      _classes = results[1] is List ? results[1] as List : [];
      _exams = examsList;
      _attSummary =
          results[3] is Map ? Map<String, dynamic>.from(results[3] as Map) : null;
      _dashOverview =
          results[4] is Map ? Map<String, dynamic>.from(results[4] as Map) : null;
      _apiCertificates = results[5] is List ? results[5] as List : [];
      _reportAtt =
          results[6] is Map ? Map<String, dynamic>.from(results[6] as Map) : null;
      _reportFees =
          results[7] is Map ? Map<String, dynamic>.from(results[7] as Map) : null;
      _reportAcademics =
          results[8] is Map ? Map<String, dynamic>.from(results[8] as Map) : null;
      _reportPayroll =
          results[9] is Map ? Map<String, dynamic>.from(results[9] as Map) : null;
      if (_students.isNotEmpty && _selectedStudentId == null) {
        _selectedStudentId = HierarchyAdapter.asInt(_students.first['id']);
      }
      _selectedExamId = initialExamId;
      _isLoading = false;
    });

    if (initialExamId != null) {
      await _loadExamGrades(initialExamId);
    }
  }

  Future<void> _loadExamGrades(int examId) async {
    setState(() => _loadingTranscript = true);
    try {
      final res = await ApiService().get('/exams/$examId/grades');
      if (!mounted) return;
      setState(() {
        _examGrades = res is List ? res : const [];
        _loadingTranscript = false;
      });
    } catch (_) {
      if (!mounted) return;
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
    return _students.isNotEmpty && _students.first is Map
        ? Map<String, dynamic>.from(_students.first as Map)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final hierarchy = HierarchyProvider.maybeOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = MediaQuery.of(context).size.width >= 1024;

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      appBar: AppBar(
        title: const Text('Student Services & Credentials',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Refresh student services',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadData,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isLoading) const LinearProgressIndicator(minHeight: 2),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: EduFlowFilterTabs<int>(
              items: List.generate(_modules.length, (i) => i),
              selectedItem: _selectedModule,
              labelBuilder: (i) => _modules[i],
              onSelected: (i) => setState(() => _selectedModule = i),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                  isDesktop ? 24 : 16, 8, isDesktop ? 24 : 16, 28),
              child: _buildModule(auth, hierarchy, isDark, isDesktop),
            ),
          ),
        ],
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
        EduFlowCard(
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: TierPalette.softTint(TierPalette.servicesRose, isDark),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.person_add_alt_1_rounded,
                    color: TierPalette.servicesRose, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Online Admissions & KYC Desk',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: TierPalette.textPrimary(isDark),
                      ),
                    ),
                    Text(
                      'Enroll students, verify admission documents & mint Digital ID cards',
                      style: TextStyle(
                        fontSize: 12,
                        color: TierPalette.textSecondary(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              if (canAdmit) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _openQuickAdmissionSheet,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('New Admission'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_students.isEmpty)
          const EduFlowCard(
            child: Text('No student records available yet.'),
          )
        else ...[
          DropdownButtonFormField<int>(
            value: _students.any((st) =>
                    HierarchyAdapter.asInt(st['id']) == _selectedStudentId)
                ? _selectedStudentId
                : null,
            isExpanded: true,
            decoration:
                const InputDecoration(labelText: 'Select Enrolled Student'),
            items: _students
                .map((st) => DropdownMenuItem<int>(
                      value: HierarchyAdapter.asInt(st['id']),
                      child: Text(
                          '${st['full_name']} (${st['class_name'] ?? 'Class'})'),
                    ))
                .toList(),
            onChanged: (v) => setState(() => _selectedStudentId = v),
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
                    'Mark each admission document as Verified or Flagged for follow-up.',
                    style: TextStyle(
                      fontSize: 12,
                      color: TierPalette.textSecondary(isDark),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ..._kycDocs.map((doc) {
                    final key = '${s['id']}';
                    final map = hierarchy?.kycStatusForStudent(key) ??
                        _localKyc[key] ??
                        const {};
                    final status = map[doc] ?? 'pending';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: TierPalette.subtleSurface(isDark),
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: TierPalette.hairlineBorder(isDark)),
                      ),
                      child: Row(
                        children: [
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
                                        label: 'VERIFIED', showArrow: false)
                                    : (status == 'flagged'
                                        ? EduFlowStatusBadge.general(
                                            label: 'FLAGGED')
                                        : EduFlowStatusBadge.pending(
                                            label: 'PENDING', showArrow: false)),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              final next = status == 'verified'
                                  ? 'pending'
                                  : 'verified';
                              if (hierarchy != null) {
                                await hierarchy.setStudentKycStatus(
                                    key, doc, next);
                              } else {
                                setState(() {
                                  final cur = Map<String, String>.from(
                                      _localKyc[key] ?? {});
                                  cur[doc] = next;
                                  _localKyc[key] = cur;
                                });
                              }
                            },
                            child: Text(
                                status == 'verified' ? 'Unverify' : 'Verify'),
                          ),
                          TextButton(
                            onPressed: () async {
                              final next =
                                  status == 'flagged' ? 'pending' : 'flagged';
                              if (hierarchy != null) {
                                await hierarchy.setStudentKycStatus(
                                    key, doc, next);
                              } else {
                                setState(() {
                                  final cur = Map<String, String>.from(
                                      _localKyc[key] ?? {});
                                  cur[doc] = next;
                                  _localKyc[key] = cur;
                                });
                              }
                            },
                            child: Text(status == 'flagged' ? 'Clear' : 'Flag'),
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
                s['admission_number'] ?? s['roll_number'], 'ADM-${s['id']}'),
            serialNumber: HierarchyAdapter.generateCredentialSerial(
              orgSlug: orgSlug,
              admissionOrRoll: HierarchyAdapter.asStr(
                  s['admission_number'] ?? s['roll_number'], '${s['id']}'),
              kind: 'IDC',
            ),
            bloodGroup: s['blood_group']?.toString(),
            emergencyContact: s['phone']?.toString(),
          )
        : const EduFlowCard(
            child: Text('Enroll or select a student to preview their Digital ID Card.'),
          );

    if (isDesktop) {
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
        if (s != null) ...[
          const SizedBox(height: 14),
          idPreview,
        ],
      ],
    );
  }

  Future<void> _openQuickAdmissionSheet() async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final rollCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final parentCtrl = TextEditingController();
    int? classId = _classes.isNotEmpty
        ? HierarchyAdapter.asInt(_classes.first['id'])
        : null;
    String? formError;
    bool saving = false;

    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Online Student Admission',
          subtitle: 'Create student record & generate enrollment ID',
          icon: Icons.person_add_rounded,
          error: formError,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration:
                    const InputDecoration(labelText: 'Student Full Name *'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Student Email *'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'Initial Password * (8+ chars)'),
              ),
              const SizedBox(height: 12),
              if (_classes.isNotEmpty)
                DropdownButtonFormField<int>(
                  value: classId,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'Class & Section *'),
                  items: _classes
                      .map((c) => DropdownMenuItem<int>(
                            value: HierarchyAdapter.asInt(c['id']),
                            child: Text('${c['name']} - ${c['section']}'),
                          ))
                      .toList(),
                  onChanged: (v) => setModal(() => classId = v),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: rollCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Roll / Adm No.'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: phoneCtrl,
                      decoration: const InputDecoration(labelText: 'Phone'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: parentCtrl,
                decoration:
                    const InputDecoration(labelText: 'Parent / Guardian'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty ||
                          emailCtrl.text.trim().isEmpty ||
                          classId == null ||
                          passCtrl.text.length < 8) {
                        setModal(() => formError =
                            'Provide name, email, class and an 8+ char password.');
                        return;
                      }
                      setModal(() {
                        saving = true;
                        formError = null;
                      });
                      try {
                        await ApiService().post('/students', {
                          'full_name': nameCtrl.text.trim(),
                          'email': emailCtrl.text.trim(),
                          'password': passCtrl.text,
                          'class_id': classId,
                          'roll_number': rollCtrl.text.trim(),
                          'phone': phoneCtrl.text.trim(),
                          'parent_name': parentCtrl.text.trim(),
                        });
                        if (!mounted) return;
                        Navigator.pop(ctx);
                        EduFlowToast.showSuccess(
                            context, 'Student admitted & ID ready.');
                        await _loadData();
                        await HierarchyProvider.maybeOf(context, listen: false)
                            ?.refreshAll(force: true);
                      } catch (e) {
                        setModal(() {
                          saving = false;
                          formError = friendlyError(e);
                        });
                      }
                    },
              child: Text(saving ? 'Enrolling...' : 'Admit Student'),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Module 2: Reports, Academic Transcripts, Attendance Analytics & Branch Reports ----
  Widget _buildReportsAnalytics(
      AuthProvider auth, bool isDark, bool isDesktop) {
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
        1, (m, w) => w.studentCount > m ? w.studentCount : m);

    final s = _selectedStudent;
    final filteredGrades = s == null
        ? _examGrades
        : _examGrades
            .whereType<Map>()
            .where((g) =>
                HierarchyAdapter.asInt(g['student_id']) ==
                HierarchyAdapter.asInt(s['id']))
            .toList();
    final effectiveGrades =
        filteredGrades.isNotEmpty ? filteredGrades : _examGrades;
    final transcriptSummary =
        HierarchyAdapter.buildStudentTranscriptSummary(effectiveGrades);

    final analyticsPane = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 260,
            mainAxisExtent: 120,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          children: [
            BentoKpiTile(
              icon: Icons.fact_check_rounded,
              iconColor: const Color(0xFF10B981),
              value: '${attRate.toStringAsFixed(1)}%',
              label: 'Attendance Analytics',
              badge: 'Live',
            ),
            BentoKpiTile(
              icon: Icons.people_alt_rounded,
              iconColor: AppConstants.primaryIndigo,
              value: '${_students.length}',
              label: 'Total Enrolled',
              badge: '${_classes.length} Classes',
            ),
            BentoKpiTile(
              icon: Icons.assignment_turned_in_rounded,
              iconColor: const Color(0xFF0284C7),
              value: '${_exams.length}',
              label: 'Exam Cycles',
              badge: 'Transcripts',
            ),
          ],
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
                    maxY: (maxCount + 2).toDouble(),
                    borderData: FlBorderData(show: false),
                    gridData:
                        const FlGridData(show: true, drawVerticalLine: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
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
                                top: Radius.circular(8)),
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
                ...auth.campuses.map((c) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Icon(
                            c.isMain
                                ? Icons.star_rounded
                                : Icons.apartment_rounded,
                            size: 18,
                            color: TierPalette.orgTeal,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${c.name}${c.isMain ? ' (Main Branch)' : ''}',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                                color: TierPalette.textPrimary(isDark),
                              ),
                            ),
                          ),
                          Text(
                            '${_classes.length} classes · ${attRate.toStringAsFixed(0)}% att.',
                            style: TierPalette.tabular(
                              TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: TierPalette.textSecondary(isDark),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )),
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
              ...summaries.map((w) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${w.wing.label} (${w.wing.gradeBand})',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: TierPalette.textPrimary(isDark),
                            ),
                          ),
                        ),
                        Text(
                          '${w.studentCount} students · ${w.classCount} sections',
                          style: TierPalette.tabular(
                            TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: w.wing.color,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )),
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
          if (_exams.isNotEmpty)
            DropdownButtonFormField<int>(
              value: _exams.any((e) =>
                      HierarchyAdapter.asInt(e['id']) == _selectedExamId)
                  ? _selectedExamId
                  : null,
              isExpanded: true,
              decoration:
                  const InputDecoration(labelText: 'Examination Cycle'),
              items: _exams
                  .map((e) => DropdownMenuItem<int>(
                        value: HierarchyAdapter.asInt(e['id']),
                        child: Text('${e['name']}'),
                      ))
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
                    AppConstants.primaryIndigo,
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
            ...effectiveGrades.take(8).map((g) => Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: TierPalette.subtleSurface(isDark),
                    borderRadius: BorderRadius.circular(10),
                    border:
                        Border.all(color: TierPalette.hairlineBorder(isDark)),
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
                          const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: AppConstants.primaryIndigo,
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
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
      children: [
        analyticsPane,
        const SizedBox(height: 14),
        transcriptPane,
      ],
    );
  }

  Widget _transcriptBadge(
      String label, String value, Color accent, bool isDark) {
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

    final admNo = s != null
        ? HierarchyAdapter.asStr(
            s['admission_number'] ?? s['roll_number'], 'ADM-${s['id']}')
        : 'ADM-0001';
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
      studentName: s != null ? '${s['full_name']}' : 'Sample Student',
      classLabel:
          s != null ? '${s['class_name'] ?? 'Class'}' : 'Grade 10 - A',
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
        if (_students.isNotEmpty) ...[
          DropdownButtonFormField<int>(
            value: _students.any((st) =>
                    HierarchyAdapter.asInt(st['id']) == _selectedStudentId)
                ? _selectedStudentId
                : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Recipient Student'),
            items: _students
                .map((st) => DropdownMenuItem<int>(
                      value: HierarchyAdapter.asInt(st['id']),
                      child: Text(
                          '${st['full_name']} (${st['class_name'] ?? 'Class'})'),
                    ))
                .toList(),
            onChanged: (v) => setState(() => _selectedStudentId = v),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () async {
                final name = s != null ? '${s['full_name']}' : 'Sample Student';
                final cls =
                    s != null ? '${s['class_name'] ?? 'Class'}' : 'Grade 10 - A';
                final apiCertType = _certType == 'tc'
                    ? 'transfer_certificate'
                    : (_certType == 'graduation'
                        ? 'study'
                        : (_certType == 'badge' ? 'achievement' : 'id_card'));
                String issuedNumber = serial;
                bool apiOk = false;
                if (s != null && s['id'] != null) {
                  try {
                    final resp = await ApiService().post('/certificates/issue', {
                      'student_id': s['id'],
                      'certificate_type': apiCertType,
                      'purpose': 'Issued from Student Services',
                      'notify_recipient': true,
                    });
                    if (resp is Map && resp['certificate_number'] != null) {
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
                  EduFlowToast.showSuccess(
                      context, 'Credential $issuedNumber issued.');
                }
              },
              icon: const Icon(Icons.verified_rounded, size: 18),
              label: const Text('Issue & Log Verifiable Credential'),
            ),
            OutlinedButton.icon(
              onPressed: _openVerifyCertificateDialog,
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
              label: const Text('Verify Certificate'),
            ),
          ],
        ),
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
          ..._apiCertificates.take(8).map((c) {
            final revoked = c['status'] == 'revoked';
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${c['recipient_name'] ?? 'Student'} · ${(c['certificate_type'] ?? '').toString().toUpperCase()}',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: TierPalette.textPrimary(isDark),
                            ),
                          ),
                        ),
                        Text(
                          '${c['certificate_number']}',
                          style: TierPalette.tabular(
                            TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: revoked
                                  ? const Color(0xFFEF4444)
                                  : AppConstants.primaryIndigo,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Code: ${c['verification_code']} · ${revoked ? 'REVOKED' : 'VALID'}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: TierPalette.textSecondary(isDark),
                          ),
                        ),
                        if (!revoked && auth.hasPermission('certificates.manage'))
                          TextButton(
                            onPressed: () => _revokeCertificate(c['id'] as int),
                            child: const Text('Revoke'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
          ...issued.take(6).map((c) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${c['student_name']} · ${'${c['type']}'.toUpperCase()}',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: TierPalette.textPrimary(isDark),
                          ),
                        ),
                      ),
                      Text(
                        '${c['serial']}',
                        style: TierPalette.tabular(
                          const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppConstants.primaryIndigo,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        ],
      ],
    );

    if (isDesktop) {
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
        const SizedBox(height: 14),
        previewCard,
      ],
    );
  }

  Future<void> _revokeCertificate(int certId) async {
    try {
      await ApiService().post('/certificates/$certId/revoke', {
        'reason': 'Revoked by administrator',
      });
      if (mounted) {
        EduFlowToast.showSuccess(context, 'Certificate revoked.');
        await _loadData();
      }
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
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
                decoration:
                    const InputDecoration(labelText: 'Verification Code'),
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
                      : 'INVALID / REVOKED (${result!['status']})',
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
                onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            FilledButton(
              onPressed: () async {
                final code = codeCtrl.text.trim();
                if (code.isEmpty) return;
                try {
                  final res =
                      await ApiService().get('/certificates/verify/$code');
                  setModal(() {
                    result = res is Map ? Map<String, dynamic>.from(res) : null;
                    errText = null;
                  });
                } catch (e) {
                  setModal(() {
                    result = null;
                    errText = friendlyError(e);
                  });
                }
              },
              child: const Text('Verify'),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Module 4: Sports & Athletics (Rosters, Match Schedules, Coaching/PE) ----
  Widget _buildSportsAthletics(HierarchyProvider? hierarchy, bool isDark) {
    final rosters = hierarchy?.sportsRosters ?? _localSports;
    final matches = hierarchy?.sportsMatches ?? _localMatches;
    final peSessions = hierarchy?.peSessions ?? _localPeSessions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Sports Teams, Match Fixtures & PE Coaching',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15.5,
                color: TierPalette.textPrimary(isDark),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  onPressed: () => _openAddSportSheet(hierarchy),
                  icon: const Icon(Icons.sports_soccer_rounded, size: 16),
                  label: const Text('Add Player'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openAddMatchSheet(hierarchy),
                  icon: const Icon(Icons.emoji_events_outlined, size: 16),
                  label: const Text('Add Match'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openAddPeSheet(hierarchy),
                  icon: const Icon(Icons.fitness_center_rounded, size: 16),
                  label: const Text('Add PE Session'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Team Rosters',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: TierPalette.textSecondary(isDark),
          ),
        ),
        const SizedBox(height: 6),
        if (rosters.isEmpty)
          const EduFlowCard(
            child: Text(
                'No sports roster entries yet. Add athletes from enrolled students.'),
          )
        else
          ...rosters.map((r) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.emoji_events_rounded,
                          color: TierPalette.facultyAmber),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${r['student_name']}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: TierPalette.textPrimary(isDark),
                              ),
                            ),
                            Text(
                              '${r['sport']} · ${r['role']}',
                              style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        const SizedBox(height: 14),
        Text(
          'Match & Tournament Schedules',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: TierPalette.textSecondary(isDark),
          ),
        ),
        const SizedBox(height: 6),
        if (matches.isEmpty)
          const EduFlowCard(
            child: Text('No inter-school matches scheduled yet. Tap Add Match to create a fixture.'),
          )
        else
          ...matches.map((m) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.stadium_rounded,
                          color: AppConstants.primaryIndigo),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${m['title']}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: TierPalette.textPrimary(isDark),
                              ),
                            ),
                            Text(
                              '${m['date_label']} · ${m['venue']}',
                              style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        const SizedBox(height: 14),
        Text(
          'Coaching & Physical Education (PE)',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: TierPalette.textSecondary(isDark),
          ),
        ),
        const SizedBox(height: 6),
        if (peSessions.isEmpty)
          const EduFlowCard(
            child: Text('No PE & coaching drills logged yet. Tap Add PE Session to schedule conditioning.'),
          )
        else
          ...peSessions.map((pe) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.directions_run_rounded,
                          color: TierPalette.orgTeal),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${pe['activity']}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: TierPalette.textPrimary(isDark),
                              ),
                            ),
                            Text(
                              '${pe['schedule']} · Coach: ${pe['coach']}',
                              style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )),
      ],
    );
  }

  Future<void> _openAddMatchSheet(HierarchyProvider? hierarchy) async {
    final titleCtrl = TextEditingController(text: 'Inter-Campus Cricket Cup');
    final dateCtrl = TextEditingController(text: 'Sat 10:00 AM');
    final venueCtrl = TextEditingController(text: 'Main Stadium Ground');

    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => EduFlowFormSheet(
        title: 'Schedule Sports Fixture',
        icon: Icons.emoji_events_rounded,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: titleCtrl,
                decoration:
                    const InputDecoration(labelText: 'Tournament / Match')),
            const SizedBox(height: 12),
            TextField(
                controller: dateCtrl,
                decoration: const InputDecoration(labelText: 'Date & Kickoff')),
            const SizedBox(height: 12),
            TextField(
                controller: venueCtrl,
                decoration: const InputDecoration(labelText: 'Venue')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (hierarchy != null) {
                await hierarchy.addSportsMatch(
                  title: titleCtrl.text.trim(),
                  dateLabel: dateCtrl.text.trim(),
                  venue: venueCtrl.text.trim(),
                );
              } else {
                setState(() {
                  _localMatches.insert(0, {
                    'title': titleCtrl.text.trim(),
                    'date_label': dateCtrl.text.trim(),
                    'venue': venueCtrl.text.trim(),
                  });
                });
              }
              if (mounted) {
                Navigator.pop(ctx);
                EduFlowToast.showSuccess(context, 'Match fixture added.');
              }
            },
            child: const Text('Save Fixture'),
          ),
        ],
      ),
    );
  }

  Future<void> _openAddPeSheet(HierarchyProvider? hierarchy) async {
    final actCtrl = TextEditingController(text: 'Track & Conditioning');
    final schedCtrl = TextEditingController(text: 'Mon / Wed / Fri 07:30 AM');
    final coachCtrl = TextEditingController(text: 'Coach R. Verma');

    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => EduFlowFormSheet(
        title: 'Add Coaching & PE Session',
        icon: Icons.fitness_center_rounded,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: actCtrl,
                decoration: const InputDecoration(labelText: 'Drill / Activity')),
            const SizedBox(height: 12),
            TextField(
                controller: schedCtrl,
                decoration: const InputDecoration(labelText: 'Schedule')),
            const SizedBox(height: 12),
            TextField(
                controller: coachCtrl,
                decoration: const InputDecoration(labelText: 'Coach')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (hierarchy != null) {
                await hierarchy.addPeSession(
                  activity: actCtrl.text.trim(),
                  schedule: schedCtrl.text.trim(),
                  coach: coachCtrl.text.trim(),
                );
              } else {
                setState(() {
                  _localPeSessions.insert(0, {
                    'activity': actCtrl.text.trim(),
                    'schedule': schedCtrl.text.trim(),
                    'coach': coachCtrl.text.trim(),
                  });
                });
              }
              if (mounted) {
                Navigator.pop(ctx);
                EduFlowToast.showSuccess(context, 'PE session saved.');
              }
            },
            child: const Text('Save Session'),
          ),
        ],
      ),
    );
  }

  Future<void> _openAddSportSheet(HierarchyProvider? hierarchy) async {
    String sport = 'Athletics';
    int? studentId = _students.isNotEmpty
        ? HierarchyAdapter.asInt(_students.first['id'])
        : null;
    String student = _students.isNotEmpty
        ? '${_students.first['full_name']}'
        : 'Student Athlete';
    final roleCtrl = TextEditingController(text: 'Varsity Squad');

    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Add Student to Sports Roster',
          icon: Icons.sports_rounded,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: sport,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Sport / Team'),
                items: const [
                  DropdownMenuItem(
                      value: 'Athletics', child: Text('Athletics')),
                  DropdownMenuItem(
                      value: 'Basketball', child: Text('Basketball')),
                  DropdownMenuItem(value: 'Cricket', child: Text('Cricket')),
                  DropdownMenuItem(value: 'Football', child: Text('Football')),
                  DropdownMenuItem(
                      value: 'Badminton', child: Text('Badminton')),
                ],
                onChanged: (v) => setModal(() => sport = v ?? sport),
              ),
              const SizedBox(height: 12),
              if (_students.isNotEmpty)
                DropdownButtonFormField<int>(
                  value: studentId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Student'),
                  items: _students
                      .map((s) => DropdownMenuItem<int>(
                            value: HierarchyAdapter.asInt(s['id']),
                            child: Text('${s['full_name']}'),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    final found = _students.firstWhere(
                        (s) => HierarchyAdapter.asInt(s['id']) == v);
                    setModal(() {
                      studentId = v;
                      student = '${found['full_name']}';
                    });
                  },
                ),
              const SizedBox(height: 12),
              TextField(
                  controller: roleCtrl,
                  decoration: const InputDecoration(labelText: 'Squad Role')),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (hierarchy != null) {
                  await hierarchy.addSportsMembership(
                    sport: sport,
                    studentName: student,
                    role: roleCtrl.text.trim(),
                  );
                } else {
                  setState(() {
                    _localSports.insert(0, {
                      'sport': sport,
                      'student_name': student,
                      'role': roleCtrl.text.trim(),
                    });
                  });
                }
                if (mounted) {
                  Navigator.pop(ctx);
                  EduFlowToast.showSuccess(context, 'Added to $sport roster.');
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Module 5: Extracurriculars, Clubs, Event Registration & Honors ----
  Widget _buildClubsAwards(HierarchyProvider? hierarchy, bool isDark) {
    final clubs = hierarchy?.clubEnrollments ?? _localClubs;
    final events = hierarchy?.clubEvents ?? _localClubEvents;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Cultural, Music, Science Clubs & Honor Roll',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15.5,
                color: TierPalette.textPrimary(isDark),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  onPressed: () => _openAddClubSheet(hierarchy),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                  label: const Text('Enroll'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openClubEventSheet(hierarchy),
                  icon: const Icon(Icons.event_available_rounded, size: 16),
                  label: const Text('Register Event'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Club Memberships & Student Honors',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: TierPalette.textSecondary(isDark),
          ),
        ),
        const SizedBox(height: 6),
        if (clubs.isEmpty)
          const EduFlowCard(
            child: Text(
                'No club enrollments yet. Enroll students in Robotics, Cultural, or Science clubs.'),
          )
        else
          ...clubs.map((c) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.workspace_premium_rounded,
                          color: TierPalette.servicesRose),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${c['student_name']} · ${c['club']}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: TierPalette.textPrimary(isDark),
                              ),
                            ),
                            Text(
                              '${c['achievement']}',
                              style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        const SizedBox(height: 14),
        Text(
          'Upcoming Club Events & Competitions',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: TierPalette.textSecondary(isDark),
          ),
        ),
        const SizedBox(height: 6),
        if (events.isEmpty)
          const EduFlowCard(
            child: Text('No club events registered yet. Tap Register Event to add one.'),
          )
        else
          ...events.map((ev) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${ev['title']}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: TierPalette.textPrimary(isDark),
                              ),
                            ),
                            Text(
                              '${ev['club']} · ${ev['date_label']}',
                              style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark),
                              ),
                            ),
                          ],
                        ),
                      ),
                      EduFlowStatusBadge.active(
                          label: 'REGISTERED', showArrow: false),
                    ],
                  ),
                ),
              )),
      ],
    );
  }

  Future<void> _openClubEventSheet(HierarchyProvider? hierarchy) async {
    final titleCtrl = TextEditingController(text: 'Annual Robotics Expo');
    String club = 'Robotics & AI Club';
    final dateCtrl = TextEditingController(text: 'Jan 15, 2027 · Auditorium');

    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Register Extracurricular Event',
          icon: Icons.event_rounded,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Event Title')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: club,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Organizing Club'),
                items: const [
                  DropdownMenuItem(
                      value: 'Robotics & AI Club',
                      child: Text('Robotics & AI Club')),
                  DropdownMenuItem(
                      value: 'Science & Olympiad Society',
                      child: Text('Science & Olympiad Society')),
                  DropdownMenuItem(
                      value: 'Music & Cultural Guild',
                      child: Text('Music & Cultural Guild')),
                  DropdownMenuItem(
                      value: 'Debate & Model UN',
                      child: Text('Debate & Model UN')),
                ],
                onChanged: (v) => setModal(() => club = v ?? club),
              ),
              const SizedBox(height: 12),
              TextField(
                  controller: dateCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Schedule & Venue')),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (hierarchy != null) {
                  await hierarchy.addClubEvent(
                    title: titleCtrl.text.trim(),
                    clubName: club,
                    dateLabel: dateCtrl.text.trim(),
                  );
                } else {
                  setState(() {
                    _localClubEvents.insert(0, {
                      'title': titleCtrl.text.trim(),
                      'club': club,
                      'date_label': dateCtrl.text.trim(),
                      'registered': true,
                    });
                  });
                }
                if (mounted) {
                  Navigator.pop(ctx);
                  EduFlowToast.showSuccess(
                      context, 'Club event registration recorded.');
                }
              },
              child: const Text('Register Event'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddClubSheet(HierarchyProvider? hierarchy) async {
    String club = 'Robotics & AI Club';
    int? studentId = _students.isNotEmpty
        ? HierarchyAdapter.asInt(_students.first['id'])
        : null;
    String student =
        _students.isNotEmpty ? '${_students.first['full_name']}' : 'Club Member';
    final achCtrl = TextEditingController(text: 'Honor Roll · Active Member');

    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Enroll in Club / Honor Roll',
          icon: Icons.groups_rounded,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: club,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Club'),
                items: const [
                  DropdownMenuItem(
                      value: 'Robotics & AI Club',
                      child: Text('Robotics & AI Club')),
                  DropdownMenuItem(
                      value: 'Science & Olympiad Society',
                      child: Text('Science & Olympiad Society')),
                  DropdownMenuItem(
                      value: 'Music & Cultural Guild',
                      child: Text('Music & Cultural Guild')),
                  DropdownMenuItem(
                      value: 'Debate & Model UN',
                      child: Text('Debate & Model UN')),
                ],
                onChanged: (v) => setModal(() => club = v ?? club),
              ),
              const SizedBox(height: 12),
              if (_students.isNotEmpty)
                DropdownButtonFormField<int>(
                  value: studentId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Student'),
                  items: _students
                      .map((s) => DropdownMenuItem<int>(
                            value: HierarchyAdapter.asInt(s['id']),
                            child: Text('${s['full_name']}'),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    final found = _students.firstWhere(
                        (s) => HierarchyAdapter.asInt(s['id']) == v);
                    setModal(() {
                      studentId = v;
                      student = '${found['full_name']}';
                    });
                  },
                ),
              const SizedBox(height: 12),
              TextField(
                  controller: achCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Role / Award Note')),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (hierarchy != null) {
                  await hierarchy.addClubEnrollment(
                    clubName: club,
                    studentName: student,
                    achievement: achCtrl.text.trim(),
                  );
                } else {
                  setState(() {
                    _localClubs.insert(0, {
                      'club': club,
                      'student_name': student,
                      'achievement': achCtrl.text.trim(),
                    });
                  });
                }
                if (mounted) {
                  Navigator.pop(ctx);
                  EduFlowToast.showSuccess(context, 'Club membership saved.');
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
