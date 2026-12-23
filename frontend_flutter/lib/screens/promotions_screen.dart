import '../widgets/eduflow_spring_switch.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/academic_page.dart';
import '../widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/rounded_expandable_search.dart';

/// Promote a whole class after exams, promote one student, move a student to
/// any class, or roll a whole academic year over. Every move is written to the
/// promotion history, which never changes afterwards.
class PromotionsScreen extends StatefulWidget {
  const PromotionsScreen({super.key});

  @override
  State<PromotionsScreen> createState() => _PromotionsScreenState();
}

class _PromotionsScreenState extends State<PromotionsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 5, vsync: this);

  int _historyPage = 0, _historyPageSize = 20;
  bool _loading = true;
  String? _loadError;
  List<dynamic> _classes = [];
  List<dynamic> _students = [];
  List<dynamic> _exams = [];
  List<dynamic> _years = [];
  List<dynamic> _history = [];
  Map<String, dynamic> _summary = {};

  // Whole-class promotion
  int? _fromClassId;
  int? _toClassId;
  int? _classExamId;
  final TextEditingController _classReason = TextEditingController();
  Map<String, dynamic>? _preview;
  bool _previewLoading = false;

  // Single student promotion
  int? _singleStudentId;
  int? _singleTargetClassId;
  int? _singleExamId;
  final TextEditingController _singleReason = TextEditingController();

  // Move to any class
  int? _transferStudentId;
  int? _transferTargetClassId;
  final TextEditingController _transferReason = TextEditingController();

  // Academic year roll-over
  int? _fromYearId;
  int? _toYearId;
  bool _setCurrentYear = true;
  bool _planLoading = false;
  List<dynamic> _planRows = [];
  String? _planMessage;
  final Map<int, int?> _planTargets = {};
  final Map<int, String> _planActions = {};

  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _historySearchController.dispose();
    _tabs.dispose();
    _classReason.dispose();
    _singleReason.dispose();
    _transferReason.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait([
        ApiService().get('/classes'),
        ApiService().get('/students'),
        ApiService().get('/exams'),
        ApiService().get('/academic-years'),
        ApiService().get('/promotions', queryParams: {'limit': 100}),
        ApiService().get('/promotions/summary'),
      ]);
      if (!mounted) return;
      setState(() {
        _classes = (results[0] as List?) ?? [];
        _students = (results[1] as List?) ?? [];
        _exams = (results[2] as List?) ?? [];
        _years = (results[3] as List?) ?? [];
        _history = (results[4] as List?) ?? [];
        _summary = (results[5] as Map?)?.cast<String, dynamic>() ?? {};
        _loading = false;
      });
      if (_fromYearId == null && _years.isNotEmpty) {
        final current = _years.firstWhere(
          (y) => y['is_current'] == true,
          orElse: () => _years.first,
        );
        _fromYearId = current['id'] as int?;
      }
      if (_toYearId == null && _years.isNotEmpty) {
        _toYearId = _years.first['id'] as int?;
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = friendlyError(e);
      });
    }
  }

  String _classLabel(dynamic c) {
    final section = (c['section'] ?? '').toString();
    return section.isEmpty ? '${c['name']}' : '${c['name']} - $section';
  }

  String _studentLabel(dynamic s) {
    final cls = (s['class_name'] ?? 'No class').toString();
    final roll = (s['roll_number'] ?? '').toString();
    final suffix = roll.isEmpty ? '' : ' (Roll $roll)';
    return '${s['full_name']} · $cls$suffix';
  }

  List<dynamic> get _activeStudents => _students
      .where((s) => (s['status'] ?? 'active').toString() == 'active')
      .toList();

  void _toast(String message, {ToastType? type}) {
    if (!mounted) return;
    EduFlowToast.show(context, message, type: type);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (!mounted ||
        _busy ||
        !context.read<AuthProvider>().hasPermission('promotions.manage'))
      return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _toast(friendlyError(e), type: ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _previewClass() async {
    if (_fromClassId == null) {
      _toast('Pick the class to promote from', type: ToastType.warning);
      return;
    }
    final scope = (_fromClassId, _toClassId, _classExamId);
    setState(() {
      _previewLoading = true;
      _preview = null;
    });
    try {
      final res = await ApiService().post('/promotions/preview', {
        'from_class_id': _fromClassId,
        if (_toClassId != null) 'to_class_id': _toClassId,
        if (_classExamId != null) 'exam_id': _classExamId,
      });
      if (!mounted || scope != (_fromClassId, _toClassId, _classExamId)) return;
      setState(() => _preview = (res as Map?)?.cast<String, dynamic>());
    } catch (e) {
      _toast(friendlyError(e), type: ToastType.error);
    } finally {
      if (mounted) setState(() => _previewLoading = false);
    }
  }

  Future<void> _promoteClass() async {
    if (_fromClassId == null || _toClassId == null) {
      _toast('Pick both the source and the target class',
          type: ToastType.warning);
      return;
    }
    final count = (_preview?['student_count'] ?? 0) as int;
    final ok = await _confirm(
      'Promote the whole class?',
      'All $count active students move to the target class and a promotion record is written for each one.',
    );
    if (!ok) return;
    await _run(() async {
      final res = await ApiService().post('/promotions/class', {
        'from_class_id': _fromClassId,
        'to_class_id': _toClassId,
        if (_classExamId != null) 'exam_id': _classExamId,
        if (_classReason.text.trim().isNotEmpty)
          'reason': _classReason.text.trim(),
      });
      final moved = (res as Map?)?['promoted_count'] ?? 0;
      _toast('$moved students promoted', type: ToastType.success);
      if (!mounted) return;
      setState(() {
        _preview = null;
        _classReason.clear();
      });
      await _loadAll();
    });
  }

  Future<void> _promoteSingle() async {
    if (_singleStudentId == null || _singleTargetClassId == null) {
      _toast('Pick the student and the target class', type: ToastType.warning);
      return;
    }
    final ok = await _confirm('Promote this student?',
        'The move is recorded in their class history.');
    if (!ok) return;
    await _run(() async {
      await ApiService().post('/promotions/student/$_singleStudentId', {
        'to_class_id': _singleTargetClassId,
        if (_singleExamId != null) 'exam_id': _singleExamId,
        if (_singleReason.text.trim().isNotEmpty)
          'reason': _singleReason.text.trim(),
      });
      _toast('Student promoted', type: ToastType.success);
      if (!mounted) return;
      setState(() => _singleReason.clear());
      await _loadAll();
    });
  }

  Future<void> _transferStudent() async {
    if (_transferStudentId == null || _transferTargetClassId == null) {
      _toast('Pick the student and the target class', type: ToastType.warning);
      return;
    }
    if (_transferReason.text.trim().length < 3) {
      _toast('Write a short reason for the move', type: ToastType.warning);
      return;
    }
    final ok = await _confirm(
      'Move this student to another class?',
      'A transfer record with the reason is added to their history.',
    );
    if (!ok) return;
    await _run(() async {
      await ApiService().post('/promotions/transfer/$_transferStudentId', {
        'to_class_id': _transferTargetClassId,
        'reason': _transferReason.text.trim(),
      });
      _toast('Student moved', type: ToastType.success);
      if (!mounted) return;
      setState(() => _transferReason.clear());
      await _loadAll();
    });
  }

  Future<void> _buildPlan() async {
    if (_fromYearId == null || _toYearId == null) {
      _toast('Pick both academic years', type: ToastType.warning);
      return;
    }
    if (_fromYearId == _toYearId) {
      _toast('Pick two different academic years', type: ToastType.warning);
      return;
    }
    setState(() => _planLoading = true);
    try {
      final res = await ApiService().post('/promotions/rollover/plan', {
        'from_academic_year_id': _fromYearId,
        'to_academic_year_id': _toYearId,
      });
      if (!mounted) return;
      final rows = ((res as Map?)?['rows'] as List?) ?? [];
      final message = (res as Map?)?['message']?.toString();
      _planTargets.clear();
      _planActions.clear();
      for (final row in rows) {
        final id = row['from_class_id'] as int;
        _planTargets[id] = row['to_class_id'] as int?;
        _planActions[id] = (row['action'] ?? 'promote').toString();
      }
      setState(() {
        _planRows = rows;
        _planMessage = message;
      });
    } catch (e) {
      _toast(friendlyError(e), type: ToastType.error);
    } finally {
      if (mounted) setState(() => _planLoading = false);
    }
  }

  Future<void> _applyRollover() async {
    if (_planRows.isEmpty) {
      _toast('Build the plan first', type: ToastType.warning);
      return;
    }
    final ok = await _confirm(
      'Apply the year roll-over?',
      'Every mapped class is promoted, the last class graduates, and a record is written for each student.',
    );
    if (!ok) return;
    await _run(() async {
      final mappings = _planRows
          .map((row) => {
                'from_class_id': row['from_class_id'],
                'to_class_id': _planTargets[row['from_class_id'] as int],
                'action': _planActions[row['from_class_id'] as int] ?? 'skip',
              })
          .toList();
      final res = await ApiService().post('/promotions/rollover', {
        'from_academic_year_id': _fromYearId,
        'to_academic_year_id': _toYearId,
        'mappings': mappings,
        'set_current_year': _setCurrentYear,
      });
      final promoted = (res as Map?)?['promoted_count'] ?? 0;
      final graduated = (res as Map?)?['graduated_count'] ?? 0;
      _toast('$promoted promoted, $graduated graduated',
          type: ToastType.success);
      if (!mounted) return;
      setState(() => _planRows = []);
      await _loadAll();
    });
  }

  Future<bool> _confirm(String title, String body) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirm')),
        ],
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('promotions.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? _errorState()
              : Column(
                  children: [
                    _summaryBar(),
                    TabBar(
                      controller: _tabs,
                      isScrollable: true,
                      labelColor: Theme.of(context).colorScheme.primary,
                      tabs: const [
                        Tab(text: 'Whole class'),
                        Tab(text: 'One student'),
                        Tab(text: 'Move to any class'),
                        Tab(text: 'Year roll-over'),
                        Tab(text: 'History'),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        controller: _tabs,
                        children: [
                          _classPromotionTab(canManage),
                          _singlePromotionTab(canManage),
                          _transferTab(canManage),
                          _rolloverTab(canManage),
                          _historyTab(),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _errorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const EduFlowIcon(Icons.error_outline,
                size: 42, color: Colors.redAccent),
            const SizedBox(height: 12),
            Text(_loadError ?? 'Something went wrong',
                textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: _loadAll, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }

  Widget _summaryBar() {
    final total = _summary['total_promotions'] ?? 0;
    final byType = (_summary['by_type'] as Map?)?.cast<String, dynamic>() ?? {};
    Widget chip(String label, String value, Color color) {
      return Container(
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 3),
          Text(value,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
        ]),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Row(
        children: [
          chip('Total moves', '$total', Theme.of(context).colorScheme.primary),
          chip('Class runs', '${byType['class_promotion'] ?? 0}',
              AppConstants.accentEmerald),
          chip('Single', '${byType['single_promotion'] ?? 0}',
              AppConstants.accentAmber),
          chip('Transfers', '${byType['transfer'] ?? 0}',
              AppConstants.accentRose),
          chip('Roll-over', '${byType['rollover'] ?? 0}', Colors.blueGrey),
        ],
      ),
    );
  }

  Widget _sectionCard(
      {required String title,
      String? subtitle,
      required List<Widget> children}) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            ],
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _classDropdown({
    required String label,
    required int? value,
    required ValueChanged<int?> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: EduFlowSearchSelect<int>(
        value: value,
        isExpanded: true,
        decoration: InputDecoration(
            labelText: label, border: const OutlineInputBorder()),
        items: _classes
            .map((c) => DropdownMenuItem<int>(
                  value: c['id'] as int,
                  child: Text(_classLabel(c), overflow: TextOverflow.ellipsis),
                ))
            .toList(),
        onChanged: onChanged,
      ),
    );
  }

  Widget _studentDropdown({
    required String label,
    required int? value,
    required ValueChanged<int?> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: EduFlowSearchSelect<int>(
        value: value,
        isExpanded: true,
        decoration: InputDecoration(
            labelText: label, border: const OutlineInputBorder()),
        items: _activeStudents
            .map((s) => DropdownMenuItem<int>(
                  value: s['id'] as int,
                  child:
                      Text(_studentLabel(s), overflow: TextOverflow.ellipsis),
                ))
            .toList(),
        onChanged: onChanged,
      ),
    );
  }

  Widget _examDropdown({
    required int? value,
    required ValueChanged<int?> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: EduFlowSearchSelect<int>(
        value: value,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Exam (optional)',
          border: OutlineInputBorder(),
        ),
        items: _exams
            .map((e) => DropdownMenuItem<int>(
                  value: e['id'] as int,
                  child: Text('${e['name'] ?? e['title'] ?? 'Exam'}',
                      overflow: TextOverflow.ellipsis),
                ))
            .toList(),
        onChanged: onChanged,
      ),
    );
  }

  Widget _classPromotionTab(bool canManage) {
    final preview = _preview;
    return SingleChildScrollView(
      padding:
          EdgeInsets.only(bottom: AppShell.floatingBarPadding(context, 32)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionCard(
            title: 'Promote a whole class',
            subtitle:
                'Run this after the exams. Every active student moves together and each one gets a promotion record.',
            children: [
              _classDropdown(
                label: 'From class',
                value: _fromClassId,
                onChanged: (v) => setState(() {
                  _fromClassId = v;
                  _preview = null;
                }),
              ),
              _classDropdown(
                label: 'To class',
                value: _toClassId,
                onChanged: (v) => setState(() {
                  _toClassId = v;
                  _preview = null;
                }),
              ),
              _examDropdown(
                value: _classExamId,
                onChanged: (v) => setState(() {
                  _classExamId = v;
                  _preview = null;
                }),
              ),
              TextField(
                controller: _classReason,
                decoration: const InputDecoration(
                  labelText: 'Reason (optional)',
                  hintText: 'e.g. Promoted after Term 1 Final Exam',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: _previewLoading ? null : _previewClass,
                    icon: const EduFlowIcon(Icons.visibility_outlined),
                    label: Text(
                        _previewLoading ? 'Checking…' : 'Preview who moves'),
                  ),
                  FilledButton.icon(
                    onPressed: (!canManage || _busy || preview == null)
                        ? null
                        : _promoteClass,
                    icon: const EduFlowIcon(Icons.arrow_upward_rounded),
                    label: Text(preview == null
                        ? 'Promote class'
                        : 'Promote ${preview['student_count']} students'),
                  ),
                ],
              ),
              if (!canManage)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                      'You can preview, but promoting needs the promotions permission.',
                      style: TextStyle(fontSize: 12, color: Colors.orange)),
                ),
            ],
          ),
          if (preview != null) _previewCard(preview),
        ],
      ),
    );
  }

  Widget _previewCard(Map<String, dynamic> preview) {
    final students = (preview['students'] as List?) ?? [];
    final skipped = (preview['skipped'] as List?) ?? [];
    final warning = preview['seat_warning'];
    final fromName = (preview['from_class'] as Map?)?['name'] ?? 'the class';
    return _sectionCard(
      title: 'Preview',
      subtitle: '${preview['student_count']} students in $fromName will move.',
      children: [
        if (warning != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppConstants.accentAmber.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text('$warning', style: const TextStyle(fontSize: 12)),
          ),
        if (students.isEmpty) const Text('No active students in this class.'),
        ...students.map((s) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const EduFlowIcon(Icons.person_outline, size: 20),
              title: Text('${s['full_name']}'),
              subtitle: Text(
                  'Roll ${s['roll_number'] ?? '-'} · ${s['admission_number'] ?? '-'}'),
            )),
        if (skipped.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Skipped (${skipped.length})',
              style:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
          ...skipped.map((s) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const EduFlowIcon(Icons.block,
                    size: 18, color: Colors.orange),
                title: Text('${s['full_name']}'),
                subtitle: Text('${s['skip_reason']}'),
              )),
        ],
      ],
    );
  }

  Widget _singlePromotionTab(bool canManage) {
    return SingleChildScrollView(
      padding:
          EdgeInsets.only(bottom: AppShell.floatingBarPadding(context, 32)),
      child: _sectionCard(
        title: 'Promote one student',
        subtitle:
            'Use this when a single student moves up on their own, for example after a re-exam.',
        children: [
          _studentDropdown(
            label: 'Student',
            value: _singleStudentId,
            onChanged: (v) => setState(() => _singleStudentId = v),
          ),
          _classDropdown(
            label: 'Target class',
            value: _singleTargetClassId,
            onChanged: (v) => setState(() => _singleTargetClassId = v),
          ),
          _examDropdown(
            value: _singleExamId,
            onChanged: (v) => setState(() => _singleExamId = v),
          ),
          TextField(
            controller: _singleReason,
            decoration: const InputDecoration(
              labelText: 'Reason (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: (!canManage || _busy) ? null : _promoteSingle,
            icon: const EduFlowIcon(Icons.person_add_alt_1_rounded),
            label: const Text('Promote student'),
          ),
        ],
      ),
    );
  }

  Widget _transferTab(bool canManage) {
    return SingleChildScrollView(
      padding:
          EdgeInsets.only(bottom: AppShell.floatingBarPadding(context, 32)),
      child: _sectionCard(
        title: 'Move a student to any class',
        subtitle:
            'A jump, not the next class: a correction or a mid-year transfer, recorded with its reason.',
        children: [
          _studentDropdown(
            label: 'Student',
            value: _transferStudentId,
            onChanged: (v) => setState(() => _transferStudentId = v),
          ),
          _classDropdown(
            label: 'Target class',
            value: _transferTargetClassId,
            onChanged: (v) => setState(() => _transferTargetClassId = v),
          ),
          TextField(
            controller: _transferReason,
            decoration: const InputDecoration(
              labelText: 'Reason (required)',
              hintText: 'e.g. Parent requested a section change',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: (!canManage || _busy) ? null : _transferStudent,
            icon: const EduFlowIcon(Icons.swap_horiz_rounded),
            label: const Text('Move student'),
          ),
        ],
      ),
    );
  }

  Widget _rolloverTab(bool canManage) {
    return SingleChildScrollView(
      padding:
          EdgeInsets.only(bottom: AppShell.floatingBarPadding(context, 32)),
      child: Column(
        children: [
          _sectionCard(
            title: 'Academic year roll-over',
            subtitle:
                'Promote every class of one academic year into the next year, and graduate the last class.',
            children: [
              EduFlowSearchSelect<int>(
                value: _fromYearId,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'From academic year',
                    border: OutlineInputBorder()),
                items: _years
                    .map((y) => DropdownMenuItem<int>(
                          value: y['id'] as int,
                          child: Text(
                              '${y['name']}${y['is_current'] == true ? ' (current)' : ''}'),
                        ))
                    .toList(),
                onChanged: (v) => setState(() {
                  _fromYearId = v;
                  _planRows = [];
                }),
              ),
              const SizedBox(height: 12),
              EduFlowSearchSelect<int>(
                value: _toYearId,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'To academic year',
                    border: OutlineInputBorder()),
                items: _years
                    .map((y) => DropdownMenuItem<int>(
                          value: y['id'] as int,
                          child: Text(
                              '${y['name']}${y['is_current'] == true ? ' (current)' : ''}'),
                        ))
                    .toList(),
                onChanged: (v) => setState(() {
                  _toYearId = v;
                  _planRows = [];
                }),
              ),
              EduFlowSpringSwitchTile(
                contentPadding: EdgeInsets.zero,
                value: _setCurrentYear,
                title: const Text('Make the target year the current year',
                    style: TextStyle(fontSize: 13)),
                onChanged: (v) => setState(() => _setCurrentYear = v),
              ),
              OutlinedButton.icon(
                onPressed: _planLoading ? null : _buildPlan,
                icon: const EduFlowIcon(Icons.playlist_add_check_rounded),
                label: Text(_planLoading ? 'Building plan…' : 'Build plan'),
              ),
            ],
          ),
          if (_planRows.isEmpty && _planMessage != null)
            _sectionCard(
              title: 'Nothing to roll over yet',
              subtitle: _planMessage,
              children: const [],
            ),
          if (_planRows.isNotEmpty)
            _sectionCard(
              title: 'Roll-over plan',
              subtitle:
                  'Check each class. Anything unmapped is skipped until you pick a target.',
              children: [
                ..._planRows.map((row) {
                  final id = row['from_class_id'] as int;
                  final action = _planActions[id] ?? 'skip';
                  final targets = _classes
                      .where((c) =>
                          _toYearId == null ||
                          c['academic_year_id'] == null ||
                          c['academic_year_id'] == _toYearId ||
                          c['id'] == _planTargets[id])
                      .toList();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            '${row['from_class_name']} · ${row['student_count']} students',
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 13)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                value: action,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Action',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(
                                      value: 'promote', child: Text('Promote')),
                                  DropdownMenuItem(
                                      value: 'graduate',
                                      child: Text('Graduate')),
                                  DropdownMenuItem(
                                      value: 'skip', child: Text('Skip')),
                                ],
                                onChanged: (v) => setState(
                                    () => _planActions[id] = v ?? 'skip'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: EduFlowSearchSelect<int>(
                                value: _planTargets[id],
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Target class',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: targets
                                    .map((c) => DropdownMenuItem<int>(
                                          value: c['id'] as int,
                                          child: Text(_classLabel(c),
                                              overflow: TextOverflow.ellipsis),
                                        ))
                                    .toList(),
                                onChanged: (v) =>
                                    setState(() => _planTargets[id] = v),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
                FilledButton.icon(
                  onPressed: (!canManage || _busy) ? null : _applyRollover,
                  icon: const EduFlowIcon(Icons.check_circle_outline),
                  label: const Text('Apply roll-over'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  String _historyQuery = '';
  final _historySearchController = TextEditingController();
  Widget _historyTab() {
    if (_history.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EduFlowIcon(Icons.history_rounded,
                size: 46, color: Colors.grey.shade400),
            const SizedBox(height: 10),
            Text('No promotions recorded yet.',
                style: TextStyle(color: Colors.grey.shade600)),
          ],
        ),
      );
    }
    final fmt = DateFormat('d MMM yyyy, h:mm a');
    final q = _historyQuery.trim().toLowerCase();
    final shown = _history
        .whereType<Map>()
        .where((row) =>
            q.isEmpty ||
            [
              row['student_name'],
              row['from_class_name'],
              row['to_class_name'],
              row['promotion_type'],
              row['exam_title'],
              row['reason']
            ].any((v) => v?.toString().toLowerCase().contains(q) == true))
        .toList();
    final page = _historyPage
        .clamp(0, shown.isEmpty ? 0 : (shown.length - 1) ~/ _historyPageSize)
        .toInt();
    final pageRows =
        shown.skip(page * _historyPageSize).take(_historyPageSize).toList();
    return Column(children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: RoundedExpandableSearch(
              key: const ValueKey('promotion-search'),
              initiallyExpanded: true,
              controller: _historySearchController,
              hintText: 'Search promotion history',
              tooltip: 'Search promotion history',
              onChanged: (q) => setState(() {
                    _historyQuery = q;
                    _historyPage = 0;
                  }))),
      Expanded(
          child: shown.isEmpty
              ? const Center(child: Text('No matching promotion records.'))
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                      16, 16, 16, AppShell.floatingBarPadding(context, 16)),
                  itemCount: pageRows.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    if (index == pageRows.length)
                      return EduFlowPaginator(
                          totalItems: shown.length,
                          page: page,
                          pageSize: _historyPageSize,
                          onPageChanged: (p) =>
                              setState(() => _historyPage = p),
                          onPageSizeChanged: (n) => setState(() {
                                _historyPageSize = n;
                                _historyPage = 0;
                              }));
                    final row = pageRows[index].cast<String, dynamic>();
                    final type = (row['promotion_type'] ?? '').toString();
                    final label = {
                          'class_promotion': 'Whole class',
                          'single_promotion': 'Single student',
                          'transfer': 'Moved to another class',
                          'rollover': 'Year roll-over',
                        }[type] ??
                        type;
                    final when = DateTime.tryParse('${row['promoted_at']}');
                    final lines = <String>[
                      '${row['from_class_name'] ?? 'No class'} → ${row['to_class_name'] ?? 'Graduated'}',
                      if (row['exam_title'] != null) '${row['exam_title']}',
                      if ((row['reason'] ?? '').toString().isNotEmpty)
                        '${row['reason']}',
                      if (when != null)
                        '${fmt.format(when.toLocal())} · ${row['promoted_by_name'] ?? 'System'}',
                    ];
                    return Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        leading: const EduFlowIcon(Icons.arrow_upward_rounded),
                        title: Text(
                            '${row['student_name'] ?? 'Student'} · $label'),
                        subtitle: Text(lines.join('\n'),
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                        trailing:
                            const EduFlowIcon(Icons.chevron_right_rounded),
                        onTap: () => openAcademicPage<void>(
                            context,
                            (_) => AcademicPage(
                                  title:
                                      "${row['student_name'] ?? 'Student'} · $label",
                                  subtitle: 'Promotion record',
                                  children: [
                                    for (final line in lines)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 12),
                                          child: Text(line))
                                  ],
                                )),
                      ),
                    );
                  },
                )),
    ]);
  }
}
