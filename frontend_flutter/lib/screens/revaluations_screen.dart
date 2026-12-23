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
  static const _tabs = ['Pending', 'Approved', 'Rejected'];

  String _status = 'pending';
  bool _isLoading = true;
  List<dynamic> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService()
          .get('/exams/revaluations', queryParams: {'status': _status});
      if (!mounted) return;
      setState(() {
        _rows = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  String _label(String tab) => tab.toLowerCase();

  Future<void> _decide(Map<String, dynamic> row,
      {required bool approve}) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _DecisionDialog(row: row, approve: approve),
    );
    if (result == null) return;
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
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canDecide = auth.hasPermission('exams.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Revaluations',
      subtitle: 'Review and resolve exam mark requests',
      icon: Icons.fact_check_outlined,
      onReload: _load,
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EduFlowFilterTabs<String>(
              items: _tabs,
              selectedItem: _tabs.firstWhere((t) => _label(t) == _status,
                  orElse: () => _tabs.first),
              labelBuilder: (t) => t,
              onSelected: (t) {
                setState(() => _status = _label(t));
                _load();
              },
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _rows.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.fact_check_outlined,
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
                      : ListView.separated(
                          itemCount: _rows.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final row = _rows[i] as Map<String, dynamic>;
                            final oldMarks = row['old_marks'];
                            final newMarks = row['new_marks'];
                            final max = row['max_marks'];
                            return EduFlowModuleCard(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          row['student_name']?.toString() ??
                                              'Student',
                                          style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold),
                                        ),
                                        Text(
                                          '${row['subject_name'] ?? 'Paper'}'
                                          '${max == null ? '' : ' · out of $max'}',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: isDark
                                                  ? Colors.white54
                                                  : Colors.black45),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${row['exam_name'] ?? 'Exam'} · was ${oldMarks ?? '-'}'
                                      '${newMarks == null ? '' : ' → now $newMarks'}',
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                    const SizedBox(height: 6),
                                    Text('Reason: ${row['reason'] ?? '-'}',
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: isDark
                                                ? Colors.white60
                                                : Colors.black54)),
                                    if (row['review_note'] != null) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                          'Decision note: ${row['review_note']}',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: isDark
                                                  ? Colors.white60
                                                  : Colors.black54)),
                                    ],
                                    if (_status == 'pending' && canDecide) ...[
                                      const SizedBox(height: 12),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          FilledButton.icon(
                                            onPressed: () =>
                                                _decide(row, approve: true),
                                            icon: const Icon(
                                                Icons.check_circle_outline,
                                                size: 18),
                                            label:
                                                const Text('Correct the mark'),
                                          ),
                                          OutlinedButton.icon(
                                            onPressed: () =>
                                                _decide(row, approve: false),
                                            icon: const Icon(
                                                Icons.cancel_outlined,
                                                size: 18),
                                            label: const Text('Reject'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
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

  @override
  void dispose() {
    _marks.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final max = widget.row['max_marks'];
    return AlertDialog(
      scrollable: true,
      title: Text(widget.approve ? 'Correct the mark' : 'Reject the request'),
      content: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.approve) ...[
              TextFormField(
                controller: _marks,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Corrected marks',
                  helperText: max == null ? null : 'Out of $max',
                ),
                validator: (v) {
                  final n = num.tryParse((v ?? '').trim());
                  if (n == null || n < 0) return 'Enter the corrected marks';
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
                labelText:
                    widget.approve ? 'Note (optional)' : 'Why it is rejected',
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
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, {
              if (widget.approve)
                'new_marks': num.parse(_marks.text.trim()).toDouble(),
              if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
            });
          },
          child: Text(widget.approve ? 'Correct the mark' : 'Reject'),
        ),
      ],
    );
  }
}
