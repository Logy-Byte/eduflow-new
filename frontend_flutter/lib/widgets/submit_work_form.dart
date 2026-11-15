import 'package:flutter/material.dart';

/// A student's answer for one assignment. Returns {content} or null.
Future<Map<String, dynamic>?> showSubmitWorkForm(
  BuildContext context, {
  required String title,
}) {
  final ctrl = TextEditingController();
  final key = GlobalKey<FormState>();
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Submit: $title'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: key,
          child: TextFormField(
            controller: ctrl,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'Your answer *'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Write your answer first' : null,
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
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
