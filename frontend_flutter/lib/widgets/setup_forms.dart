import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';

String? _requiredText(String? v, String message) => (v == null || v.trim().isEmpty) ? message : null;

DateTime? _parseDate(String? v) {
  final t = (v ?? '').trim();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t)) return null;
  return DateTime.tryParse(t);
}

String _fmtDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Minutes since midnight for "HH:MM", or null if it is not a valid 24-hour time.
int? parseClock(String? v) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch((v ?? '').trim());
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  return h * 60 + min;
}

/// Add or edit an academic year. Dates are typed as YYYY-MM-DD.
Future<Map<String, dynamic>?> showAcademicYearForm(BuildContext context, {Map<String, dynamic>? initial}) {
  return showEduFlowModal<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => AcademicYearForm(initial: initial),
  );
}

class AcademicYearForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  const AcademicYearForm({super.key, this.initial});

  @override
  State<AcademicYearForm> createState() => _AcademicYearFormState();
}

class _AcademicYearFormState extends State<AcademicYearForm> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?['name']?.toString() ?? '');
  late final _start = TextEditingController(text: widget.initial?['start_date']?.toString() ?? '');
  late final _end = TextEditingController(text: widget.initial?['end_date']?.toString() ?? '');
  late bool _current = widget.initial?['is_current'] == true;

  @override
  void dispose() {
    _name.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  Future<void> _pick(TextEditingController c) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _parseDate(c.text) ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => c.text = _fmtDate(picked));
  }

  Widget _dateField(TextEditingController c, String label, String? Function(String?) validator) {
    return TextFormField(
      controller: c,
      keyboardType: TextInputType.datetime,
      decoration: InputDecoration(
        labelText: label,
        hintText: 'YYYY-MM-DD',
        prefixIcon: const Icon(Icons.calendar_month_outlined, size: 20),
        suffixIcon: IconButton(icon: const Icon(Icons.calendar_today, size: 18), onPressed: () => _pick(c)),
      ),
      validator: validator,
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return EduFlowFormSheet(
      title: editing ? 'Edit academic year' : 'Add academic year',
      subtitle: 'Set academic year session period and status',
      icon: Icons.calendar_month_outlined,
      body: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: _name,
              maxLength: 50,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. 2026-2027',
                prefixIcon: Icon(Icons.school_outlined, size: 20),
              ),
              validator: (v) => _requiredText(v, 'Enter a name'),
            ),
            const SizedBox(height: 14),
            _dateField(_start, 'Start date', (v) => _parseDate(v) == null ? 'Use YYYY-MM-DD' : null),
            const SizedBox(height: 14),
            _dateField(_end, 'End date', (v) {
              final e = _parseDate(v);
              if (e == null) return 'Use YYYY-MM-DD';
              final s = _parseDate(_start.text);
              if (s != null && e.isBefore(s)) return 'End must not be before start';
              return null;
            }),
            const SizedBox(height: 14),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Current year'),
              value: _current,
              onChanged: (v) => setState(() => _current = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'start_date': _start.text.trim(),
              'end_date': _end.text.trim(),
              'is_current': _current,
            });
          },
          child: Text(editing ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}

const shiftTypes = ['regular', 'morning', 'afternoon', 'evening', 'weekend', 'crash_batch'];

String shiftTypeLabel(String t) => t == 'crash_batch' ? 'Crash batch' : '${t[0].toUpperCase()}${t.substring(1)}';

/// Add or edit a shift. Times are typed as 24-hour HH:MM.
Future<Map<String, dynamic>?> showShiftForm(BuildContext context, {Map<String, dynamic>? initial}) {
  return showEduFlowModal<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => ShiftForm(initial: initial),
  );
}

class ShiftForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  const ShiftForm({super.key, this.initial});

  @override
  State<ShiftForm> createState() => _ShiftFormState();
}

class _ShiftFormState extends State<ShiftForm> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?['name']?.toString() ?? '');
  late final _code = TextEditingController(text: widget.initial?['code']?.toString() ?? '');
  late final _start = TextEditingController(text: widget.initial?['start_time']?.toString() ?? '');
  late final _end = TextEditingController(text: widget.initial?['end_time']?.toString() ?? '');
  late String _type = shiftTypes.contains(widget.initial?['shift_type']) ? widget.initial!['shift_type'] : 'regular';

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return EduFlowFormSheet(
      title: editing ? 'Edit shift' : 'Add shift',
      subtitle: 'Define operational shift schedule and hours',
      icon: Icons.access_time_filled_rounded,
      body: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. Morning Shift',
                prefixIcon: Icon(Icons.title_rounded, size: 20),
              ),
              validator: (v) => _requiredText(v, 'Enter a name'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Code (optional)',
                hintText: 'e.g. MS-01',
                prefixIcon: Icon(Icons.tag_rounded, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: _type,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Type',
                prefixIcon: Icon(Icons.category_outlined, size: 20),
              ),
              items: [for (final t in shiftTypes) DropdownMenuItem(value: t, child: Text(shiftTypeLabel(t)))],
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _start,
              keyboardType: TextInputType.datetime,
              decoration: const InputDecoration(
                labelText: 'Start time',
                hintText: 'HH:MM (24-hour)',
                prefixIcon: Icon(Icons.access_time_rounded, size: 20),
              ),
              validator: (v) => parseClock(v) == null ? 'Use HH:MM, 24-hour' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _end,
              keyboardType: TextInputType.datetime,
              decoration: const InputDecoration(
                labelText: 'End time',
                hintText: 'HH:MM (24-hour)',
                prefixIcon: Icon(Icons.timer_off_outlined, size: 20),
              ),
              validator: (v) {
                final e = parseClock(v);
                if (e == null) return 'Use HH:MM, 24-hour';
                final s = parseClock(_start.text);
                if (s != null && e <= s) return 'End must be after start';
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'code': _code.text.trim().isEmpty ? null : _code.text.trim(),
              'shift_type': _type,
              'start_time': _start.text.trim(),
              'end_time': _end.text.trim(),
            });
          },
          child: Text(editing ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}
