import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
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

  List<dynamic> _students = [];
  List<dynamic> _classes = [];
  List<dynamic> _exams = [];
  Map<String, dynamic>? _attSummary;
  Map<String, dynamic>? _dashOverview;

  int? _selectedStudentId;
  String _certType = 'id_card';

  // Local fallbacks when mounted without HierarchyProvider in isolated tests
  final Map<String, Map<String, bool>> _localKyc = {};
  final List<Map<String, dynamic>> _localIssued = [];
  final List<Map<String, dynamic>> _localSports = [];
  final List<Map<String, dynamic>> _localClubs = [];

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
    ]);
    if (!mounted) return;
    setState(() {
      _students = results[0] is List ? results[0] as List : [];
      _classes = results[1] is List ? results[1] as List : [];
      _exams = results[2] is List ? results[2] as List : [];
      _attSummary =
          results[3] is Map ? Map<String, dynamic>.from(results[3] as Map) : null;
      _dashOverview =
          results[4] is Map ? Map<String, dynamic>.from(results[4] as Map) : null;
      if (_students.isNotEmpty && _selectedStudentId == null) {
        _selectedStudentId = HierarchyAdapter.asInt(_students.first['id']);
      }
      _isLoading = false;
    });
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: _buildModule(auth, hierarchy),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModule(
    AuthProvider auth,
    HierarchyProvider? hierarchy,
  ) {
    switch (_selectedModule) {
      case 0:
        return _buildRegistrationKyc(auth, hierarchy);
      case 1:
        return _buildReportsAnalytics(auth);
      case 2:
        return _buildCertifications(auth, hierarchy);
      case 3:
        return _buildSportsAthletics(hierarchy);
      case 4:
      default:
        return _buildClubsAwards(hierarchy);
    }
  }

  // ---- Module 1: Registration, KYC & Digital ID ----
  Widget _buildRegistrationKyc(
    AuthProvider auth,
    HierarchyProvider? hierarchy,
  ) {
    final s = _selectedStudent;
    final orgName = auth.org?.name ?? 'EduFlow Institution';
    final orgSlug = auth.org?.slug ?? 'EDU';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
          const SizedBox(height: 14),
          if (s != null) ...[
            DigitalIdAndCertificateCard(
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
            ),
            const SizedBox(height: 14),
            EduFlowCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Admission KYC & Document Verification',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 8),
                  ..._kycDocs.map((doc) {
                    final key = '${s['id']}';
                    final map = hierarchy?.kycForStudent(key) ??
                        _localKyc[key] ??
                        const {};
                    final checked = map[doc] == true;
                    return CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(doc, style: const TextStyle(fontSize: 13.5)),
                      value: checked,
                      onChanged: (_) async {
                        if (hierarchy != null) {
                          await hierarchy.toggleStudentKycDoc(key, doc);
                        } else {
                          setState(() {
                            final current =
                                Map<String, bool>.from(_localKyc[key] ?? {});
                            current[doc] = !checked;
                            _localKyc[key] = current;
                          });
                        }
                      },
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }

  // ---- Module 2: Reports & Analytics (fl_chart) ----
  Widget _buildReportsAnalytics(AuthProvider auth) {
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 700 ? 3 : 2;
            return GridView.count(
              crossAxisCount: cols,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.35,
              children: [
                BentoKpiTile(
                  icon: Icons.fact_check_rounded,
                  iconColor: const Color(0xFF10B981),
                  iconBg: const Color(0xFFE8F8F0),
                  value: '${attRate.toStringAsFixed(1)}%',
                  label: 'Attendance Analytics',
                  badge: 'Live',
                ),
                BentoKpiTile(
                  icon: Icons.people_alt_rounded,
                  iconColor: AppConstants.primaryIndigo,
                  iconBg: const Color(0xFFF0EEFE),
                  value: '${_students.length}',
                  label: 'Total Enrolled',
                  badge: '${_classes.length} Classes',
                ),
                BentoKpiTile(
                  icon: Icons.assignment_turned_in_rounded,
                  iconColor: const Color(0xFF0284C7),
                  iconBg: const Color(0xFFE0F2FE),
                  value: '${_exams.length}',
                  label: 'Exam Cycles',
                  badge: 'Transcripts',
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Wing Enrollment & Performance Distribution',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 200,
                child: BarChart(
                  BarChartData(
                    maxY: (maxCount + 2).toDouble(),
                    borderData: FlBorderData(show: false),
                    gridData: const FlGridData(show: true, drawVerticalLine: false),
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
                                style: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w600),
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
      ],
    );
  }

  // ---- Module 3: Certifications & Credentials ----
  Widget _buildCertifications(
    AuthProvider auth,
    HierarchyProvider? hierarchy,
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
          : (_certType == 'graduation' ? 'GRD' : 'BDG'),
    );

    return Column(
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
        const SizedBox(height: 14),
        DigitalIdAndCertificateCard(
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
              ? 'Certifies good conduct and academic clearance for transfer.'
              : (_certType == 'graduation'
                  ? 'Awarded for successful completion of academic curriculum.'
                  : (_certType == 'badge'
                      ? 'Verified Academic Excellence & Leadership Honor Badge.'
                      : null)),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () async {
            final name = s != null ? '${s['full_name']}' : 'Sample Student';
            final cls =
                s != null ? '${s['class_name'] ?? 'Class'}' : 'Grade 10 - A';
            if (hierarchy != null) {
              await hierarchy.recordCredential(
                studentName: name,
                classLabel: cls,
                type: _certType,
                serial: serial,
              );
            } else {
              setState(() {
                _localIssued.insert(0, {
                  'student_name': name,
                  'class_label': cls,
                  'type': _certType,
                  'serial': serial,
                });
              });
            }
            if (mounted) {
              EduFlowToast.showSuccess(context, 'Credential $serial issued.');
            }
          },
          icon: const Icon(Icons.verified_rounded, size: 18),
          label: const Text('Issue & Log Verifiable Credential'),
        ),
        if (issued.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Issued Credentials Log',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 8),
          ...issued.take(5).map((c) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${c['student_name']} · ${'${c['type']}'.toUpperCase()}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 13),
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
  }

  // ---- Module 4: Sports & Athletics ----
  Widget _buildSportsAthletics(HierarchyProvider? hierarchy) {
    final rosters = hierarchy?.sportsRosters ?? _localSports;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text('Sports Teams, Rosters & PE Tracking',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
            ),
            FilledButton.icon(
              onPressed: () => _openAddSportSheet(hierarchy),
              icon: const Icon(Icons.sports_soccer_rounded, size: 17),
              label: const Text('Add Player'),
            ),
          ],
        ),
        const SizedBox(height: 12),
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
                            Text('${r['student_name']}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 14)),
                            Text('${r['sport']} · ${r['role']}',
                                style: TextStyle(
                                    fontSize: 12, color: Colors.grey.shade600)),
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

  Future<void> _openAddSportSheet(HierarchyProvider? hierarchy) async {
    String sport = 'Athletics';
    int? studentId =
        _students.isNotEmpty ? HierarchyAdapter.asInt(_students.first['id']) : null;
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
                  DropdownMenuItem(value: 'Athletics', child: Text('Athletics')),
                  DropdownMenuItem(value: 'Basketball', child: Text('Basketball')),
                  DropdownMenuItem(value: 'Cricket', child: Text('Cricket')),
                  DropdownMenuItem(value: 'Football', child: Text('Football')),
                  DropdownMenuItem(value: 'Badminton', child: Text('Badminton')),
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
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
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

  // ---- Module 5: Extracurriculars, Clubs & Awards ----
  Widget _buildClubsAwards(HierarchyProvider? hierarchy) {
    final clubs = hierarchy?.clubEnrollments ?? _localClubs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text('Cultural, Robotics, Science Clubs & Honors',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
            ),
            FilledButton.icon(
              onPressed: () => _openAddClubSheet(hierarchy),
              icon: const Icon(Icons.auto_awesome_rounded, size: 17),
              label: const Text('Enroll'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (clubs.isEmpty)
          const EduFlowCard(
            child: Text('No club enrollments yet. Enroll students in Robotics, Cultural, or Science clubs.'),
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
                            Text('${c['student_name']} · ${c['club']}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 14)),
                            Text('${c['achievement']}',
                                style: TextStyle(
                                    fontSize: 12, color: Colors.grey.shade600)),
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

  Future<void> _openAddClubSheet(HierarchyProvider? hierarchy) async {
    String club = 'Robotics & AI Club';
    int? studentId =
        _students.isNotEmpty ? HierarchyAdapter.asInt(_students.first['id']) : null;
    String student = _students.isNotEmpty
        ? '${_students.first['full_name']}'
        : 'Club Member';
    final achCtrl = TextEditingController(text: 'Active Member');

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
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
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
