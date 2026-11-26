import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';

/// A student's answer for one assignment. Returns {content} or null.
Future<Map<String, dynamic>?> showSubmitWorkForm(
  BuildContext context, {
  required String title,
}) {
  final ctrl = TextEditingController();
  final key = GlobalKey<FormState>();
  return showEduFlowModal<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => EduFlowFormSheet(
      title: 'Submit: $title',
      subtitle: 'Type your completed assignment response or submission text',
      icon: Icons.upload_file_rounded,
      body: Form(
        key: key,
        child: TextFormField(
          controller: ctrl,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'Your answer *',
            hintText: 'Type your answer or paste submission link/text here...',
            prefixIcon: Icon(Icons.edit_note_rounded, size: 20),
          ),
          validator: (v) => (v ?? '').trim().isEmpty ? 'Write your answer first' : null,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: () {
            if (!key.currentState!.validate()) return;
            Navigator.pop(ctx, {'content': ctrl.text.trim()});
          },
          child: const Text('Submit'),
        ),
      ],
    ),
  );
}
