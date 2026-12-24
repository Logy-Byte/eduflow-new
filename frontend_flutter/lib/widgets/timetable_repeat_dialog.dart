import 'eduflow_spring_switch.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_toast.dart';

/// Dialog to copy one day's timetable for [classId] to multiple target days
/// (calls POST /api/timetable/copy-day). Returns `true` if copied.
Future<bool> showRepeatDayTimetableDialog(
  BuildContext context, {
  required int classId,
  int initialSourceDay = 0,
}) async {
  final res = await showEduFlowModal<bool>(
    context: context,
    builder: (ctx) => _RepeatDayDialog(
      classId: classId,
      initialSourceDay: initialSourceDay,
    ),
  );
  return res == true;
}

class _RepeatDayDialog extends StatefulWidget {
  final int classId;
  final int initialSourceDay;

  const _RepeatDayDialog({
    required this.classId,
    required this.initialSourceDay,
  });

  @override
  State<_RepeatDayDialog> createState() => _RepeatDayDialogState();
}

class _RepeatDayDialogState extends State<_RepeatDayDialog> {
  static const _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  late int _sourceDay;
  late Set<int> _targetDays;
  bool _replaceExisting = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sourceDay = widget.initialSourceDay.clamp(0, 6);
    _targetDays = <int>{};
  }

  Future<void> _submit() async {
    if (_targetDays.isEmpty) {
      setState(() => _error = 'Select at least one target day.');
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_replaceExisting
            ? 'Replace existing periods?'
            : 'Confirm timetable copy'),
        content: Text(
            'Copy ${_days[_sourceDay]} to ${_targetDays.map((i) => _days[i]).join(', ')}. ${_replaceExisting ? 'Existing periods may be replaced.' : 'Existing periods are kept.'} The server checks for faculty and room clashes.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirm copy')),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = await ApiService().post('/timetable/copy-day', {
        'class_id': widget.classId,
        'source_day': _sourceDay,
        'target_days': _targetDays.toList()..sort(),
        'replace_existing': _replaceExisting,
      });
      if (!mounted) return;
      final copied = res is Map ? (res['copied_count'] ?? 0) : 0;
      final skipped = res is Map && res['skipped'] is List
          ? (res['skipped'] as List).length
          : 0;
      Navigator.pop(context, true);
      EduFlowToast.showSuccess(
        context,
        skipped > 0
            ? 'Copied $copied periods ($skipped skipped due to faculty/room clash).'
            : 'Repeated timetable across $copied periods.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowFormSheet(
      title: 'Repeat Day Timetable',
      subtitle:
          'Copy one day\'s schedule across multiple days (automatically checks faculty & room clashes)',
      icon: Icons.copy_all_rounded,
      error: _error,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<int>(
            value: _sourceDay,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Copy From (Source Day)',
              prefixIcon: EduFlowIcon(Icons.calendar_today_rounded, size: 18),
            ),
            items: List.generate(
              _days.length,
              (i) => DropdownMenuItem(value: i, child: Text(_days[i])),
            ),
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _sourceDay = v;
                _targetDays.remove(v);
              });
            },
          ),
          const SizedBox(height: 14),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Repeat On (Target Days)',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              Wrap(
                spacing: 6,
                children: [
                  TextButton(
                    onPressed: () => setState(() {
                      _targetDays = {
                        for (int i = 0; i < 5; i++)
                          if (i != _sourceDay) i,
                      };
                    }),
                    child: const Text('Mon–Fri'),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _targetDays = {
                        for (int i = 0; i < 7; i++)
                          if (i != _sourceDay) i,
                      };
                    }),
                    child: const Text('All'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(_days.length, (i) {
              final disabled = i == _sourceDay;
              final selected = _targetDays.contains(i);
              return FilterChip(
                label: Text(_days[i].substring(0, 3)),
                selected: selected,
                onSelected: disabled
                    ? null
                    : (val) => setState(() {
                          if (val) {
                            _targetDays.add(i);
                          } else {
                            _targetDays.remove(i);
                          }
                        }),
              );
            }),
          ),
          const SizedBox(height: 10),
          EduFlowSpringSwitchTile(
            contentPadding: EdgeInsets.zero,
            value: _replaceExisting,
            title: const Text('Replace existing periods on target days',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            onChanged: (v) => setState(() => _replaceExisting = v),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: _saving || _targetDays.isEmpty ? null : _submit,
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const EduFlowIcon(Icons.check_rounded, size: 18),
          label: Text(_saving ? 'Copying...' : 'Repeat Timetable'),
        ),
      ],
    );
  }
}
