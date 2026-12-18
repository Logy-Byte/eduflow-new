import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/timetable_repeat_dialog.dart';
import '../widgets/timetable_slot_form.dart';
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

  Future<void> _addClassTimetableSlot({int day = 0}) async {
    final info = (_data?['class_info'] as Map?)?.cast<String, dynamic>() ?? {};
    final shiftId = HierarchyAdapter.asInt(info['shift_id']);
    try {
      final subjects = await ApiService().get('/subjects');
      final teachers = await ApiService().get('/teachers');
      if (!mounted) return;
      final forClass = (subjects is List ? subjects : [])
          .where((s) => s['class_id'] == null || s['class_id'] == widget.classId)
          .toList();
      final data = await showTimetableSlotForm(
        context,
        subjects: forClass,
        teachers: teachers is List ? teachers : [],
        dayOfWeek: day,
        classId: widget.classId,
        shiftId: shiftId,
      );
      if (data == null) return;
      await ApiService().post('/timetable', {
        ...data,
        'class_id': widget.classId,
        'day_of_week': day,
        if (shiftId != null) 'shift_id': shiftId,
      });
      if (!mounted) return;
      EduFlowToast.showSuccess(context, 'Period added to class timetable.');
      _load();
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    }
  }

  Future<void> _removeClassTimetableSlot(Map slot) async {
    try {
      await ApiService().delete('/timetable/${slot['id']}');
      if (!mounted) return;
      EduFlowToast.showSuccess(context, 'Period removed.');
      _load();
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    }
  }

  Future<void> _repeatDayTimetable() async {
    final ok = await showRepeatDayTimetableDialog(
      context,
      classId: widget.classId,
      initialSourceDay: 0,
    );
    if (ok && mounted) _load();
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
        final canOpen = s['can_open_detail'] != false;
        return EduFlowCard(
          onTap: (!canOpen || sid == null)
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
                      canOpen
                          ? 'Roll: ${s['roll_number'] ?? '—'} · Adm: ${s['admission_number'] ?? '—'}'
                          : 'Roll: ${s['roll_number'] ?? '—'}${s['shift_name'] != null ? ' · ${s['shift_name']}' : ''}',
                      style: TextStyle(
                          fontSize: 12,
                          color: TierPalette.textSecondary(isDark)),
                    ),
                    if (canOpen && (s['parent_name'] ?? '').toString().isNotEmpty)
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
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Class Timetable (Table View)',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            if (context.read<AuthProvider>().hasPermission('timetable.manage'))
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _repeatDayTimetable,
                    icon: const Icon(Icons.copy_all_rounded, size: 16),
                    label: const Text('Repeat Day'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _addClassTimetableSlot(day: 0),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Add Period'),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 10),
        _buildTimetableTable(timetable, isDark),
      ],
    );
  }

  Widget _buildTimetableTable(List<dynamic> timetable, bool isDark) {
    final canManage =
        context.read<AuthProvider>().hasPermission('timetable.manage');
    final Map<String, Map<String, dynamic>> cellMap = {};
    int maxPeriod = 6;
    for (final raw in timetable) {
      if (raw is! Map) continue;
      final d = HierarchyAdapter.asInt(raw['day_of_week']) ?? 0;
      final p = HierarchyAdapter.asInt(raw['period_number']) ?? 1;
      if (p > maxPeriod && p <= 8) maxPeriod = p;
      cellMap['$d:$p'] = Map<String, dynamic>.from(raw);
    }

    return EduFlowCard(
      padding: const EdgeInsets.all(10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const FixedColumnWidth(132),
          border: TableBorder.all(
            color: TierPalette.hairlineBorder(isDark),
            borderRadius: BorderRadius.circular(8),
          ),
          children: [
            TableRow(
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : const Color(0xFFF8FAFC),
              ),
              children: [
                const Padding(
                  padding: EdgeInsets.all(10),
                  child: Text('Period',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                ),
                ...List.generate(
                  6,
                  (d) => Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(_dayNames[d],
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
            for (int p = 1; p <= maxPeriod; p++)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text('P$p',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  for (int d = 0; d < 6; d++)
                    _buildTableCell(cellMap['$d:$p'], d, canManage, isDark),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTableCell(
      Map<String, dynamic>? slot, int day, bool canManage, bool isDark) {
    if (slot == null) {
      return SizedBox(
        height: 74,
        child: Center(
          child: canManage
              ? IconButton(
                  tooltip: 'Add period on ${_dayNames[day]}',
                  icon: Icon(Icons.add_circle_outline_rounded,
                      size: 18, color: TierPalette.textSecondary(isDark)),
                  onPressed: () => _addClassTimetableSlot(day: day),
                )
              : Text('—',
                  style: TextStyle(color: TierPalette.textSecondary(isDark))),
        ),
      );
    }
    final isLeisure = (slot['slot_type'] ?? 'regular') == 'leisure';
    final subColor = EduFlowColorHelper.subjectColor(
      slot['subject_id'] ?? slot['subject_name'],
      isLeisure: isLeisure,
    );
    return Container(
      height: 74,
      padding: const EdgeInsets.all(6),
      color: subColor.withValues(alpha: isDark ? 0.16 : 0.08),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isLeisure
                      ? 'Leisure / Free'
                      : '${slot['subject_name'] ?? 'Subject'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                      color: subColor),
                ),
              ),
              if (canManage)
                GestureDetector(
                  onTap: () => _removeClassTimetableSlot(slot),
                  child: const Icon(Icons.close_rounded,
                      size: 13, color: Colors.redAccent),
                ),
            ],
          ),
          Text(
            isLeisure
                ? 'Free Period'
                : '${slot['teacher_name'] ?? 'Faculty'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: subColor),
          ),
          Text(
            '${slot['start_time'] ?? ''}-${slot['end_time'] ?? ''}',
            style: TextStyle(
                fontSize: 9.5, color: TierPalette.textSecondary(isDark)),
          ),
        ],
      ),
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
