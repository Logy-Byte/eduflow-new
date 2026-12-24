import '../widgets/eduflow_edit_guard.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/module_directory_row.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_module_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

/// Attendance corrections: a wrong mark is fixed through a request that leaves a trail.
class AttendanceCorrectionsScreen extends StatefulWidget {
  const AttendanceCorrectionsScreen({super.key});

  @override
  State<AttendanceCorrectionsScreen> createState() =>
      _AttendanceCorrectionsScreenState();
}

class _AttendanceCorrectionsScreenState
    extends State<AttendanceCorrectionsScreen> {
  static const _tabs = ['All', 'Pending', 'Approved', 'Rejected'];

  String _status = 'pending';
  bool _isLoading = true;
  List<dynamic> _rows = [];
  String _query = '';
  int _page = 0, _pageSize = 20;
  int _requestGeneration = 0;
  String _rowStatus(Map row) =>
      (row['status'] ?? _status).toString().toLowerCase();
  String _displayStatus(Map row) {
    final status = _rowStatus(row);
    return status.isEmpty
        ? 'Not available'
        : status[0].toUpperCase() + status.substring(1);
  }

  bool _canDecide(Map row) {
    final auth = context.read<AuthProvider>();
    return _rowStatus(row) == 'pending' &&
        (auth.hasPermission('attendance.manage') ||
            auth.hasPermission('students.manage'));
  }

  List<ModuleDirectoryAction> _actions(Map<String, dynamic> row) {
    if (!_canDecide(row)) return [];
    return [
      ModuleDirectoryAction(Icons.check_circle_outline, 'Approve the change',
          () => _decide(row, approve: true),
          runFromDetail: () => _decide(row, approve: true)),
      ModuleDirectoryAction(
          Icons.cancel_outlined, 'Reject', () => _decide(row, approve: false),
          destructive: true, runFromDetail: () => _decide(row, approve: false)),
    ];
  }

  List<dynamic> get _shown => filterServiceDirectory(
      _rows, _query, ['student_name', 'class_name', 'reason', 'att_date']);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_requestGeneration;
    setState(() => _isLoading = true);
    try {
      final statuses =
          _status == 'all' ? ['pending', 'approved', 'rejected'] : [_status];
      final responses = await Future.wait(statuses.map((status) async {
        final res = await ApiService()
            .get('/attendance/corrections', queryParams: {'status': status});
        return res is List
            ? res
                .whereType<Map>()
                .map((r) => <String, dynamic>{
                      ...r.cast<String, dynamic>(),
                      'status': r['status'] ?? status
                    })
                .toList()
            : <Map<String, dynamic>>[];
      }));
      final res = responses.expand((r) => r).toList();
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _rows = res;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<bool> _decide(Map<String, dynamic> row,
      {required bool approve}) async {
    if (!_canDecide(row)) return false;
    final note = await showEduFlowForm<String>(
      context: context,
      builder: (ctx) => _ReviewDialog(row: row, approve: approve),
    );
    if (note == null || !mounted || !_canDecide(row)) return false;
    try {
      await ApiService().post(
        '/attendance/corrections/${row['id']}/${approve ? 'approve' : 'reject'}',
        {if (note.isNotEmpty) 'note': note},
      );
      _toast(approve ? 'Attendance corrected' : 'Request rejected');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  static String _statusLabel(String? value) {
    switch (value) {
      case 'present':
        return 'Present';
      case 'absent':
        return 'Absent';
      case 'late':
        return 'Late';
      case 'excused':
        return 'Excused';
      default:
        return value ?? 'Not available';
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rows = _shown.whereType<Map<String, dynamic>>().toList();
    final page =
        _page.clamp(0, rows.isEmpty ? 0 : (rows.length - 1) ~/ _pageSize);
    final pageRows = rows.skip(page * _pageSize).take(_pageSize).toList();
    return EduFlowModuleScaffold(
      title: 'Attendance corrections',
      subtitle: 'Review requests and attendance changes',
      icon: Icons.edit_calendar_outlined,
      refreshEnabled: !_isLoading,
      onReload: _load,
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ServiceDirectorySearch(
                hint: 'Search corrections…',
                onChanged: (v) => setState(() {
                      _query = v;
                      _page = 0;
                    })),
            const SizedBox(height: 10),
            EduFlowFilterMenu<String>(
              prefix: 'Status',
              items: _tabs,
              selectedItem: _tabs.firstWhere((t) => t.toLowerCase() == _status,
                  orElse: () => _tabs.first),
              labelBuilder: (t) => t,
              onSelected: (t) {
                setState(() {
                  _status = t.toLowerCase();
                  _page = 0;
                });
                _load();
              },
            ),
            const SizedBox(height: 10),
            const SizedBox(height: 12),
            Expanded(
              child: _isLoading
                  ? const Center(child: EduFlowLoadingIndicator())
                  : _shown.isEmpty && _query.trim().isNotEmpty
                      ? const ServiceDirectoryEmpty(
                          icon: Icons.search,
                          title: 'No matching records',
                          message: 'Try a different search.')
                      : _shown.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    EduFlowIcon(Icons.fact_check_outlined,
                                        size: 44,
                                        color: isDark
                                            ? Colors.white38
                                            : Colors.black26),
                                    const SizedBox(height: 12),
                                    Text(
                                        _status == 'pending'
                                            ? 'No correction waiting'
                                            : 'Nothing ${_status}',
                                        style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 6),
                                    Text(
                                      _status == 'pending'
                                          ? 'When a teacher asks for a wrong mark to be fixed, it waits here until someone decides. The mark only changes when it is approved.'
                                          : 'Decisions show here with the note that was written.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          fontSize: 13,
                                          color: isDark
                                              ? Colors.white60
                                              : Colors.black54),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : EduFlowAdaptiveDirectoryList(
                              itemCount: pageRows.length,
                              gap: 10,
                              footer: EduFlowPaginator(
                                  totalItems: rows.length,
                                  page: page,
                                  pageSize: _pageSize,
                                  onPageChanged: (p) =>
                                      setState(() => _page = p),
                                  onPageSizeChanged: (s) => setState(() {
                                        _pageSize = s;
                                        _page = 0;
                                      })),
                              itemBuilder: (context, i) {
                                final row = pageRows[i];
                                final date = row['att_date']
                                    ?.toString()
                                    .split('T')
                                    .first;
                                return ModuleDirectoryRow(
                                  title: row['student_name']?.toString() ??
                                      'Student',
                                  icon: Icons.edit_calendar_outlined,
                                  caption:
                                      '${_statusLabel(row['old_status']?.toString())} to ${_statusLabel(row['new_status']?.toString())}',
                                  menuTooltip: 'Request actions',
                                  onOpenWithIdentity: (identity) =>
                                      showReadOnlyRecord(
                                    context,
                                    titleHeroTag: identity,
                                    heading: 'Attendance correction',
                                    title: row['student_name']?.toString() ??
                                        'Student',
                                    icon: Icons.edit_calendar_outlined,
                                    actions: _actions(row),
                                    fields: {
                                      'Class': row['class_name'],
                                      'Roll number': row['roll_number'],
                                      'Date': date,
                                      'Previous status': _statusLabel(
                                          row['old_status']?.toString()),
                                      'Requested status': _statusLabel(
                                          row['new_status']?.toString()),
                                      'Reason': row['reason'],
                                      'Decision note': row['review_note'],
                                      'Status': _displayStatus(row),
                                    },
                                  ),
                                  actions: _actions(row),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewDialog extends StatefulWidget {
  final Map<String, dynamic> row;
  final bool approve;

  const _ReviewDialog({required this.row, required this.approve});

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  final _note = TextEditingController();
  bool _dirty = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          onClose: () => Navigator.of(context).maybePop(),
          title: widget.approve
              ? 'Approve this correction?'
              : 'Reject this correction?',
          icon: Icons.fact_check_outlined,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.approve
                    ? 'The attendance record changes to ${widget.row['new_status']}, and the old value stays on the request.'
                    : 'The record stays as it is. The request and your note stay on record.',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                onChanged: (_) => setState(() => _dirty = true),
                maxLines: 3,
                decoration: InputDecoration(
                  labelText:
                      widget.approve ? 'Note (optional)' : 'Why it is rejected',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: widget.approve
                  ? null
                  : FilledButton.styleFrom(
                      backgroundColor: Colors.red.shade700),
              onPressed: () => Navigator.pop(context, _note.text.trim()),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                EduFlowIcon(
                    widget.approve
                        ? Icons.check_circle_outline
                        : Icons.cancel_outlined,
                    size: 18),
                const SizedBox(width: 8),
                Flexible(child: Text(widget.approve ? 'Approve' : 'Reject'))
              ]),
            ),
          ],
        ));
  }
}
