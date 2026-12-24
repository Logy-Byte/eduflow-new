import 'student_form_controls.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';

/// A student's answer for one assignment. Returns {content} or null.
Future<Map<String, dynamic>?> showSubmitWorkForm(BuildContext context,
        {required String title}) =>
    showEduFlowForm<Map<String, dynamic>>(
        context: context, builder: (_) => _SubmitWorkForm(title: title));

class _SubmitWorkForm extends StatefulWidget {
  final String title;
  const _SubmitWorkForm({required this.title});
  @override
  State<_SubmitWorkForm> createState() => _SubmitWorkFormState();
}

class _SubmitWorkFormState extends State<_SubmitWorkForm> {
  final ctrl = TextEditingController();
  final key = GlobalKey<FormState>();
  bool _dirty = false;
  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EduFlowDirtyGuard(
      dirty: _dirty,
      child: EduFlowFormSheet(
        onClose: () => Navigator.of(context).maybePop(),
        title: 'Submit: ${widget.title}',
        icon: Icons.upload_file_rounded,
        body: Form(
            key: key,
            onChanged: () => setState(() => _dirty = true),
            child: TextFormField(
                controller: ctrl,
                maxLines: 6,
                decoration: const InputDecoration(
                    label: StudentFormLabel('Your answer', required: true),
                    hintText:
                        'Type your answer or paste submission link/text here...',
                    prefixIcon: EduFlowIcon(Icons.edit_note_rounded, size: 20)),
                autovalidateMode: AutovalidateMode.onUserInteraction,
                validator: (v) => (v ?? '').trim().isEmpty
                    ? 'Write your answer first'
                    : null)),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () {
                if (key.currentState!.validate())
                  Navigator.pop(context, {'content': ctrl.text.trim()});
              },
              child: const Text('Submit')),
        ],
      ));
}
