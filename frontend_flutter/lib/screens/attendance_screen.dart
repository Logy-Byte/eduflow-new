import '../widgets/eduflow_spring_switch.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_date_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../state/auth_provider.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/app_shell.dart';
import '../widgets/eduflow_edit_guard.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_illustrations.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/record_feedback_motion.dart';
import '../widgets/eduflow_paginator.dart';
import 'student_detail_screen.dart';

String _day(DateTime date) => DateFormat('yyyy-MM-dd').format(date);
String _className(Map c) => [
      c['name'] ?? 'Class',
      if ('${c['section'] ?? ''}'.trim().isNotEmpty) c['section']
    ].join(' - ');
Future<T?> _pushAttendance<T>(BuildContext context, Widget page) {
  final reduced = MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);
  final sign = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
  return Navigator.of(context).push(PageRouteBuilder<T>(
      transitionDuration:
          reduced ? Duration.zero : const Duration(milliseconds: 250),
      reverseTransitionDuration:
          reduced ? Duration.zero : const Duration(milliseconds: 210),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, a, __, child) => reduced
          ? child
          : SlideTransition(
              position: Tween(begin: Offset(sign, 0), end: Offset.zero)
                  .chain(CurveTween(curve: Curves.easeInOutCubic))
                  .animate(a),
              child: child)));
}

Future<DateTime?> _pickDate(BuildContext context, DateTime initial) {
  final first = DateTime(2024), last = DateTime(2030, 12, 31);
  return showEduFlowDatePicker(
      context: context,
      initialDate: initial.isBefore(first)
          ? first
          : initial.isAfter(last)
              ? last
              : initial,
      firstDate: first,
      lastDate: last);
}

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});
  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  List<dynamic> _classes = [], _leaves = [];
  DateTime _date = DateTime.now();
  bool _periodMode = false, _loading = true;
  String? _error;
  bool _signIn = false;
  String _query = '';
  final Set<int> _acting = {};
  bool get _canApply =>
      context.read<AuthProvider>().hasPermission('leaves.apply');
  bool get _canApprove {
    final a = context.read<AuthProvider>();
    return a.hasPermission('leaves.approve_student') ||
        a.hasPermission('leaves.manage');
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
      _signIn = false;
    });
    try {
      final values = await Future.wait<dynamic>([
        ApiService().get('/classes'),
        ApiService().get('/leaves/requests').catchError((_) => const []),
        ApiService().get('/institution-settings').catchError((_) => null)
      ]);
      if (!mounted) return;
      setState(() {
        _classes = values[0] is List ? values[0] : [];
        _leaves = values[1] is List
            ? (values[1] as List)
                .where((l) => l is Map && l['applicant_type'] == 'student')
                .toList()
            : [];
        if (values[2] is Map)
          _periodMode = (values[2]['attendance_mode'] ?? 'daily') == 'period';
        _loading = false;
      });
    } catch (e) {
      if (mounted)
        setState(() {
          _error = friendlyError(e);
          _signIn = e is ApiException && e.statusCode == 401;
          _loading = false;
        });
    }
  }

  Future<void> _openClass(Map c) async {
    final id = HierarchyAdapter.asInt(c['id']);
    if (id == null) return;
    await _pushAttendance(
        context,
        _ClassAttendancePage(
            classId: id,
            title: _className(c),
            date: _date,
            periodMode: _periodMode,
            classes: _classes));
  }

  Future<void> _applyLeave() async {
    if (!_canApply) return;
    final result = await showEduFlowPage<bool>(
        context: context, builder: (_) => const _StudentLeavePage());
    if (result == true && mounted) {
      EduFlowToast.showSuccess(
          context, 'Student leave submitted for approval.');
      await _load();
    }
  }

  Future<void> _actLeave(int id, String action) async {
    if (!_canApprove || !_acting.add(id)) return;
    setState(() {});
    try {
      await ApiService().post('/leaves/requests/$id/action', {
        'action': action,
        'remarks': 'Updated via Student Attendance & Leaves'
      });
      if (mounted) {
        EduFlowToast.showSuccess(context, 'Student leave $action processed.');
        await _load();
      }
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _acting.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final classes = _classes
        .whereType<Map>()
        .where((c) => _className(c).toLowerCase().contains(_query));
    return Scaffold(
        body: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                    16, 14, 16, AppShell.floatingBarPadding(context, 18)),
                children: [
                  Row(children: [
                    Expanded(
                        child: RoundedExpandableSearch(
                            hintText: 'Search classes…',
                            initiallyExpanded: true,
                            onChanged: (q) => setState(
                                () => _query = q.trim().toLowerCase()))),
                    const SizedBox(width: 8),
                    SizedBox(
                        width: 48,
                        height: 48,
                        child: IconButton.filledTonal(
                            tooltip: 'Choose attendance date',
                            onPressed: () async {
                              final picked = await _pickDate(context, _date);
                              if (picked != null && mounted)
                                setState(() => _date = picked);
                            },
                            icon: const EduFlowIcon(
                                Icons.calendar_month_outlined)))
                  ]),
                  const SizedBox(height: 8),
                  _DateLine(
                      date: _date,
                      onPrevious: () => setState(() =>
                          _date = _date.subtract(const Duration(days: 1))),
                      onNext: () => setState(
                          () => _date = _date.add(const Duration(days: 1)))),
                  const SizedBox(height: 12),
                  if (_loading) const LinearProgressIndicator(minHeight: 2),
                  if (_error != null)
                    ApiErrorNotice(
                        message: _error!,
                        onRetry: _load,
                        requiresSignIn: _signIn),
                  Text('Class-wise attendance',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  if (!_loading && classes.isEmpty)
                    const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Center(child: Text('No classes available.'))),
                  for (final c in classes)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: EduFlowCard(
                            onTap: () => _openClass(c),
                            padding: const EdgeInsets.all(12),
                            child: Row(children: [
                              CircleAvatar(
                                  backgroundColor: cs.primaryContainer,
                                  child: EduFlowIcon(Icons.school_outlined,
                                      color: cs.onPrimaryContainer)),
                              const SizedBox(width: 12),
                              Expanded(
                                  child: Text(_className(c),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                              fontWeight: FontWeight.w700))),
                              EduFlowIcon(Icons.chevron_right_rounded,
                                  color: cs.onSurfaceVariant)
                            ]))),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Student leave requests',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      if (_canApply)
                        TextButton(
                            onPressed: _applyLeave,
                            child: const Text('Apply Leave'))
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (!_loading && _leaves.isEmpty)
                    const EduFlowCard(
                        child: Text('No student leave requests yet.')),
                  for (final raw in _leaves.whereType<Map>()) _leaveCard(raw),
                ])));
  }

  Widget _leaveCard(Map lv) {
    final status = (lv['status'] ?? 'pending').toString(),
        id = HierarchyAdapter.asInt(lv['id']);
    final canAct = id != null &&
        (status == 'pending' || status == 'in_review') &&
        _canApprove;
    final cs = Theme.of(context).colorScheme;
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: EduFlowCard(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 6, children: [
            Text(
                '${lv['applicant_name'] ?? 'Student'} · ${lv['leave_type'] ?? ''}',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
            EduFlowStatusBadge(label: status.toUpperCase())
          ]),
          const SizedBox(height: 6),
          Text(
              '${lv['start_date']} to ${lv['end_date']} (${lv['total_days']}d · Step ${lv['current_step']}/${lv['required_steps']}) — ${lv['reason']}',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant)),
          if (canAct)
            Wrap(spacing: 6, children: [
              if ((lv['required_steps'] ?? 1) == 2 &&
                  (lv['current_step'] ?? 1) == 1)
                TextButton.icon(
                    onPressed: _acting.contains(id)
                        ? null
                        : () => _actLeave(id, 'forward'),
                    icon: const EduFlowIcon(Icons.forward_rounded, size: 16),
                    label: const Text('Forward')),
              TextButton.icon(
                  onPressed: _acting.contains(id)
                      ? null
                      : () => _actLeave(id, 'approve'),
                  icon: const EduFlowIcon(Icons.check_rounded, size: 16),
                  label: const Text('Approve')),
              TextButton.icon(
                  onPressed: _acting.contains(id)
                      ? null
                      : () => _actLeave(id, 'reject'),
                  icon: const EduFlowIcon(Icons.close_rounded, size: 16),
                  label: const Text('Reject'))
            ])
        ])));
  }
}

class _DateLine extends StatelessWidget {
  final DateTime date;
  final VoidCallback? onPrevious, onNext;
  const _DateLine({required this.date, this.onPrevious, this.onNext});
  @override
  Widget build(BuildContext context) => Row(children: [
        IconButton(
            tooltip: 'Previous date',
            onPressed: onPrevious,
            icon: const EduFlowIcon(Icons.chevron_left_rounded)),
        Expanded(
            child: Text(DateFormat('EEE, MMM d, yyyy').format(date),
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700))),
        IconButton(
            tooltip: 'Next date',
            onPressed: onNext,
            icon: const EduFlowIcon(Icons.chevron_right_rounded))
      ]);
}

class _ClassAttendancePage extends StatefulWidget {
  final int classId;
  final String title;
  final DateTime date;
  final bool periodMode;
  final List<dynamic> classes;
  const _ClassAttendancePage(
      {required this.classId,
      required this.title,
      required this.date,
      required this.periodMode,
      required this.classes});
  @override
  State<_ClassAttendancePage> createState() => _ClassAttendancePageState();
}

class _ClassAttendancePageState extends State<_ClassAttendancePage> {
  late DateTime _date;
  int _period = 1;
  bool _loading = true, _saving = false, _notifying = false, _notify = true;
  String? _error;
  bool _signIn = false;
  String _query = '';
  List<dynamic> _students = [];
  // The periods this class actually has today, from the timetable.
  List<Map<String, dynamic>> _periods = [];
  bool _timetableExists = false;
  Map<int, String> _recorded = {}, _draft = {}, _baseline = {};
  bool _baselineNotify = true;
  int _revision = 0;
  int _page = 0, _pageSize = 20;
  int _request = 0;
  bool get _canMark =>
      context.read<AuthProvider>().hasPermission('attendance.mark');
  bool get _dirty =>
      !mapEquals(_draft, _baseline) || _notify != _baselineNotify;
  @override
  void initState() {
    super.initState();
    _date = widget.date;
    _load();
  }

  /// Reads the class's own timetable for the day, so a period that does not
  /// exist cannot be marked.
  Future<void> _loadPeriods() async {
    if (!widget.periodMode) return;
    try {
      final res = await ApiService().get('/attendance/periods', queryParams: {
        'class_id': widget.classId,
        'date': _day(_date),
      });
      if (!mounted) return;
      final periods = res is Map && res['periods'] is List
          ? (res['periods'] as List)
              .map((e) => e as Map<String, dynamic>)
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _periods = periods;
        _timetableExists = res is Map && res['timetable_exists'] == true;
        // Sit on the first period the timetable actually has.
        if (periods.isNotEmpty &&
            !periods.any((p) => p['period_number'] == _period)) {
          _period = periods.first['period_number'] as int;
        }
      });
    } catch (_) {
      // The sheet still works without the timetable; the dropdown falls back.
    }
  }

  Future<void> _load() async {
    final request = ++_request, date = _date, period = _period;
    _loadPeriods();
    setState(() {
      _loading = true;
      _error = null;
      _signIn = false;
    });
    try {
      final results = await Future.wait<dynamic>([
        ApiService()
            .get('/students', queryParams: {'class_id': widget.classId}),
        ApiService().get('/attendance/class', queryParams: {
          'class_id': widget.classId,
          'att_date': _day(date),
          if (widget.periodMode) 'period': period
        })
      ]);
      if (!mounted || request != _request) return;
      final students = results[0] is List ? results[0] as List : [];
      final recorded = <int, String>{};
      for (final r in (results[1] is List ? results[1] as List : const [])
          .whereType<Map>()) {
        final id = HierarchyAdapter.asInt(r['student_id']);
        final status = r['status']?.toString();
        if (id != null && status != null && status.isNotEmpty)
          recorded[id] = status;
      }
      final draft = <int, String>{
        if (_canMark)
          for (final s in students.whereType<Map>())
            if (HierarchyAdapter.asInt(s['id']) case final id?) id: 'present',
        ...recorded
      };
      setState(() {
        _students = students;
        _recorded = recorded;
        _draft = draft;
        _baseline = Map.of(draft);
        _baselineNotify = _notify;
        _loading = false;
      });
    } catch (e) {
      if (mounted && request == _request)
        setState(() {
          _error = friendlyError(e);
          _signIn = e is ApiException && e.statusCode == 401;
          _loading = false;
        });
    }
  }

  Future<bool> _discardForChange() async {
    if (_saving) return false;
    if (!_dirty) return true;
    return await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('Unsaved changes'),
                    content: const Text(
                        'Discard this attendance sheet before changing the date or period?'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Keep editing')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Discard changes'))
                    ])) ==
        true;
  }

  Future<void> _changeDate(DateTime value) async {
    if (DateUtils.isSameDay(value, _date) ||
        !await _discardForChange() ||
        !mounted) return;
    setState(() {
      _date = value;
      _draft = {};
      _baseline = {};
      _recorded = {};
      _notify = true;
      _baselineNotify = true;
    });
    await _load();
  }

  Future<void> _changePeriod(int? value) async {
    if (value == null ||
        value == _period ||
        !await _discardForChange() ||
        !mounted) return;
    setState(() {
      _period = value;
      _draft = {};
      _baseline = {};
      _recorded = {};
      _notify = true;
      _baselineNotify = true;
    });
    await _load();
  }

  Future<void> _save() async {
    if (_saving || _loading || _draft.isEmpty || !_canMark) return;
    setState(() => _saving = true);
    final snapshot = Map<int, String>.of(_draft);
    try {
      await ApiService().post('/attendance/batch', {
        'class_id': widget.classId,
        'date': _day(_date),
        if (widget.periodMode) 'period': _period,
        'attendances': [
          for (final e in snapshot.entries)
            {'student_id': e.key, 'status': e.value}
        ]
      }, {
        'notify_absent': _notify
      });
      if (!mounted) return;
      setState(() {
        _recorded = Map.of(snapshot);
        _baseline = Map.of(snapshot);
        _baselineNotify = _notify;
        _saving = false;
        _revision++;
      });
      EduFlowToast.showSuccess(context, 'Attendance recorded successfully!');
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        EduFlowToast.showError(context, friendlyError(e));
      }
    }
  }

  Future<void> _notifyNow() async {
    if (_notifying || _saving || !_canMark) return;
    setState(() => _notifying = true);
    try {
      final result = await ApiService().post('/attendance/notify-absentees', {
        'att_date': _day(_date),
        'class_id': widget.classId,
        'channels': ['call', 'sms', 'whatsapp', 'email']
      });
      if (mounted)
        EduFlowToast.showSuccess(context,
            'Absentee notifications sent for ${result is Map ? result['notified_students'] ?? 0 : 0} student(s).');
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _notifying = false);
    }
  }

  void _openStudent(Map s) {
    final id = HierarchyAdapter.asInt(s['id']);
    if (id == null) return;
    _pushAttendance(
        context,
        StudentDetailScreen(
            studentId: id,
            title: (s['full_name'] ?? 'Student').toString(),
            classes: widget.classes,
            canManage:
                context.read<AuthProvider>().hasPermission('students.manage'),
            initialTab: 2));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final canMark =
        context.watch<AuthProvider>().hasPermission('attendance.mark');
    final records = _recorded.values;
    final present = records.where((v) => v == 'present').length,
        absent = records.where((v) => v == 'absent').length,
        late = records.where((v) => v == 'late').length;
    final rate =
        records.isEmpty ? null : (present + late * .5) / records.length * 100;
    final visible = _students
        .whereType<Map>()
        .where((s) => [s['full_name'], s['roll_number']]
            .join(' ')
            .toLowerCase()
            .contains(_query))
        .toList();
    final lastPage = visible.isEmpty ? 0 : (visible.length - 1) ~/ _pageSize;
    final currentPage = _page.clamp(0, lastPage);
    final shown = visible.skip(currentPage * _pageSize).take(_pageSize);
    return EduFlowDirtyGuard(
        dirty: _dirty,
        saving: _saving,
        child: Scaffold(
            appBar: AppBar(
                title: Text(widget.title), leading: const EduFlowBackButton()),
            bottomNavigationBar: canMark
                ? SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: FilledButton(
                          onPressed: _saving ||
                                  _loading ||
                                  _error != null ||
                                  _draft.isEmpty
                              ? null
                              : _save,
                          child: Text(_saving ? 'Saving…' : 'Save Sheet')),
                    ),
                  )
                : null,
            body: SafeArea(
                top: false,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  Row(children: [
                    Expanded(
                        child: RoundedExpandableSearch(
                            hintText: 'Search roll sheet…',
                            initiallyExpanded: true,
                            onChanged: (q) => setState(() {
                                  _query = q.trim().toLowerCase();
                                  _page = 0;
                                }))),
                    const SizedBox(width: 8),
                    SizedBox(
                        width: 48,
                        height: 48,
                        child: IconButton.filledTonal(
                            tooltip: 'Choose attendance date',
                            onPressed: _saving
                                ? null
                                : () async {
                                    final picked =
                                        await _pickDate(context, _date);
                                    if (picked != null && mounted)
                                      await _changeDate(picked);
                                  },
                            icon: const EduFlowIcon(
                                Icons.calendar_month_outlined)))
                  ]),
                  _DateLine(
                      date: _date,
                      onPrevious: _saving
                          ? null
                          : () => _changeDate(
                              _date.subtract(const Duration(days: 1))),
                      onNext: _saving
                          ? null
                          : () =>
                              _changeDate(_date.add(const Duration(days: 1)))),
                  if (widget.periodMode)
                    DropdownButtonFormField<int>(
                        value: _period,
                        isExpanded: true,
                        decoration: InputDecoration(
                            labelText: 'Period',
                            helperText: _timetableExists
                                ? 'From the timetable'
                                : 'No timetable for this day, so periods are unlabelled'),
                        items: [
                          if (_periods.isEmpty)
                            for (var p = 1; p <= 8; p++)
                              DropdownMenuItem(
                                  value: p, child: Text('Period $p'))
                          else
                            for (final period in _periods)
                              DropdownMenuItem(
                                value: period['period_number'] as int,
                                child: Text([
                                  'Period ${period['period_number']}',
                                  if (period['start_time'] != null)
                                    '${period['start_time']}-${period['end_time']}',
                                  if (period['subject_name'] != null)
                                    period['subject_name'].toString(),
                                  if (period['complete'] == true)
                                    'marked'
                                  else if ((period['marked'] as int? ?? 0) > 0)
                                    'partly marked',
                                ].join(' · ')),
                              ),
                        ],
                        onChanged: _saving ? null : _changePeriod),
                  const SizedBox(height: 12),
                  if (_loading) const LinearProgressIndicator(minHeight: 2),
                  if (_error != null)
                    ApiErrorNotice(
                        message: _error!,
                        onRetry: _load,
                        requiresSignIn: _signIn),
                  if (!_loading && _error == null)
                    RecordFeedbackMotion(
                        key: const ValueKey('attendance-summary-feedback'),
                        shineRevision: _revision,
                        child: EduFlowCard(
                            child: Row(children: [
                          if (rate != null &&
                              MediaQuery.textScalerOf(context).scale(22) <= 29)
                            CircularAttendanceGauge(percentage: rate, size: 74)
                          else
                            const EduFlowIcon(Icons.calendar_today_outlined,
                                size: 36),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                if (rate != null &&
                                    MediaQuery.textScalerOf(context).scale(22) >
                                        29)
                                  Text('${rate.toStringAsFixed(0)}%',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge),
                                Text('Attendance Rate',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                            fontWeight: FontWeight.w700)),
                                Text(
                                    rate == null
                                        ? 'No saved records for this date'
                                        : '$present present · $absent absent · $late late',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: cs.onSurfaceVariant))
                              ]))
                        ]))),
                  const SizedBox(height: 14),
                  Text('Student roll sheet',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  if (canMark) ...[
                    if (_recorded.isEmpty && !_loading)
                      Text(
                          'Draft defaults to present. Verify each student before saving.',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant)),
                    EduFlowSpringSwitchTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Notify absent parents when saving'),
                        value: _notify,
                        onChanged: _saving
                            ? null
                            : (v) => setState(() => _notify = v)),
                    Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                            onPressed:
                                _saving || _notifying ? null : _notifyNow,
                            icon: const EduFlowIcon(Icons.call_outlined),
                            label: const Text('Notify absent parents now')))
                  ],
                  const SizedBox(height: 8),
                  if (!_loading && visible.isEmpty)
                    const Center(
                        child: Padding(
                            padding: EdgeInsets.all(20),
                            child: Text('No student records.'))),
                  for (final s in shown) _studentRow(s, canMark),
                  if (visible.isNotEmpty)
                    EduFlowPaginator(
                        totalItems: visible.length,
                        page: currentPage,
                        pageSize: _pageSize,
                        onPageChanged: (p) => setState(() => _page = p),
                        onPageSizeChanged: (size) => setState(() {
                              _pageSize = size;
                              _page = 0;
                            })),
                  const SizedBox(height: 20),
                ]))));
  }

  Widget _studentRow(Map s, bool mark) {
    final id = HierarchyAdapter.asInt(s['id']);
    final name = (s['full_name'] ?? 'Student').toString(),
        status = _draft[id] ?? 'unmarked';
    final cs = Theme.of(context).colorScheme;
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: EduFlowCard(
            onTap: id == null ? null : () => _openStudent(s),
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CircleAvatar(
                    backgroundColor: cs.primaryContainer,
                    child: Text(name.isEmpty ? 'S' : name[0],
                        style: TextStyle(color: cs.onPrimaryContainer))),
                const SizedBox(width: 10),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(name,
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      Text('Roll: ${s['roll_number'] ?? '—'}',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant))
                    ])),
                EduFlowIcon(Icons.chevron_right_rounded,
                    color: cs.onSurfaceVariant)
              ]),
              const SizedBox(height: 8),
              if (mark && id != null)
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final item in [
                    ('present', 'Present', Colors.green),
                    ('absent', 'Absent', Colors.red),
                    ('late', 'Late', Colors.orange)
                  ])
                    ChoiceChip(
                        label: Text(item.$2),
                        selected: status == item.$1,
                        selectedColor: item.$3.withValues(alpha: .20),
                        onSelected: _saving || _loading
                            ? null
                            : (_) => setState(() => _draft[id] = item.$1))
                ])
              else
                EduFlowStatusBadge(label: status.toUpperCase())
            ])));
  }
}

class _StudentLeavePage extends StatefulWidget {
  const _StudentLeavePage();
  @override
  State<_StudentLeavePage> createState() => _StudentLeavePageState();
}

class _StudentLeavePageState extends State<_StudentLeavePage> {
  late final TextEditingController _start, _end;
  final _reason = TextEditingController();
  late final String _today;
  String _type = 'ML';
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _today = _day(DateTime.now());
    _start = TextEditingController(text: _today);
    _end = TextEditingController(text: _today);
  }

  @override
  void dispose() {
    _start.dispose();
    _end.dispose();
    _reason.dispose();
    super.dispose();
  }

  bool get _dirty =>
      _type != 'ML' ||
      _start.text != _today ||
      _end.text != _today ||
      _reason.text.isNotEmpty;
  Future<void> _submit() async {
    if (_saving) return;
    final a = DateTime.tryParse(_start.text.trim()),
        b = DateTime.tryParse(_end.text.trim());
    if (a == null || b == null || b.isBefore(a)) {
      setState(() => _error = 'Choose a valid start and end date.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiService().post('/leaves/requests', {
        'leave_type': _type,
        'start_date': _day(a),
        'end_date': _day(b),
        'reason': _reason.text.trim().isEmpty
            ? 'Student leave request'
            : _reason.text.trim()
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted)
        setState(() {
          _saving = false;
          _error = friendlyError(e);
        });
    }
  }

  @override
  Widget build(BuildContext context) => EduFlowDirtyGuard(
      dirty: _dirty,
      saving: _saving,
      child: EduFlowFormSheet(
          title: 'Apply Student Leave',
          icon: Icons.event_available_rounded,
          error: _error,
          onClose: () => Navigator.of(context).maybePop(),
          body:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DropdownButtonFormField<String>(
                value: _type,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Leave Category'),
                items: const [
                  DropdownMenuItem(
                      value: 'ML', child: Text('Medical Leave (ML)')),
                  DropdownMenuItem(
                      value: 'CL', child: Text('Casual Leave (CL)')),
                  DropdownMenuItem(
                      value: 'EV', child: Text('Event / Sports (EV)'))
                ],
                onChanged:
                    _saving ? null : (v) => setState(() => _type = v ?? 'ML')),
            const SizedBox(height: 12),
            for (final entry in [
              (_start, 'Start date'),
              (_end, 'End date')
            ]) ...[
              TextField(
                  controller: entry.$1,
                  enabled: !_saving,
                  readOnly: true,
                  onTap: () async {
                    final picked = await _pickDate(context,
                        DateTime.tryParse(entry.$1.text) ?? DateTime.now());
                    if (picked != null && mounted)
                      setState(() => entry.$1.text = _day(picked));
                  },
                  decoration: InputDecoration(
                      labelText: entry.$2,
                      suffixIcon:
                          const EduFlowIcon(Icons.calendar_month_outlined))),
              const SizedBox(height: 12)
            ],
            TextField(
                controller: _reason,
                enabled: !_saving,
                maxLines: 3,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Reason'))
          ]),
          actions: [
            TextButton(
                onPressed:
                    _saving ? null : () => Navigator.of(context).maybePop(),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: _saving ? null : _submit,
                child: Text(_saving ? 'Submitting…' : 'Submit'))
          ]));
}
