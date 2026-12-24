import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'student_form_controls.dart';
import 'eduflow_ui_components.dart';

/// A grade band is a member of the scale's JSON band array, not a separate
/// server entity. The caller commits the complete validated scale.
Future<Map<String, dynamic>?> showGradeBandForm(BuildContext context,
    {Map<String, dynamic>? initial,
    required List<Map<String, dynamic>> otherBands}) {
  return showEduFlowForm<Map<String, dynamic>>(
      context: context,
      builder: (_) => _GradeBandForm(initial: initial, otherBands: otherBands));
}

class _GradeBandForm extends StatefulWidget {
  const _GradeBandForm({this.initial, required this.otherBands});
  final Map<String, dynamic>? initial;
  final List<Map<String, dynamic>> otherBands;
  @override
  State<_GradeBandForm> createState() => _GradeBandFormState();
}

class _GradeBandFormState extends State<_GradeBandForm> {
  final _key = GlobalKey<FormState>();
  late final _grade =
      TextEditingController(text: widget.initial?['grade']?.toString() ?? '');
  late final _min = TextEditingController(
      text: widget.initial?['min_percent']?.toString() ?? '');
  late final _max = TextEditingController(
      text: widget.initial?['max_percent']?.toString() ?? '');
  late final _points =
      TextEditingController(text: widget.initial?['points']?.toString() ?? '');
  bool _dirty = false;
  num? _percent(String value) {
    final n = num.tryParse(value.trim());
    return n != null && n.isFinite && n >= 0 && n <= 100 ? n : null;
  }

  String? get _error {
    final lo = _percent(_min.text), hi = _percent(_max.text);
    if (_grade.text.trim().isEmpty || _grade.text.trim().length > 10)
      return 'Enter a grade of 1–10 characters.';
    if (lo == null || hi == null || lo > hi)
      return 'Enter a valid percentage range.';
    final points = num.tryParse(_points.text.trim());
    if (_points.text.trim().isNotEmpty && (points == null || !points.isFinite))
      return 'Points must be a finite number.';
    for (final other in widget.otherBands) {
      final a = _percent('${other['min_percent']}'),
          b = _percent('${other['max_percent']}');
      if (a == null || b == null)
        return 'Existing scale contains an invalid band.';
      if (lo <= b && hi >= a)
        return 'This range overlaps grade ${other['grade']}.';
    }
    return null;
  }

  @override
  void dispose() {
    for (final c in [_grade, _min, _max, _points]) c.dispose();
    super.dispose();
  }

  Widget _field(TextEditingController controller, String label,
          {bool numeric = false, bool required = true}) =>
      TextFormField(
          controller: controller,
          keyboardType: numeric
              ? const TextInputType.numberWithOptions(
                  decimal: true, signed: true)
              : TextInputType.text,
          decoration: InputDecoration(
              label: StudentFormLabel(label, required: required)),
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (v) {
            if (controller == _grade)
              return _grade.text.trim().isEmpty ||
                      _grade.text.trim().length > 10
                  ? 'Use 1–10 characters'
                  : null;
            if (controller == _points) {
              final p = num.tryParse(_points.text.trim());
              return _points.text.trim().isNotEmpty &&
                      (p == null || !p.isFinite)
                  ? 'Enter a number'
                  : null;
            }
            return _percent(v ?? '') == null ? 'Enter 0 to 100' : null;
          });
  @override
  Widget build(BuildContext context) => EduFlowDirtyGuard(
      dirty: _dirty,
      child: EduFlowFormSheet(
        title: widget.initial == null ? 'Add grade band' : 'Edit grade band',
        onClose: () => Navigator.of(context).maybePop(),
        icon: Icons.workspace_premium_outlined,
        body: Form(
            key: _key,
            onChanged: () => setState(() => _dirty = true),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field(_grade, 'Grade'),
                  const SizedBox(height: 12),
                  _field(_min, 'From %', numeric: true),
                  const SizedBox(height: 12),
                  _field(_max, 'To %', numeric: true),
                  const SizedBox(height: 12),
                  _field(_points, 'Points (optional)',
                      numeric: true, required: false),
                  if (_dirty && _error != null)
                    Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(_error!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error))),
                ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: _error != null
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      Navigator.pop(context, {
                        'grade': _grade.text.trim(),
                        'min_percent': _percent(_min.text),
                        'max_percent': _percent(_max.text),
                        'points': num.tryParse(_points.text.trim())
                      });
                    },
              child: EduFlowActionLabel(
                  icon:
                      widget.initial == null ? Icons.add : Icons.save_outlined,
                  label: widget.initial == null ? 'Add band' : 'Save band'))
        ],
      ));
}
