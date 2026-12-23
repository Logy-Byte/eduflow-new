import 'package:eduflow_app/widgets/eduflow_icon.dart';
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
import '../widgets/rounded_expandable_search.dart';
import '../widgets/record_feedback_motion.dart';
import '../widgets/crud_dialogs.dart';
import 'student_detail_screen.dart';

class ClassDetailScreen extends StatefulWidget {
  final int classId;
  final String title;
  final Future<bool> Function(Map<String, dynamic>)? onEdit, onDelete;

  const ClassDetailScreen({
    super.key,
    required this.classId,
    required this.title,
    this.onEdit,
    this.onDelete,
  });

  @override
  State<ClassDetailScreen> createState() => _ClassDetailScreenState();
}

class _ClassDetailScreenState extends State<ClassDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _recordAction = false;
  int _recordRevision = 0;
  String? _error;
  String _studentQuery = '';
  final _studentSearch = TextEditingController();
  final Set<dynamic> _removing = {}, _pendingDelete = {};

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
    _studentSearch.dispose();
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

  Future<void> _addClassTimetableSlot({int day = 0, int period = 1}) async {
    final info = (_data?['class_info'] as Map?)?.cast<String, dynamic>() ?? {};
    final shiftId = HierarchyAdapter.asInt(info['shift_id']);
    try {
      final subjects = await ApiService().get('/subjects');
      final teachers = await ApiService().get('/teachers');
      if (!mounted) return;
      final forClass = (subjects is List ? subjects : [])
          .where(
              (s) => s['class_id'] == null || s['class_id'] == widget.classId)
          .toList();
      final data = await showTimetableSlotForm(
        context,
        subjects: forClass,
        teachers: teachers is List ? teachers : [],
        dayOfWeek: day,
        initialPeriod: period,
        fullPage: true,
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
    final id = slot['id'];
    if (id == null || _pendingDelete.contains(id)) return;
    final ok = await confirmDelete(context,
        title: 'Remove session?',
        message:
            'Remove ${slot['subject_name'] ?? 'this period'} from the timetable?');
    if (!ok || !mounted || !_pendingDelete.add(id)) return;
    try {
      await ApiService().delete('/timetable/${slot['id']}');
      if (!mounted) return;
      EduFlowToast.showSuccess(context, 'Period removed.');
      final delay = RecordFeedbackMotion.removalDelay(context);
      setState(() => _removing.add(id));
      await Future<void>.delayed(delay);
      if (!mounted) return;
      setState(() {
        final timetable = _data?['timetable'];
        if (timetable is List)
          timetable.removeWhere((r) => r is Map && r['id'] == id);
        _removing.remove(id);
      });
      await _load();
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    } finally {
      _pendingDelete.remove(id);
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

  Future<void> _recordMutation({required bool deleting}) async {
    final auth = context.read<AuthProvider>();
    final action = deleting ? widget.onDelete : widget.onEdit;
    if (_recordAction ||
        _loading ||
        action == null ||
        !auth.hasPermission('classes.manage')) return;
    final info = (_data?['class_info'] as Map?)?.cast<String, dynamic>() ?? {};
    if (info.isEmpty) return;
    setState(() => _recordAction = true);
    final success = await action({...info, 'id': widget.classId});
    if (!mounted) return;
    if (success && deleting) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _recordAction = false);
    if (success) {
      await _load();
      if (mounted) setState(() => _recordRevision++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final info = (_data?['class_info'] as Map?)?.cast<String, dynamic>() ?? {};
    final canManage =
        context.watch<AuthProvider>().hasPermission('classes.manage');
    final ready =
        !_recordAction && !_loading && _error == null && info.isNotEmpty;
    final label = info.isNotEmpty
        ? '${info['name'] ?? ''} - ${info['section'] ?? ''}'
        : widget.title;

    return Scaffold(
      appBar: AppBar(leading: EduFlowBackButton.maybe(context), 
        title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (canManage && widget.onEdit != null)
            IconButton(
                tooltip: 'Edit class record',
                icon: const EduFlowIcon(Icons.edit_outlined),
                onPressed:
                    ready ? () => _recordMutation(deleting: false) : null),
          if (canManage && widget.onDelete != null)
            IconButton(
                tooltip: 'Delete class record',
                icon: EduFlowIcon(Icons.delete_outline_rounded,
                    color: Theme.of(context).colorScheme.error),
                onPressed:
                    ready ? () => _recordMutation(deleting: true) : null),
          IconButton(
            onPressed: _recordAction ? null : _load,
            icon: const EduFlowIcon(Icons.refresh_rounded),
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
                const Color(0xFF2563D8),
                isDark,
              ),
              _kpiBox(
                'Attendance Rate',
                attRate == null ? '—' : '${att['rate_percent']}%',
                Icons.fact_check_rounded,
                attColor,
                isDark,
                valueColor: attColor,
              ),
              if (context.read<AuthProvider>().hasPermission('fees.view'))
                _kpiBox(
                  'Fee Collected',
                  fees['total_paid'] == null ? '—' : '₹${fees['total_paid']}',
                  Icons.payments_rounded,
                  const Color(0xFF0284C7),
                  isDark,
                ),
              if (context.read<AuthProvider>().hasPermission('fees.view'))
                _kpiBox(
                  'Fee Pending',
                  fees['pending_amount'] == null
                      ? '—'
                      : '₹${fees['pending_amount']}',
                  Icons.pending_actions_rounded,
                  const Color(0xFFF59E0B),
                  isDark,
                ),
            ],
          ),
          const SizedBox(height: 16),
          RecordFeedbackMotion(
              key: const ValueKey('class-detail-record'),
              shineRevision: _recordRevision,
              child: EduFlowCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Class Details',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14)),
                    const SizedBox(height: 10),
                    _kv('Academic Year', '${info['academic_year'] ?? '—'}',
                        isDark),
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
                    _kv(
                        'Subjects / Faculty',
                        '${subjects.length} subjects · ${teachers.length} faculty',
                        isDark),
                  ],
                ),
              )),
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
                            : const Color(0xFF2563D8).withValues(alpha: 0.14),
                        child: Text(
                          '#${idx + 1}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: idx == 0
                                ? const Color(0xFFD97706)
                                : const Color(0xFF2563D8),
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
    final allStudents = (_data?['students'] as List?) ?? [];
    final students = allStudents
        .whereType<Map>()
        .where((s) => [s['full_name'], s['roll_number'], s['admission_number']]
            .join(' ')
            .toLowerCase()
            .contains(_studentQuery))
        .toList();
    final canManage =
        context.read<AuthProvider>().hasPermission('students.manage');
    if (allStudents.isEmpty) {
      return const Center(
          child: Text('No students enrolled in this class yet.'));
    }
    return Column(children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: RoundedExpandableSearch(
              controller: _studentSearch,
              hintText: 'Search enrolled students…',
              initiallyExpanded: true,
              onChanged: (q) =>
                  setState(() => _studentQuery = q.trim().toLowerCase()))),
      Expanded(
          child: students.isEmpty
              ? const Center(child: Text('No matching students.'))
              : ListView.separated(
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
                                  ? ('${s['full_name']}')
                                      .substring(0, 1)
                                      .toUpperCase()
                                  : 'S',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${s['full_name'] ?? ''}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                Text(
                                  canOpen
                                      ? 'Roll: ${s['roll_number'] ?? '—'} · Adm: ${s['admission_number'] ?? '—'}'
                                      : 'Roll: ${s['roll_number'] ?? '—'}${s['shift_name'] != null ? ' · ${s['shift_name']}' : ''}',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: TierPalette.textSecondary(isDark)),
                                ),
                                if (canOpen &&
                                    (s['parent_name'] ?? '')
                                        .toString()
                                        .isNotEmpty)
                                  Text(
                                    'Parent: ${s['parent_name']} (${s['parent_phone'] ?? s['phone'] ?? '—'})',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color:
                                            TierPalette.textSecondary(isDark)),
                                  ),
                              ],
                            ),
                          ),
                          EduFlowStatusBadge(
                              label:
                                  '${s['status'] ?? 'active'}'.toUpperCase()),
                        ],
                      ),
                    );
                  },
                ))
    ]);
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
                  leading: const CircleAvatar(
                      child: EduFlowIcon(Icons.person_rounded)),
                  title: Text('${t['full_name'] ?? ''}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text([
                    if (roles.isNotEmpty) roles,
                    if (subs.isNotEmpty) 'Subjects: $subs',
                    if ((t['email'] ?? '').toString().isNotEmpty)
                      '${t['email']}',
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
          const EduFlowCard(
              child: Text('No subjects linked to this class yet.'))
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
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            'Code: ${sub['code'] ?? '—'} · Credits: ${sub['credits'] ?? 1}',
                            style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                        child: Text('${sub['teacher_name'] ?? 'Unassigned'}',
                            textAlign: TextAlign.end,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600))),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, constraints) {
          final title = const Text('Class Timetable (Table View)',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15));
          if (!context.read<AuthProvider>().hasPermission('timetable.manage')) {
            return title;
          }
          final actions = Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('class-repeat-day'),
                onPressed: _repeatDayTimetable,
                icon: const EduFlowIcon(Icons.copy_all_rounded, size: 16),
                label: const Text('Repeat Day'),
              ),
              FilledButton.icon(
                key: const ValueKey('class-add-period'),
                onPressed: () => _addClassTimetableSlot(day: 0),
                icon: const EduFlowIcon(Icons.add_rounded, size: 16),
                label: const Text('Add Period'),
              ),
            ],
          );
          // Both buttons need their natural touch target widths. The table
          // alone is horizontally scrollable; the heading and actions are not.
          if (constraints.maxWidth <
              MediaQuery.textScalerOf(context).scale(570)) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [title, const SizedBox(height: 10), actions]);
          }
          return Row(children: [
            Expanded(child: title),
            const SizedBox(width: 8),
            actions
          ]);
        }),
        const SizedBox(height: 5),
        const Text('Swipe horizontally to view all seven days.',
            style: TextStyle(fontSize: 12)),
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
                  _dayNames.length,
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
                  for (int d = 0; d < _dayNames.length; d++)
                    _buildTableCell(cellMap['$d:$p'], d, p, canManage, isDark),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTableCell(Map<String, dynamic>? slot, int day, int period,
      bool canManage, bool isDark) {
    if (slot == null) {
      return SizedBox(
        height: 74,
        child: Center(
          child: canManage
              ? IconButton(
                  tooltip: 'Add period $period on ${_dayNames[day]}',
                  icon: EduFlowIcon(Icons.add_circle_outline_rounded,
                      size: 18, color: TierPalette.textSecondary(isDark)),
                  onPressed: () =>
                      _addClassTimetableSlot(day: day, period: period),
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
    return RecordFeedbackMotion(
        key: ValueKey('class-detail-slot-${slot['id']}'),
        removing: _removing.contains(slot['id']),
        child: Container(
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
                      child: const EduFlowIcon(Icons.close_rounded,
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
        ));
  }

  Widget _buildExamsTab(bool isDark) {
    final exams = (_data?['exams'] as List?) ?? [];
    final toppers = (_data?['overall_toppers'] as List?) ?? [];
    if (exams.isEmpty && toppers.isEmpty) {
      return const Center(
          child: Text('No exams scheduled for this class yet.'));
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
                          color:
                              const Color(0xFFF59E0B).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const EduFlowIcon(Icons.emoji_events_rounded,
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
                            const SizedBox(width: 8),
                            Flexible(
                                child: Text(
                              sh != null
                                  ? 'Top: ${sh['student_name']} (${sh['marks_obtained']}/${sub['max_marks']})'
                                  : 'Not graded (${sub['graded_count']})',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: TierPalette.textSecondary(isDark)),
                            )),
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
                      attRate == null ? '—' : '${att['rate_percent']}%',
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
                        Expanded(
                            child: Text('${day['date']}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600))),
                        Flexible(
                            child: Text(
                                'P: ${day['present']} · A: ${day['absent']} · L: ${day['late']}',
                                textAlign: TextAlign.end)),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        if (context.read<AuthProvider>().hasPermission('fees.view')) ...[
          const SizedBox(height: 12),
          EduFlowCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Class Fee Summary',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 8),
                _kv('Invoices Issued', '${fees['invoice_count'] ?? '—'}',
                    isDark),
                _kv('Unpaid / Partial Invoices',
                    '${fees['unpaid_count'] ?? '—'}', isDark),
                _kv(
                    'Total Invoiced',
                    fees['total_invoiced'] == null
                        ? '—'
                        : '₹${fees['total_invoiced']}',
                    isDark),
                _kv(
                    'Total Collected',
                    fees['total_paid'] == null ? '—' : '₹${fees['total_paid']}',
                    isDark),
                _kv(
                    'Pending Balance',
                    fees['pending_amount'] == null
                        ? '—'
                        : '₹${fees['pending_amount']}',
                    isDark),
              ],
            ),
          ),
        ],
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
            EduFlowIcon(icon, color: color, size: 20),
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
    final glyph = switch (k) {
      'Academic Year' => 'Calendar03',
      'Campus' => 'School',
      'Shift' => 'TimeSchedule',
      'Room' => 'MeetingRoom',
      'Class Teacher' => 'Teaching',
      'Subjects / Faculty' => 'BookOpen01',
      'Total Records' => 'ListChecks',
      'Invoices Issued' => 'Invoice01',
      'Unpaid / Partial Invoices' => 'MoneyNotFound01',
      'Total Invoiced' => 'Receipt',
      'Total Collected' => 'Payment02',
      'Pending Balance' => 'Wallet01',
      _ => 'Info',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EduFlowGlyph(
              name: glyph, size: 20, color: TierPalette.textSecondary(isDark)),
          const SizedBox(width: 8),
          Expanded(
              flex: 4,
              child: Text(k,
                  style: TextStyle(
                      fontSize: 12.5,
                      color: TierPalette.textSecondary(isDark)))),
          const SizedBox(width: 10),
          Expanded(
              flex: 6,
              child: Text(v,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}
