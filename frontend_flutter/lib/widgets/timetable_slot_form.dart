import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import 'eduflow_form_sheet.dart';

final _time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

/// Add a timetable session for one class on one day.
/// Supports:
/// - Shift-compatible & clash-free faculty selection (busy or shift-mismatched
///   lecturers are disabled in the dropdown and cannot be selected).
/// - Subject color indicators.
/// - Leisure / Free Period slots.
Future<Map<String, dynamic>?> showTimetableSlotForm(
  BuildContext context, {
  required List<dynamic> subjects,
  required List<dynamic> teachers,
  int dayOfWeek = 0,
  int? classId,
  int? shiftId,
}) {
  return showEduFlowModal<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _SlotForm(
      subjects: subjects,
      teachers: teachers,
      dayOfWeek: dayOfWeek,
      classId: classId,
      shiftId: shiftId,
    ),
  );
}

class _SlotForm extends StatefulWidget {
  final List<dynamic> subjects;
  final List<dynamic> teachers;
  final int dayOfWeek;
  final int? classId;
  final int? shiftId;

  const _SlotForm({
    required this.subjects,
    required this.teachers,
    required this.dayOfWeek,
    this.classId,
    this.shiftId,
  });

  @override
  State<_SlotForm> createState() => _SlotFormState();
}

class _SlotFormState extends State<_SlotForm> {
  final _key = GlobalKey<FormState>();
  final _period = TextEditingController(text: '1');
  final _start = TextEditingController(text: '09:00');
  final _end = TextEditingController(text: '09:45');

  int? _subjectId;
  int? _teacherId;
  bool _isLeisure = false;
  bool _checkingAvail = false;
  Map<int, Map<String, dynamic>> _availabilityByUserId = {};

  @override
  void initState() {
    super.initState();
    _refreshAvailability();
  }

  @override
  void dispose() {
    _period.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  Future<void> _refreshAvailability() async {
    final periodNum = int.tryParse(_period.text.trim());
    final startStr = _start.text.trim();
    final endStr = _end.text.trim();
    setState(() => _checkingAvail = true);
    try {
      final res = await ApiService().get(
        '/timetable/availability',
        queryParams: {
          'day_of_week': widget.dayOfWeek,
          if (periodNum != null && periodNum >= 1 && periodNum <= 12)
            'period_number': periodNum,
          if (_time.hasMatch(startStr)) 'start_time': startStr,
          if (_time.hasMatch(endStr)) 'end_time': endStr,
          if (widget.classId != null) 'class_id': widget.classId,
          if (widget.shiftId != null) 'shift_id': widget.shiftId,
        },
      );
      if (!mounted) return;
      final map = <int, Map<String, dynamic>>{};
      if (res is List) {
        for (final item in res) {
          if (item is Map) {
            final uid = HierarchyAdapter.asInt(item['user_id']);
            if (uid != null) {
              map[uid] = Map<String, dynamic>.from(item);
            }
          }
        }
      }
      setState(() {
        _availabilityByUserId = map;
        if (_teacherId != null &&
            map[_teacherId] != null &&
            map[_teacherId]!['available'] == false) {
          _teacherId = null;
        }
        _checkingAvail = false;
      });
    } catch (_) {
      if (mounted) setState(() => _checkingAvail = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final availList = _availabilityByUserId.isNotEmpty
        ? _availabilityByUserId.values.toList()
        : widget.teachers
            .whereType<Map>()
            .map((t) => {
                  'user_id': HierarchyAdapter.asInt(t['user_id']),
                  'full_name': t['full_name'],
                  'available': true,
                  'conflict_reason': null,
                })
            .toList();

    return EduFlowFormSheet(
      title: 'Add session',
      subtitle:
          'Schedule subject or leisure period with automatic shift & clash lock',
      icon: Icons.schedule_rounded,
      body: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _isLeisure,
              title: const Text(
                'Leisure / Free Period',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
              subtitle: const Text(
                'Mark this period as a break, library, or free leisure slot',
                style: TextStyle(fontSize: 12),
              ),
              onChanged: (v) => setState(() {
                _isLeisure = v;
                if (v) {
                  _subjectId = null;
                  _teacherId = null;
                }
              }),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _period,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Period number (1 to 8)',
                hintText: 'e.g. 1',
                prefixIcon: Icon(Icons.format_list_numbered_rounded, size: 20),
              ),
              onChanged: (_) => _refreshAvailability(),
              validator: (v) {
                final n = int.tryParse((v ?? '').trim());
                return (n == null || n < 1 || n > 8)
                    ? 'Enter a number from 1 to 8'
                    : null;
              },
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _start,
                    decoration: const InputDecoration(
                      labelText: 'Start time',
                      hintText: '09:00',
                      prefixIcon: Icon(Icons.access_time_rounded, size: 20),
                    ),
                    onChanged: (_) => _refreshAvailability(),
                    validator: (v) => _time.hasMatch((v ?? '').trim())
                        ? null
                        : 'Use 24 hour time like 09:00',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _end,
                    decoration: const InputDecoration(
                      labelText: 'End time',
                      hintText: '09:45',
                      prefixIcon: Icon(Icons.timer_off_outlined, size: 20),
                    ),
                    onChanged: (_) => _refreshAvailability(),
                    validator: (v) {
                      final e = (v ?? '').trim();
                      if (!_time.hasMatch(e)) return 'Use 24 hour time like 09:00';
                      final s = _start.text.trim();
                      if (_time.hasMatch(s) && e.compareTo(s) <= 0) {
                        return 'End must be after the start';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            if (!_isLeisure) ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                value: _subjectId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Subject *',
                  prefixIcon: Icon(Icons.menu_book_outlined, size: 20),
                ),
                items: widget.subjects.map((s) {
                  final sid = HierarchyAdapter.asInt(s['id']);
                  final color = EduFlowColorHelper.subjectColor(
                      sid ?? s['name'],
                      isLeisure: false);
                  return DropdownMenuItem<int>(
                    value: sid,
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${s['name']}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (v) => setState(() => _subjectId = v),
                validator: (v) =>
                    !_isLeisure && v == null ? 'Choose a subject' : null,
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                value: _teacherId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: _checkingAvail
                      ? 'Faculty (checking availability...)'
                      : 'Faculty / Lecturer (shift & clash checked)',
                  prefixIcon: const Icon(Icons.person_outline_rounded, size: 20),
                ),
                items: availList.map((t) {
                  final uid = HierarchyAdapter.asInt(t['user_id']);
                  final avail = t['available'] != false;
                  final reason = t['conflict_reason']?.toString();
                  final name = (t['full_name'] ?? 'Faculty').toString();
                  return DropdownMenuItem<int>(
                    value: uid,
                    enabled: avail,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            avail || reason == null
                                ? name
                                : '$name — $reason',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: avail ? null : Colors.grey,
                              fontStyle:
                                  avail ? FontStyle.normal : FontStyle.italic,
                            ),
                          ),
                        ),
                        if (!avail)
                          const Icon(Icons.block_rounded,
                              size: 16, color: Colors.redAccent),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (v) => setState(() => _teacherId = v),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, {
              'slot_type': _isLeisure ? 'leisure' : 'regular',
              if (!_isLeisure && _subjectId != null) 'subject_id': _subjectId,
              if (!_isLeisure && _teacherId != null) 'teacher_id': _teacherId,
              'period_number': int.parse(_period.text.trim()),
              'start_time': _start.text.trim(),
              'end_time': _end.text.trim(),
            });
          },
          child: Text(_isLeisure ? 'Add Leisure' : 'Add'),
        ),
      ],
    );
  }
}
