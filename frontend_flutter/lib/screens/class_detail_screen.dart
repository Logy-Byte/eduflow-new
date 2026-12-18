import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_ui_components.dart';
import 'student_detail_screen.dart';

class ClassDetailScreen extends StatefulWidget {
  final int classId;
  final String title;

  const ClassDetailScreen({
    super.key,
    required this.classId,
    required this.title,
  });

  @override
  State<ClassDetailScreen> createState() => _ClassDetailScreenState();
}

class _ClassDetailScreenState extends State<ClassDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  static const _dayNames = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 5, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ApiService().get('/classes/${widget.classId}/overview');
      if (!mounted) return;
      setState(() {
        _data = res is Map ? Map<String, dynamic>.from(res) : {};
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final info = (_data?['class_info'] as Map?)?.cast<String, dynamic>() ?? {};
    final label = info.isNotEmpty
        ? '${info['name'] ?? ''} - ${info['section'] ?? ''}'
        : widget.title;

    return Scaffold(
      appBar: AppBar(
        title: Text(label),
        actions: [
          IconButton(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Overview'),
            Tab(text: 'Students'),
            Tab(text: 'Teachers & Subjects'),
            Tab(text: 'Exams & Toppers'),
            Tab(text: 'Attendance & Fees'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(18),
                  child: ApiErrorNotice(message: _error!, onRetry: _load),
                )
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _buildOverviewTab(isDark),
                    _buildStudentsTab(isDark),
                    _buildTeachersSubjectsTab(isDark),
                    _buildExamsTab(isDark),
                    _buildAttendanceFeesTab(isDark),
                  ],
                ),
    );
  }

  Widget _buildOverviewTab(bool isDark) {
    final info = (_data?['class_info'] as Map?)?.cast<String, dynamic>() ?? {};
    final students = (_data?['students'] as List?) ?? [];
    final subjects = (_data?['subjects'] as List?) ?? [];
    final teachers = (_data?['teachers'] as List?) ?? [];
    final att = (_data?['attendance'] as Map?)?.cast<String, dynamic>() ?? {};
    final fees = (_data?['fees'] as Map?)?.cast<String, dynamic>() ?? {};
    final toppers = (_data?['overall_toppers'] as List?) ?? [];
    final ct = (info['class_teacher'] as Map?)?.cast<String, dynamic>();
    final attRate = HierarchyAdapter.asDouble(att['rate_percent']);
    final attColor = EduFlowColorHelper.attendanceRateColor(attRate);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _kpiBox(
                'Students',
                '${students.length} / ${info['capacity'] ?? '-'}',
                Icons.groups_rounded,
                const Color(0xFF6C52FF),
                isDark,
              ),
              _kpiBox(
                'Attendance Rate',
                '${att['rate_percent'] ?? 0}%',
                Icons.fact_check_rounded,
                attColor,
                isDark,
                valueColor: attColor,
              ),
              _kpiBox(
                'Fee Collected',
                '₹${fees['total_paid'] ?? 0}',
                Icons.payments_rounded,
                const Color(0xFF0284C7),
                isDark,
              ),
              _kpiBox(
                'Fee Pending',
                '₹${fees['pending_amount'] ?? 0}',
                Icons.pending_actions_rounded,
                const Color(0xFFF59E0B),
                isDark,
              ),
            ],
          ),
          const SizedBox(height: 16),
          EduFlowCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Class Details',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 10),
                _kv('Academic Year', '${info['academic_year'] ?? '—'}', isDark),
                _kv('Campus', '${info['campus_name'] ?? '—'}', isDark),
                _kv('Shift', '${info['shift_name'] ?? '—'}', isDark),
                _kv('Room', '${info['room_number'] ?? '—'}', isDark),
                _kv(
                  'Class Teacher',
                  ct != null
                      ? '${ct['full_name']} (${ct['email'] ?? ''})'
                      : 'Not assigned',
                  isDark,
                ),
                _kv('Subjects / Faculty',
                    '${subjects.length} subjects · ${teachers.length} faculty',
                    isDark),
              ],
            ),
          ),
          const SizedBox(height: 16),
          EduFlowCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Highest Performers (Overall)',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 10),
                if (toppers.isEmpty)
                  Text(
                    'No exam grades recorded for this class yet.',
                    style: TextStyle(
                        fontSize: 13, color: TierPalette.textSecondary(isDark)),
                  )
                else
                  ...toppers.take(5).toList().asMap().entries.map((entry) {
                    final idx = entry.key;
                    final t = entry.value as Map;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 15,
                        backgroundColor: idx == 0
                            ? const Color(0xFFF59E0B).withValues(alpha: 0.2)
                            : const Color(0xFF6C52FF).withValues(alpha: 0.14),
                        child: Text(
                          '#${idx + 1}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: idx == 0
                                ? const Color(0xFFD97706)
                                : const Color(0xFF6C52FF),
                          ),
                        ),
                      ),
                      title: Text('${t['student_name'] ?? ''}',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                          '${t['obtained']} / ${t['max']} (${t['exams_count']} papers)'),
                      trailing: Text(
                        '${t['percentage']}%',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStudentsTab(bool isDark) {
    final students = (_data?['students'] as List?) ?? [];
    final canManage = context.read<AuthProvider>().hasPermission('students.manage');
    if (students.isEmpty) {
      return const Center(child: Text('No students enrolled in this class yet.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: students.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final s = Map<String, dynamic>.from(students[i] as Map);
        final sid = HierarchyAdapter.asInt(s['id']);
        return EduFlowCard(
          onTap: sid == null
              ? null
              : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StudentDetailScreen(
                        studentId: sid,
                        title: '${s['full_name'] ?? 'Student'}',
                        canManage: canManage,
                      ),
                    ),
                  ).then((_) => _load()),
          child: Row(
            children: [
              CircleAvatar(
                child: Text(
                  ('${s['full_name'] ?? 'S'}').isNotEmpty
                      ? ('${s['full_name']}').substring(0, 1).toUpperCase()
                      : 'S',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${s['full_name'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      'Roll: ${s['roll_number'] ?? '—'} · Adm: ${s['admission_number'] ?? '—'}',
                      style: TextStyle(
                          fontSize: 12,
                          color: TierPalette.textSecondary(isDark)),
                    ),
                    if ((s['parent_name'] ?? '').toString().isNotEmpty)
                      Text(
                        'Parent: ${s['parent_name']} (${s['parent_phone'] ?? s['phone'] ?? '—'})',
                        style: TextStyle(
                            fontSize: 12,
                            color: TierPalette.textSecondary(isDark)),
                      ),
                  ],
                ),
              ),
              EduFlowStatusBadge(label: '${s['status'] ?? 'active'}'.toUpperCase()),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTeachersSubjectsTab(bool isDark) {
    final teachers = (_data?['teachers'] as List?) ?? [];
    final subjects = (_data?['subjects'] as List?) ?? [];
    final timetable = (_data?['timetable'] as List?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Assigned Teachers & Lecturers',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 8),
        if (teachers.isEmpty)
          const EduFlowCard(child: Text('No teachers assigned yet.'))
        else
          ...teachers.map((item) {
            final t = item as Map;
            final roles = (t['roles'] as List?)?.join(', ') ?? '';
            final subs = (t['subjects'] as List?)?.join(', ') ?? '';
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(child: Icon(Icons.person_rounded)),
                  title: Text('${t['full_name'] ?? ''}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text([
                    if (roles.isNotEmpty) roles,
                    if (subs.isNotEmpty) 'Subjects: $subs',
                    if ((t['email'] ?? '').toString().isNotEmpty) '${t['email']}',
                  ].join(' · ')),
                ),
              ),
            );
          }),
        const SizedBox(height: 16),
        const Text('Subjects',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 8),
        if (subjects.isEmpty)
          const EduFlowCard(child: Text('No subjects linked to this class yet.'))
        else
          ...subjects.map((item) {
            final sub = item as Map;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${sub['name'] ?? ''}',
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            'Code: ${sub['code'] ?? '—'} · Credits: ${sub['credits'] ?? 1}',
                            style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark)),
                          ),
                        ],
                      ),
                    ),
                    Text('${sub['teacher_name'] ?? 'Unassigned'}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 16),
        const Text('Timetable Slots',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 8),
        if (timetable.isEmpty)
          const EduFlowCard(child: Text('No timetable slots scheduled yet.'))
        else
          ...timetable.map((item) {
            final sl = item as Map;
            final dayIdx = HierarchyAdapter.asInt(sl['day_of_week']) ?? 0;
            final day = (dayIdx >= 0 && dayIdx < _dayNames.length)
                ? _dayNames[dayIdx]
                : 'Day $dayIdx';
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: EduFlowCard(
                child: Row(
                  children: [
                    SizedBox(
                      width: 90,
                      child: Text(
                        '$day P${sl['period_number'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Expanded(
                      child: Text(
                          '${sl['subject_name'] ?? 'Subject'} (${sl['teacher_name'] ?? 'TBA'})'),
                    ),
                    Text('${sl['start_time'] ?? ''}-${sl['end_time'] ?? ''}',
                        style: TextStyle(
                            fontSize: 12,
                            color: TierPalette.textSecondary(isDark))),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildExamsTab(bool isDark) {
    final exams = (_data?['exams'] as List?) ?? [];
    final toppers = (_data?['overall_toppers'] as List?) ?? [];
    if (exams.isEmpty && toppers.isEmpty) {
      return const Center(child: Text('No exams scheduled for this class yet.'));
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (exams.isEmpty)
          const EduFlowCard(child: Text('No exam schedules found.'))
        else
          ...exams.map((item) {
            final ex = item as Map;
            final highest = ex['highest_scorer'] as Map?;
            final subjects = (ex['subjects'] as List?) ?? [];
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: EduFlowCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text('${ex['exam_name'] ?? ''}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15)),
                        ),
                        EduFlowStatusBadge(
                            label: ex['is_published'] == true
                                ? 'PUBLISHED'
                                : 'DRAFT'),
                      ],
                    ),
                    if (highest != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.emoji_events_rounded,
                                color: Color(0xFFD97706), size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Highest: ${highest['student_name']} · ${highest['obtained']}/${highest['max']} (${highest['percentage']}%)',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    ...subjects.map((subItem) {
                      final sub = subItem as Map;
                      final sh = sub['highest'] as Map?;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                  '${sub['subject_name']} (${sub['exam_date'] ?? ''})'),
                            ),
                            Text(
                              sh != null
                                  ? 'Top: ${sh['student_name']} (${sh['marks_obtained']}/${sub['max_marks']})'
                                  : 'Not graded (${sub['graded_count']})',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: TierPalette.textSecondary(isDark)),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildAttendanceFeesTab(bool isDark) {
    final att = (_data?['attendance'] as Map?)?.cast<String, dynamic>() ?? {};
    final fees = (_data?['fees'] as Map?)?.cast<String, dynamic>() ?? {};
    final recentDates = (att['recent_dates'] as List?) ?? [];
    final attRate = HierarchyAdapter.asDouble(att['rate_percent']);
    final rateColor = EduFlowColorHelper.attendanceRateColor(attRate);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Attendance Summary',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: rateColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${att['rate_percent'] ?? 0}%',
                      style: TextStyle(
                        color: rateColor,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _countPill('Present', '${att['present'] ?? 0}',
                      EduFlowColorHelper.attendanceStatusColor('present')),
                  _countPill('Absent', '${att['absent'] ?? 0}',
                      EduFlowColorHelper.attendanceStatusColor('absent')),
                  _countPill('Late', '${att['late'] ?? 0}',
                      EduFlowColorHelper.attendanceStatusColor('late')),
                  _countPill('Excused', '${att['excused'] ?? 0}',
                      EduFlowColorHelper.attendanceStatusColor('excused')),
                ],
              ),
              const SizedBox(height: 8),
              _kv('Total Records', '${att['total_records'] ?? 0}', isDark),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (recentDates.isNotEmpty)
          EduFlowCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Recent Attendance Sessions',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 8),
                ...recentDates.map((d) {
                  final day = d as Map;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('${day['date']}',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                            'P: ${day['present']} · A: ${day['absent']} · L: ${day['late']}'),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        const SizedBox(height: 12),
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Class Fee Summary',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 8),
              _kv('Invoices Issued', '${fees['invoice_count'] ?? 0}', isDark),
              _kv('Unpaid / Partial Invoices', '${fees['unpaid_count'] ?? 0}',
                  isDark),
              _kv('Total Invoiced', '₹${fees['total_invoiced'] ?? 0}', isDark),
              _kv('Total Collected', '₹${fees['total_paid'] ?? 0}', isDark),
              _kv('Pending Balance', '₹${fees['pending_amount'] ?? 0}', isDark),
            ],
          ),
        ),
      ],
    );
  }

  Widget _kpiBox(
      String label, String value, IconData icon, Color color, bool isDark,
      {Color? valueColor}) {
    return SizedBox(
      width: 160,
      child: EduFlowCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 8),
            Text(value,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: valueColor)),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(
                    fontSize: 12, color: TierPalette.textSecondary(isDark))),
          ],
        ),
      ),
    );
  }

  Widget _countPill(String label, String count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        '$label: $count',
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _kv(String k, String v, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k,
              style: TextStyle(
                  fontSize: 12.5, color: TierPalette.textSecondary(isDark))),
          const SizedBox(width: 12),
          Flexible(
            child: Text(v,
                textAlign: TextAlign.end,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
