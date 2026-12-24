import '../widgets/eduflow_edit_guard.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/student_form_controls.dart';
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

/// Revaluation queue: a mark is only changed through a request, and the decision stays on record.
class RevaluationsScreen extends StatefulWidget {
  const RevaluationsScreen({super.key});

  @override
  State<RevaluationsScreen> createState() => _RevaluationsScreenState();
}

class _RevaluationsScreenState extends State<RevaluationsScreen> {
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
    return _rowStatus(row) == 'pending' && auth.hasPermission('exams.manage');
  }

  List<ModuleDirectoryAction> _actions(Map<String, dynamic> row) {
    if (!_canDecide(row)) return [];
    return [
      ModuleDirectoryAction(Icons.check_circle_outline, 'Correct the mark',
          () => _decide(row, approve: true),
          runFromDetail: () => _decide(row, approve: true)),
      ModuleDirectoryAction(
          Icons.cancel_outlined, 'Reject', () => _decide(row, approve: false),
          destructive: true, runFromDetail: () => _decide(row, approve: false)),
    ];
  }

  List<dynamic> get _shown => filterServiceDirectory(
      _rows, _query, ['student_name', 'subject_name', 'exam_name', 'reason']);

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
            .get('/exams/revaluations', queryParams: {'status': status});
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

  String _label(String tab) => tab.toLowerCase();

  Future<bool> _decide(Map<String, dynamic> row,
      {required bool approve}) async {
    if (!_canDecide(row)) return false;
    final result = await showEduFlowForm<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _DecisionDialog(row: row, approve: approve),
    );
    if (result == null || !mounted || !_canDecide(row)) return false;
    try {
      if (approve) {
        await ApiService()
            .post('/exams/revaluations/${row['id']}/decide', result);
        _toast('Mark corrected and recorded');
      } else {
        await ApiService()
            .post('/exams/revaluations/${row['id']}/reject', result);
        _toast('Request rejected');
      }
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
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
      title: 'Revaluations',
      subtitle: 'Review and resolve exam mark requests',
      icon: Icons.fact_check_outlined,
      refreshEnabled: !_isLoading,
      onReload: _load,
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ServiceDirectorySearch(
                hint: 'Search revaluations…',
                onChanged: (v) => setState(() {
                      _query = v;
                      _page = 0;
                    })),
            const SizedBox(height: 10),
            EduFlowFilterMenu<String>(
              prefix: 'Status',
              items: _tabs,
              selectedItem: _tabs.firstWhere((t) => _label(t) == _status,
                  orElse: () => _tabs.first),
              labelBuilder: (t) => t,
              onSelected: (t) {
                setState(() {
                  _status = _label(t);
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
                                            ? 'No revaluation waiting'
                                            : 'Nothing ${_status.toLowerCase()}',
                                        style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 6),
                                    Text(
                                      _status == 'pending'
                                          ? 'When a teacher or parent asks for a paper to be looked at again, it waits here until someone decides.'
                                          : 'Decisions you make show here with the note you wrote.',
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
                                return ModuleDirectoryRow(
                                  title: row['student_name']?.toString() ??
                                      'Student',
                                  icon: Icons.fact_check_outlined,
                                  caption:
                                      '${row['subject_name'] ?? 'Paper'} · ${_displayStatus(row)}',
                                  menuTooltip: 'Request actions',
                                  onOpenWithIdentity: (identity) =>
                                      showReadOnlyRecord(
                                    context,
                                    titleHeroTag: identity,
                                    heading: 'Revaluation request',
                                    title: row['student_name']?.toString() ??
                                        'Student',
                                    icon: Icons.fact_check_outlined,
                                    actions: _actions(row),
                                    fields: {
                                      'Subject': row['subject_name'],
                                      'Exam': row['exam_name'],
                                      'Previous marks': row['old_marks'],
                                      'Corrected marks': row['new_marks'],
                                      'Maximum marks': row['max_marks'],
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

class _DecisionDialog extends StatefulWidget {
  final Map<String, dynamic> row;
  final bool approve;

  const _DecisionDialog({required this.row, required this.approve});

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _marks =
      TextEditingController(text: widget.row['old_marks']?.toString() ?? '');
  final _note = TextEditingController();
  bool _dirty = false;
  bool get _valid {
    if (!widget.approve) return true;
    final mark = num.tryParse(_marks.text.trim()),
        max = num.tryParse('${widget.row['max_marks']}');
    return mark != null &&
        mark.isFinite &&
        mark >= 0 &&
        max != null &&
        max.isFinite &&
        mark <= max;
  }

  @override
  void dispose() {
    _marks.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final max = widget.row['max_marks'];
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          onClose: () => Navigator.of(context).maybePop(),
          title: widget.approve ? 'Correct the mark' : 'Reject the request',
          icon: Icons.fact_check_outlined,
          body: Form(
            key: _key,
            onChanged: () => setState(() => _dirty = true),
            autovalidateMode: AutovalidateMode.onUnfocus,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.approve) ...[
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: _marks,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      label:
                          StudentFormLabel('Corrected marks', required: true),
                      helperText: max == null ? null : 'Out of $max',
                    ),
                    validator: (v) {
                      final n = num.tryParse((v ?? '').trim());
                      if (n == null || !n.isFinite || n < 0)
                        return 'Enter the corrected marks';
                      if (max is num && n > max)
                        return 'More than the maximum of $max';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _note,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: widget.approve
                        ? 'Note (optional)'
                        : 'Why it is rejected',
                    hintText: widget.approve
                        ? 'e.g. Rechecked by the subject teacher'
                        : 'e.g. The paper was already rechecked',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.approve
                      ? 'The mark changes now, even if results were published, and the old value stays in the record.'
                      : 'The mark stays as it is. The request and your note stay on record.',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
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
              onPressed: !_valid
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      Navigator.pop(context, {
                        if (widget.approve)
                          'new_marks': num.parse(_marks.text.trim()).toDouble(),
                        if (_note.text.trim().isNotEmpty)
                          'note': _note.text.trim(),
                      });
                    },
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                EduFlowIcon(
                    widget.approve
                        ? Icons.check_circle_outline
                        : Icons.cancel_outlined,
                    size: 18),
                const SizedBox(width: 8),
                Flexible(
                    child: Text(widget.approve ? 'Correct the mark' : 'Reject'))
              ]),
            ),
          ],
        ));
  }
}
