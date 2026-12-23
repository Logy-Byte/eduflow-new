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
          .get('/attendance/corrections', queryParams: {'status': _status});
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

  Future<void> _decide(Map<String, dynamic> row, {required bool approve}) async {
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => _ReviewDialog(row: row, approve: approve),
    );
    if (note == null) return;
    try {
      await ApiService().post(
        '/attendance/corrections/${row['id']}/${approve ? 'approve' : 'reject'}',
        {if (note.isNotEmpty) 'note': note},
      );
      _toast(approve ? 'Attendance corrected' : 'Request rejected');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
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
        return value ?? '-';
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canDecide = auth.hasPermission('attendance.manage') ||
        auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance corrections',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Reload',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EduFlowFilterTabs<String>(
              items: _tabs,
              selectedItem: _tabs.firstWhere(
                  (t) => t.toLowerCase() == _status,
                  orElse: () => _tabs.first),
              labelBuilder: (t) => t,
              onSelected: (t) {
                setState(() => _status = t.toLowerCase());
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
                            padding: const EdgeInsets.all(24),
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
                      : ListView.separated(
                          itemCount: _rows.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final row = _rows[i] as Map<String, dynamic>;
                            final date = row['att_date']
                                ?.toString()
                                .split('T')
                                .first;
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            row['student_name']?.toString() ??
                                                'Student',
                                            style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        Text(
                                          [
                                            if (row['class_name'] != null)
                                              row['class_name'].toString(),
                                            if (row['roll_number'] != null)
                                              'Roll ${row['roll_number']}',
                                            if (date != null) date,
                                          ].join(' · '),
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: isDark
                                                  ? Colors.white54
                                                  : Colors.black45),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${_statusLabel(row['old_status']?.toString())}'
                                      ' → ${_statusLabel(row['new_status']?.toString())}',
                                      style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600),
                                    ),
                                    const SizedBox(height: 4),
                                    Text('Reason: ${row['reason'] ?? '-'}',
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: isDark
                                                ? Colors.white60
                                                : Colors.black54)),
                                    if (row['review_note'] != null) ...[
                                      const SizedBox(height: 4),
                                      Text('Decision note: ${row['review_note']}',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: isDark
                                                  ? Colors.white60
                                                  : Colors.black54)),
                                    ],
                                    if (_status == 'pending' && canDecide) ...[
                                      const SizedBox(height: 12),
                                      Row(
                                        children: [
                                          FilledButton.icon(
                                            onPressed: () =>
                                                _decide(row, approve: true),
                                            icon: const Icon(
                                                Icons.check_circle_outline,
                                                size: 18),
                                            label:
                                                const Text('Approve the change'),
                                          ),
                                          const SizedBox(width: 10),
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

class _ReviewDialog extends StatefulWidget {
  final Map<String, dynamic> row;
  final bool approve;

  const _ReviewDialog({required this.row, required this.approve});

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.approve
          ? 'Approve this correction?'
          : 'Reject this correction?'),
      content: Column(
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
            maxLines: 3,
            decoration: InputDecoration(
              labelText: widget.approve ? 'Note (optional)' : 'Why it is rejected',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _note.text.trim()),
          child: Text(widget.approve ? 'Approve' : 'Reject'),
        ),
      ],
    );
  }
}
