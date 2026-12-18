import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/faculty_edit_form.dart';

class TeacherDetailScreen extends StatefulWidget {
  final int teacherId;
  final String title;
  final bool canManage;
  final List<dynamic> departments;

  const TeacherDetailScreen({
    super.key,
    required this.teacherId,
    required this.title,
    this.canManage = false,
    this.departments = const [],
  });

  @override
  State<TeacherDetailScreen> createState() => _TeacherDetailScreenState();
}

class _TeacherDetailScreenState extends State<TeacherDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Map<String, dynamic>? _data;
  List<dynamic> _departments = [];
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
    _departments = widget.departments;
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
      final res =
          await ApiService().get('/teachers/${widget.teacherId}/overview');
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

  Future<void> _editTeacher() async {
    final t = (_data?['teacher'] as Map?)?.cast<String, dynamic>();
    if (t == null) return;
    final body = await showFacultyEditForm(context, teacher: t);
    if (body == null) return;
    try {
      await ApiService().put('/teachers/${t['id']}', body);
      if (!mounted) return;
      EduFlowToast.showSuccess(context, 'Faculty profile updated.');
      _load();
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = (_data?['teacher'] as Map?)?.cast<String, dynamic>() ?? {};
    final name = (t['full_name'] ?? widget.title).toString();

    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: [
          if (widget.canManage && t.isNotEmpty)
            IconButton(
              onPressed: _editTeacher,
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit Faculty',
            ),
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
            Tab(text: 'Profile'),
            Tab(text: 'Classes & Subjects'),
            Tab(text: 'Timetable'),
            Tab(text: 'Attendance & Leaves'),
            Tab(text: 'Payroll & Activity'),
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
                    _buildProfileTab(isDark),
                    _buildClassesSubjectsTab(isDark),
                    _buildTimetableTab(isDark),
                    _buildAttendanceLeavesTab(isDark),
                    _buildPayrollActivityTab(isDark),
                  ],
                ),
    );
  }

  Widget _buildProfileTab(bool isDark) {
    final t = (_data?['teacher'] as Map?)?.cast<String, dynamic>() ?? {};
    final classes = (_data?['assigned_classes'] as List?) ?? [];
    final subjects = (_data?['assigned_subjects'] as List?) ?? [];
    final timetable = (_data?['timetable'] as List?) ?? [];
    final att = (_data?['attendance'] as Map?)?.cast<String, dynamic>() ?? {};

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _statChip('Classes', '${classes.length}', isDark),
              _statChip('Subjects', '${subjects.length}', isDark),
              _statChip('Weekly Periods', '${timetable.length}', isDark),
              _statChip('Attendance Days', '${att['present'] ?? 0}', isDark),
            ],
          ),
          const SizedBox(height: 14),
          EduFlowCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Faculty & Contact Details',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 8),
                _kv('Employee Code', '${t['employee_code'] ?? '—'}', isDark),
                _kv('Email', '${t['email'] ?? '—'}', isDark),
                _kv('Phone', '${t['phone'] ?? '—'}', isDark),
                _kv('Department', '${t['department_name'] ?? '—'}', isDark),
                _kv('Shift', '${t['shift_name'] ?? '—'}', isDark),
                _kv('Designation', '${t['designation'] ?? '—'}', isDark),
                _kv('Qualification', '${t['qualification'] ?? '—'}', isDark),
                _kv('Specialization', '${t['specialization'] ?? '—'}', isDark),
                _kv('Employment Type', '${t['employment_type'] ?? '—'}',
                    isDark),
                _kv('Joining Date', '${t['joining_date'] ?? '—'}', isDark),
                _kv('Max Weekly Hours', '${t['max_weekly_hours'] ?? '—'}',
                    isDark),
                _kv('Status', t['is_active'] == false ? 'INACTIVE' : 'ACTIVE',
                    isDark),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClassesSubjectsTab(bool isDark) {
    final classes = (_data?['assigned_classes'] as List?) ?? [];
    final subjects = (_data?['assigned_subjects'] as List?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Assigned Classes (Class Teacher)',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 8),
        if (classes.isEmpty)
          const EduFlowCard(child: Text('Not assigned as class teacher.'))
        else
          ...classes.map((item) {
            final c = item as Map;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${c['name']} - ${c['section']}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('Capacity: ${c['capacity'] ?? '-'}',
                        style: TextStyle(
                            fontSize: 12,
                            color: TierPalette.textSecondary(isDark))),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 16),
        const Text('Assigned Subjects',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 8),
        if (subjects.isEmpty)
          const EduFlowCard(child: Text('No subjects assigned yet.'))
        else
          ...subjects.map((item) {
            final s = item as Map;
            final subColor =
                EduFlowColorHelper.subjectColor(s['id'] ?? s['name']);
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 4,
                      height: 36,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        color: subColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${s['name'] ?? ''}',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: subColor)),
                          Text(
                            'Code: ${s['code'] ?? '—'} · Class: ${s['class_name'] ?? '—'}',
                            style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark)),
                          ),
                        ],
                      ),
                    ),
                    Text('${s['credits'] ?? 1} cr',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildTimetableTab(bool isDark) {
    final timetable = (_data?['timetable'] as List?) ?? [];
    if (timetable.isEmpty) {
      return const Center(child: Text('No timetable lectures assigned yet.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: timetable.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final sl = timetable[i] as Map;
        final dayIdx = HierarchyAdapter.asInt(sl['day_of_week']) ?? 0;
        final day = (dayIdx >= 0 && dayIdx < _dayNames.length)
            ? _dayNames[dayIdx]
            : 'Day $dayIdx';
        final subColor =
            EduFlowColorHelper.subjectColor(sl['subject_name'] ?? sl['id']);
        return EduFlowCard(
          child: Row(
            children: [
              Container(
                width: 4,
                height: 36,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: subColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              SizedBox(
                width: 84,
                child: Text(
                  '$day · P${sl['period_number'] ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${sl['subject_name'] ?? 'Subject'}',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, color: subColor)),
                    Text(
                      '${sl['class_name'] ?? 'Class'}${sl['room_number'] != null ? ' · Room ${sl['room_number']}' : ''}',
                      style: TextStyle(
                          fontSize: 12,
                          color: TierPalette.textSecondary(isDark)),
                    ),
                  ],
                ),
              ),
              Text('${sl['start_time'] ?? ''}-${sl['end_time'] ?? ''}',
                  style: TextStyle(
                      fontSize: 12, color: TierPalette.textSecondary(isDark))),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAttendanceLeavesTab(bool isDark) {
    final att = (_data?['attendance'] as Map?)?.cast<String, dynamic>() ?? {};
    final logs = (att['logs'] as List?) ?? [];
    final leaves = (_data?['leaves'] as List?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Staff Attendance Summary',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 8),
              _kv('Present', '${att['present'] ?? 0}', isDark),
              _kv('Absent', '${att['absent'] ?? 0}', isDark),
              _kv('Late / Half Day',
                  '${att['late'] ?? 0} / ${att['half_day'] ?? 0}', isDark),
              _kv('Leave / On Duty',
                  '${att['leave'] ?? 0} / ${att['on_duty'] ?? 0}', isDark),
              _kv('Total Logged Hours', '${att['total_hours'] ?? 0} hrs',
                  isDark),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text('Recent Attendance Logs',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 6),
        if (logs.isEmpty)
          const EduFlowCard(child: Text('No attendance records yet.'))
        else
          ...logs.map((item) {
            final row = item as Map;
            final st = '${row['status'] ?? ''}';
            final stColor = EduFlowColorHelper.attendanceStatusColor(st);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: EduFlowCard(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${row['date'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: stColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        st.toUpperCase(),
                        style: TextStyle(
                          color: stColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 12),
        const Text('Leave Applications',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 6),
        if (leaves.isEmpty)
          const EduFlowCard(child: Text('No leave applications.'))
        else
          ...leaves.map((item) {
            final lv = item as Map;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: EduFlowCard(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                          '${lv['leave_type']} · ${lv['start_date']} to ${lv['end_date']} (${lv['reason']})'),
                    ),
                    EduFlowStatusBadge(
                        label: '${lv['status'] ?? ''}'.toUpperCase()),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildPayrollActivityTab(bool isDark) {
    final payslips = (_data?['payslips'] as List?) ?? [];
    final assignments = (_data?['assignments'] as List?) ?? [];
    final activity = (_data?['activity'] as List?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Payslips',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 6),
        if (payslips.isEmpty)
          const EduFlowCard(child: Text('No payslips available.'))
        else
          ...payslips.map((item) {
            final ps = item as Map;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: EduFlowCard(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Month: ${ps['month']}',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        Text('Gross: ₹${ps['gross_salary']} · Net: ₹${ps['net_salary']}'),
                      ],
                    ),
                    EduFlowStatusBadge(
                        label: '${ps['status'] ?? ''}'.toUpperCase()),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 12),
        const Text('Assignments Created',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 6),
        if (assignments.isEmpty)
          const EduFlowCard(child: Text('No assignments created yet.'))
        else
          ...assignments.map((item) {
            final a = item as Map;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: EduFlowCard(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${a['title'] ?? ''}'),
                  subtitle: Text(
                      '${a['class_name'] ?? ''} · ${a['subject_name'] ?? ''}'),
                ),
              ),
            );
          }),
        const SizedBox(height: 12),
        const Text('Recent Activity',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 6),
        if (activity.isEmpty)
          const EduFlowCard(child: Text('No activity logs yet.'))
        else
          ...activity.map((item) {
            final ac = item as Map;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: EduFlowCard(
                child: Row(
                  children: [
                    const Icon(Icons.history_rounded, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${ac['action'] ?? ''}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text('${ac['created_at'] ?? ''}',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: TierPalette.textSecondary(isDark))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _statChip(String label, String value, bool isDark) {
    return SizedBox(
      width: 155,
      child: EduFlowCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(
                    fontSize: 12, color: TierPalette.textSecondary(isDark))),
          ],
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
