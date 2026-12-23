import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/auth_provider.dart';
import 'package:vector_graphics/vector_graphics.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/faculty_edit_form.dart';
import '../widgets/faculty_weekly_timetable.dart';
import '../widgets/attendance_month_calendar.dart';

class TeacherDetailScreen extends StatefulWidget {
  final int teacherId;
  final String title;
  final bool canManage;
  final List<dynamic> departments;
  final VoidCallback? onUpdated;

  const TeacherDetailScreen({
    super.key,
    required this.teacherId,
    required this.title,
    this.canManage = false,
    this.departments = const [],
    this.onUpdated,
  });

  @override
  State<TeacherDetailScreen> createState() => _TeacherDetailScreenState();
}

class _TeacherDetailScreenState extends State<TeacherDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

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

  Object _scope(AuthProvider auth) =>
      (auth.user?.id, auth.org?.id, auth.slug, auth.activeCampusId);
  bool _canEditNow(Object scope) {
    if (!mounted || !widget.canManage) return false;
    final auth = context.read<AuthProvider?>();
    return auth != null &&
        auth.hasPermission('teachers.manage') &&
        _scope(auth) == scope;
  }

  Future<void> _editTeacher() async {
    final auth = context.read<AuthProvider?>();
    if (!widget.canManage ||
        auth == null ||
        !auth.hasPermission('teachers.manage')) return;
    final scope = _scope(auth);
    final t = (_data?['teacher'] as Map?)?.cast<String, dynamic>();
    if (t == null) return;
    final id = HierarchyAdapter.asInt(t['id']);
    if (id == null) return;
    final body = await showFacultyEditForm(context, teacher: t,
        onSubmit: (values) async {
      if (!_canEditNow(scope))
        throw StateError(
            'Faculty permissions or campus changed. Open the form again.');
      await ApiService().put('/teachers/$id', values);
    });
    if (body == null || !_canEditNow(scope)) return;
    widget.onUpdated?.call();
    EduFlowToast.showSuccess(context, 'Faculty profile updated.');
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = context.watch<AuthProvider?>();
    final canEdit =
        widget.canManage && (auth?.hasPermission('teachers.manage') ?? false);
    final t = (_data?['teacher'] as Map?)?.cast<String, dynamic>() ?? {};
    final name = (t['full_name'] ?? widget.title).toString();

    return Scaffold(
      appBar: AppBar(leading: EduFlowBackButton.maybe(context), 
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (canEdit && t.isNotEmpty)
            IconButton(
              onPressed: _editTeacher,
              icon: const EduFlowIcon(Icons.edit_outlined),
              tooltip: 'Edit Faculty',
            ),
          IconButton(
            onPressed: _load,
            icon: const EduFlowIcon(Icons.refresh_rounded),
            tooltip: 'Refresh',
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            _tab(Icons.person_outline_rounded, 'Profile'),
            _tab(Icons.school_outlined, 'Classes & Subjects'),
            _tab(Icons.calendar_month_outlined, 'Timetable'),
            _tab(Icons.fact_check_outlined, 'Attendance & Leaves'),
            _tab(Icons.receipt_long_outlined, 'Payroll & Activity'),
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

  Tab _tab(IconData icon, String label) => Tab(
      height: 48,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        EduFlowIcon(icon, size: 18),
        const SizedBox(width: 7),
        Text(label)
      ]));

  String _value(dynamic v) =>
      v == null || v.toString().trim().isEmpty ? '—' : v.toString().trim();
  String _money(dynamic v) => v == null ? '—' : '₹${_value(v)}';
  Map<String, dynamic> _map(dynamic data) =>
      data is Map ? Map<String, dynamic>.from(data) : {};
  List<Map<String, dynamic>> _items(dynamic data) => data is List
      ? data.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
      : [];
  ColorScheme get _cs => Theme.of(context).colorScheme;
  Widget _heading(String title, IconData icon) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        EduFlowIcon(icon, size: 19, color: _cs.primary),
        const SizedBox(width: 8),
        Expanded(
            child: Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)))
      ]));
  Widget _section(String title, IconData icon, List<Widget> rows) =>
      EduFlowCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _heading(title, icon),
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0)
            Divider(height: 1, color: _cs.outlineVariant.withValues(alpha: .6)),
          rows[i]
        ]
      ]));
  Widget _empty(String asset, String title, String description) => EduFlowCard(
      child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(children: [
            SizedBox(
                width: 100,
                height: 74,
                child: VectorGraphic(
                    loader: AssetBytesLoader(
                        'assets/illustrations/student/$asset.svg.vec'),
                    fit: BoxFit.contain)),
            const SizedBox(height: 8),
            Text(title,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(description,
                textAlign: TextAlign.center,
                style: TextStyle(color: _cs.onSurfaceVariant, fontSize: 12)),
          ])));
  Widget _kv(String title, String value, {required String glyph}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        EduFlowGlyph(name: glyph, size: 20, color: _cs.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
            flex: 4,
            child: Text(title,
                style: TextStyle(fontSize: 12.5, color: _cs.onSurfaceVariant))),
        const SizedBox(width: 10),
        Expanded(
            flex: 6,
            child: Text(value,
                textAlign: TextAlign.end,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600))),
      ]));
  Widget _metric(String label, String value, IconData icon, double width) =>
      SizedBox(
          width: width,
          child: EduFlowCard(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                EduFlowIcon(icon, size: 18, color: _cs.primary),
                const SizedBox(height: 8),
                Text(value,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(label,
                    style:
                        TextStyle(fontSize: 12, color: _cs.onSurfaceVariant)),
              ])));
  Widget _record(String title, String subtitle, IconData icon,
          {String? badge, Color? iconColor}) =>
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                    color: _cs.primaryContainer,
                    borderRadius: BorderRadius.circular(10)),
                child: EduFlowIcon(icon,
                    size: 18, color: iconColor ?? _cs.onPrimaryContainer)),
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13.5)),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(subtitle,
                        style: TextStyle(
                            color: _cs.onSurfaceVariant, fontSize: 12))
                  ],
                  if (badge != null && badge.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    EduFlowStatusBadge(label: badge)
                  ],
                ])),
          ]));
  Widget _records(List<Widget> children) => EduFlowCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0)
            Divider(
                height: 1, color: _cs.outlineVariant.withValues(alpha: .65)),
          children[i]
        ]
      ]));
  String _joined(Iterable<dynamic> values) => values
      .where((v) => v != null && v.toString().trim().isNotEmpty)
      .join(' · ');

  Widget _buildProfileTab(bool isDark) {
    final t = _map(_data?['teacher']);
    final att = _map(_data?['attendance']);
    final name = _value(t['full_name'] ?? widget.title);
    final initials = name
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p.characters.first.toUpperCase())
        .join();
    final role = _joined([t['designation'], t['department_name']]);
    String count(String key) =>
        _data?[key] is List ? _value((_data![key] as List).length) : '—';
    return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
            key: const PageStorageKey('faculty-profile'),
            padding: const EdgeInsets.all(16),
            children: [
              EduFlowCard(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    Center(
                        child: CircleAvatar(
                            key: const ValueKey('faculty-avatar'),
                            radius: 44,
                            backgroundColor: _cs.primaryContainer,
                            foregroundColor: _cs.onPrimaryContainer,
                            child: Text(initials,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 30)))),
                    const SizedBox(height: 12),
                    Text(name,
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    if (role.isNotEmpty)
                      Text(role,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: _cs.onSurfaceVariant)),
                    if (t['is_active'] is bool) ...[
                      const SizedBox(height: 10),
                      Center(
                          child: EduFlowStatusBadge(
                              label: t['is_active'] == true
                                  ? 'ACTIVE'
                                  : 'INACTIVE'))
                    ],
                    const SizedBox(height: 14),
                    Divider(height: 1, color: _cs.outlineVariant),
                    const SizedBox(height: 12),
                    _heading('Faculty identity', Icons.badge_outlined),
                    _kv('Employee code', _value(t['employee_code']),
                        glyph: 'Tag01'),
                  ])),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, c) {
                final columns = c.maxWidth >= 630
                    ? 4
                    : MediaQuery.textScalerOf(context).scale(14) > 23
                        ? 1
                        : 2;
                final cell = (c.maxWidth - (columns - 1) * 8) / columns;
                return Wrap(spacing: 8, runSpacing: 8, children: [
                  _metric('Classes', count('assigned_classes'),
                      Icons.school_outlined, cell),
                  _metric('Subjects', count('assigned_subjects'),
                      Icons.menu_book_outlined, cell),
                  _metric('Weekly Periods', count('timetable'),
                      Icons.schedule_outlined, cell),
                  _metric('Attendance Days', _value(att['present']),
                      Icons.fact_check_outlined, cell),
                ]);
              }),
              const SizedBox(height: 12),
              _section('Professional details', Icons.work_outline_rounded, [
                _kv('Department', _value(t['department_name']),
                    glyph: 'Building01'),
                _kv('Designation', _value(t['designation']), glyph: 'Work'),
                _kv('Qualification', _value(t['qualification']),
                    glyph: 'Certificate01'),
                _kv('Specialization', _value(t['specialization']),
                    glyph: 'BookOpen01'),
                _kv('Employment Type', _value(t['employment_type']),
                    glyph: 'Contact01'),
                _kv('Joining Date', _value(t['joining_date']),
                    glyph: 'CalendarCheck01'),
                _kv('Shift', _value(t['shift_name']), glyph: 'TimeSchedule'),
                _kv('Max Weekly Hours', _value(t['max_weekly_hours']),
                    glyph: 'Clock01'),
                _kv(
                    'Status',
                    t['is_active'] is bool
                        ? (t['is_active'] == true ? 'ACTIVE' : 'INACTIVE')
                        : '—',
                    glyph: 'Shield02'),
              ]),
              const SizedBox(height: 12),
              _section('Contact information', Icons.contact_mail_outlined, [
                _kv('Email', _value(t['email']), glyph: 'FacultyEmail'),
                _kv('Phone', _value(t['phone']), glyph: 'FacultyPhone'),
              ]),
            ]));
  }

  Widget _buildClassesSubjectsTab(bool isDark) {
    final classes = _items(_data?['assigned_classes']);
    final subjects = _items(_data?['assigned_subjects']);
    return ListView(padding: const EdgeInsets.all(16), children: [
      _heading('Assigned Classes (Class Teacher)', Icons.school_outlined),
      classes.isEmpty
          ? _empty('exams', 'Not assigned as class teacher.',
              'Class teacher assignments will appear here.')
          : _records([
              for (final c in classes)
                _record(_joined([c['name'], c['section']]),
                    'Capacity: ${_value(c['capacity'])}', Icons.groups_outlined)
            ]),
      const SizedBox(height: 16),
      _heading('Assigned Subjects', Icons.menu_book_outlined),
      subjects.isEmpty
          ? _empty('exams', 'No subjects assigned yet.',
              'Mapped subjects and classes will appear here.')
          : _records([
              for (final s in subjects)
                _record(
                    _value(s['name']),
                    _joined([
                      s['code'] != null ? 'Code: ${s['code']}' : null,
                      s['class_name'] != null
                          ? 'Class: ${s['class_name']}'
                          : null,
                      s['credits'] != null ? '${s['credits']} credits' : null
                    ]),
                    Icons.menu_book_outlined)
            ]),
    ]);
  }

  Widget _buildTimetableTab(bool isDark) {
    final timetable = _items(_data?['timetable']);
    return ListView(padding: const EdgeInsets.all(16), children: [
      _heading('Weekly timetable', Icons.calendar_month_outlined),
      if (timetable.isEmpty)
        _empty('attendance', 'No timetable lectures assigned yet.',
            'Scheduled lectures and room details will appear here.')
      else
        FacultyWeeklyTimetable(slots: timetable),
    ]);
  }

  // Date grouping is derived from each actual loaded record, never simulated.
  String _year(dynamic date) {
    final match =
        RegExp(r'^(\d{4})(?:[-/]|$)').firstMatch(date?.toString() ?? '');
    return match?.group(1) ??
        RegExp(r'\b(?:19|20)\d{2}\b')
            .firstMatch(date?.toString() ?? '')
            ?.group(0) ??
        'Date unavailable';
  }

  List<Widget> _dated(List<Map<String, dynamic>> items, String dateKey,
      Widget Function(Map<String, dynamic>) render) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final item in items) {
      grouped.putIfAbsent(_year(item[dateKey]), () => []).add(item);
    }
    final years = grouped.keys.toList()
      ..sort((a, b) {
        if (a == 'Date unavailable') return 1;
        if (b == 'Date unavailable') return -1;
        return b.compareTo(a);
      });
    final result = <Widget>[];
    for (final year in years) {
      result.add(Padding(
          padding: const EdgeInsets.fromLTRB(2, 5, 2, 7),
          child: Text(year,
              style: TextStyle(
                  color: _cs.onSurfaceVariant, fontWeight: FontWeight.w800))));
      final records = grouped[year]!
        ..sort((a, b) => _value(b[dateKey]).compareTo(_value(a[dateKey])));
      // A long, two-year attendance history stays lazy at card boundaries.
      for (var start = 0; start < records.length; start += 30) {
        result.add(_records(records.skip(start).take(30).map(render).toList()));
        result.add(const SizedBox(height: 10));
      }
    }
    return result;
  }

  Widget _buildAttendanceLeavesTab(bool isDark) {
    final att = _map(_data?['attendance']);
    final logs = _items(att['logs']);
    final leaves = _items(_data?['leaves']);
    return ListView(padding: const EdgeInsets.all(16), children: [
      _section('Staff Attendance Summary', Icons.fact_check_outlined, [
        _kv('Present', _value(att['present']), glyph: 'CheckmarkCircle01'),
        _kv('Absent', _value(att['absent']), glyph: 'CancelCircle'),
        _kv('Late / Half Day',
            '${_value(att['late'])} / ${_value(att['half_day'])}',
            glyph: 'Clock02'),
        _kv('Leave / On Duty',
            '${_value(att['leave'])} / ${_value(att['on_duty'])}',
            glyph: 'CalendarBlock01'),
        _kv('Total Logged Hours',
            att['total_hours'] == null ? '—' : '${att['total_hours']} hrs',
            glyph: 'ClipboardClock'),
      ]),
      const SizedBox(height: 16),
      _heading('Monthly attendance', Icons.calendar_month_outlined),
      AttendanceMonthCalendar(records: logs, approvedLeaves: leaves),
      const SizedBox(height: 16),
      _heading('Recent Attendance Logs', Icons.history_rounded),
      if (logs.isEmpty)
        _empty('attendance', 'No attendance records yet.',
            'Recorded attendance dates and statuses will appear here.')
      else
        ..._dated(
            logs,
            'date',
            (row) => _record(
                _value(row['date']), '', Icons.event_available_outlined,
                badge: row['status']?.toString().toUpperCase())),
      const SizedBox(height: 16),
      _heading('Leave Applications', Icons.event_busy_outlined),
      if (leaves.isEmpty)
        _empty('missed', 'No leave applications.',
            'Recorded leave requests and their status will appear here.')
      else
        ..._dated(
            leaves,
            'start_date',
            (lv) => _record(
                _value(lv['leave_type']),
                _joined([
                  '${_value(lv['start_date'])} to ${_value(lv['end_date'])}',
                  lv['reason']
                ]),
                Icons.event_busy_outlined,
                badge: lv['status']?.toString().toUpperCase())),
    ]);
  }

  Widget _buildPayrollActivityTab(bool isDark) {
    final payslips = _items(_data?['payslips']);
    final assignments = _items(_data?['assignments']);
    final activity = _items(_data?['activity']);
    return ListView(padding: const EdgeInsets.all(16), children: [
      _heading('Payslips', Icons.receipt_long_outlined),
      if (payslips.isEmpty)
        _empty('exams', 'No payslips available.',
            'Loaded payroll documents will appear here.')
      else
        ..._dated(
            payslips,
            'month',
            (ps) => _record(
                'Month: ${_value(ps['month'])}',
                'Gross: ${_money(ps['gross_salary'])} · Net: ${_money(ps['net_salary'])}',
                Icons.receipt_long_outlined,
                badge: ps['status']?.toString().toUpperCase())),
      const SizedBox(height: 16),
      _heading('Assignments Created', Icons.assignment_outlined),
      assignments.isEmpty
          ? _empty('exams', 'No assignments created yet.',
              'Faculty-created assignments will appear here.')
          : _records([
              for (final a in assignments)
                _record(
                    _value(a['title']),
                    _joined([a['class_name'], a['subject_name']]),
                    Icons.assignment_outlined)
            ]),
      const SizedBox(height: 16),
      _heading('Recent Activity', Icons.history_rounded),
      if (activity.isEmpty)
        _empty('activity', 'No activity logs yet.',
            'Recorded faculty changes will appear here.')
      else
        ..._dated(
            activity,
            'created_at',
            (ac) => _record(_value(ac['action']), _value(ac['created_at']),
                Icons.history_rounded)),
    ]);
  }
}
