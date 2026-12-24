import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'student_form_controls.dart';

/// Add or edit a hostel block. Pass [initial] to edit.
Future<Map<String, dynamic>?> showHostelBlockForm(BuildContext context,
    {Map<String, dynamic>? initial}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _BlockForm(initial: initial),
  );
}

/// Add a room to a block, or correct its number and floor.
Future<Map<String, dynamic>?> showHostelRoomForm(BuildContext context,
    {Map<String, dynamic>? initial}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _RoomForm(initial: initial),
  );
}

/// Pick the student who takes a bed.
Future<Map<String, dynamic>?> showBedAllocationForm(
  BuildContext context, {
  required List<dynamic> students,
  required String bedLabel,
}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _BedForm(students: students, bedLabel: bedLabel),
  );
}

class _BlockForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  const _BlockForm({this.initial});

  @override
  State<_BlockForm> createState() => _BlockFormState();
}

class _BlockFormState extends State<_BlockForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.initial?['name']?.toString() ?? '');
  late String? _gender = widget.initial?['gender']?.toString();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return EduFlowDirtyGuard(
        dirty: _name.text != (widget.initial?['name']?.toString() ?? '') ||
            _gender != widget.initial?['gender']?.toString(),
        child: EduFlowFormSheet(
          title: editing ? 'Edit block' : 'Add block',
          subtitle: 'A hostel building, and who it houses',
          icon: Icons.apartment_rounded,
          body: Form(
            key: _key,
            onChanged: () => setState(() {}),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Block name', required: true),
                    hintText: 'e.g. Ganga Block',
                    prefixIcon: EduFlowIcon(Icons.apartment_rounded, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter a block name'
                      : null,
                ),
                const SizedBox(height: 14),
                EduFlowSearchSelect<String?>(
                  value: _gender,
                  decoration: const InputDecoration(
                    labelText: 'House type (optional)',
                    prefixIcon:
                        EduFlowIcon(Icons.people_outline_rounded, size: 20),
                  ),
                  items: const [
                    DropdownMenuItem<String?>(
                        value: null, child: Text('Not set')),
                    DropdownMenuItem<String?>(
                        value: 'boys', child: Text('Boys')),
                    DropdownMenuItem<String?>(
                        value: 'girls', child: Text('Girls')),
                    DropdownMenuItem<String?>(
                        value: 'mixed', child: Text('Mixed')),
                  ],
                  onChanged: (v) => setState(() => _gender = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              icon: EduFlowIcon(
                  editing ? Icons.save_outlined : Icons.add_rounded),
              onPressed: _name.text.trim().isEmpty
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      Navigator.pop(context, {
                        'name': _name.text.trim(),
                        'gender': _gender,
                      });
                    },
              label: Text(editing ? 'Save' : 'Add block'),
            ),
          ],
        ));
  }
}

class _RoomForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  const _RoomForm({this.initial});

  @override
  State<_RoomForm> createState() => _RoomFormState();
}

class _RoomFormState extends State<_RoomForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _number = TextEditingController(
      text: widget.initial?['room_number']?.toString() ?? '');
  late final TextEditingController _floor =
      TextEditingController(text: widget.initial?['floor']?.toString() ?? '');
  late final TextEditingController _capacity = TextEditingController(
      text: widget.initial?['capacity']?.toString() ?? '2');

  @override
  void dispose() {
    for (final c in [_number, _floor, _capacity]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    final n = int.tryParse(_capacity.text.trim());
    final valid = _number.text.trim().isNotEmpty &&
        (editing || (n != null && n >= 1 && n <= 20));
    return EduFlowDirtyGuard(
        dirty: _number.text !=
                (widget.initial?['room_number']?.toString() ?? '') ||
            _floor.text != (widget.initial?['floor']?.toString() ?? '') ||
            _capacity.text != (widget.initial?['capacity']?.toString() ?? '2'),
        child: EduFlowFormSheet(
          title: editing ? 'Edit room' : 'Add room',
          subtitle: editing
              ? 'The room number and floor. Its beds stay as they are.'
              : 'The room and its beds are created together',
          icon: Icons.meeting_room_rounded,
          body: Form(
            key: _key,
            onChanged: () => setState(() {}),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _number,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Room number', required: true),
                    hintText: 'e.g. 101',
                    prefixIcon: EduFlowIcon(Icons.tag_rounded, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter a room number'
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _floor,
                  decoration: const InputDecoration(
                    labelText: 'Floor (optional)',
                    hintText: 'e.g. First floor',
                    prefixIcon: EduFlowIcon(Icons.stairs_rounded, size: 20),
                  ),
                ),
                if (!editing) ...[
                  const SizedBox(height: 14),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: _capacity,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      label:
                          StudentFormLabel('Beds in the room', required: true),
                      hintText: 'e.g. 2',
                      prefixIcon: EduFlowIcon(Icons.bed_rounded, size: 20),
                    ),
                    validator: (v) {
                      final n = int.tryParse((v ?? '').trim());
                      return (n == null || n < 1 || n > 20)
                          ? 'Enter a bed count from 1 to 20'
                          : null;
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              icon: EduFlowIcon(
                  editing ? Icons.save_outlined : Icons.add_rounded),
              onPressed: !valid
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      final floor = _floor.text.trim();
                      Navigator.pop(context, {
                        'room_number': _number.text.trim(),
                        if (editing) 'floor': floor.isEmpty ? '' : floor,
                        if (!editing) 'floor': floor.isEmpty ? null : floor,
                        if (!editing)
                          'capacity': int.parse(_capacity.text.trim()),
                      });
                    },
              label: Text(editing ? 'Save' : 'Add room'),
            ),
          ],
        ));
  }
}

class _BedForm extends StatefulWidget {
  final List<dynamic> students;
  final String bedLabel;
  const _BedForm({required this.students, required this.bedLabel});

  @override
  State<_BedForm> createState() => _BedFormState();
}

class _BedFormState extends State<_BedForm> {
  final _key = GlobalKey<FormState>();
  Map<String, dynamic>? _student;

  String _label(Map<String, dynamic> s) {
    final cls = s['class_name']?.toString();
    final name = s['full_name']?.toString() ?? 'Student';
    return cls == null || cls.isEmpty ? name : '$name · $cls';
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowDirtyGuard(
        dirty: _student != null,
        child: EduFlowFormSheet(
          title: 'Allocate ${widget.bedLabel}',
          subtitle: 'A student in another bed is moved here, not duplicated',
          icon: Icons.bed_rounded,
          body: Form(
            key: _key,
            child: EduFlowSearchSelect<Map<String, dynamic>>(
              value: _student,
              decoration: const InputDecoration(
                label: StudentFormLabel('Student', required: true),
                prefixIcon: EduFlowIcon(Icons.person_search_rounded, size: 20),
              ),
              items: [
                for (final raw in widget.students)
                  DropdownMenuItem<Map<String, dynamic>>(
                    value: raw as Map<String, dynamic>,
                    child: Text(_label(raw)),
                  ),
              ],
              onChanged: (s) => setState(() => _student = s),
              validator: (v) => v == null ? 'Pick the student' : null,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              icon: const EduFlowIcon(Icons.bed_outlined),
              onPressed: _student == null
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      Navigator.pop(context, {'student_id': _student!['id']});
                    },
              label: const Text('Allocate'),
            ),
          ],
        ));
  }
}
