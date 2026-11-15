import 'package:flutter/material.dart';

/// Edit the institution's board / affiliation. Returns the new text (1 to 100
/// characters), or null if cancelled.
Future<String?> showBoardForm(BuildContext context, {String? current}) {
  final ctrl = TextEditingController(text: current ?? '');
  final key = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Board / affiliation'),
      content: Form(
        key: key,
        child: TextFormField(
          controller: ctrl,
          decoration: const InputDecoration(
              labelText: 'Board or university',
              helperText: 'For example the board your school follows'),
          validator: (v) {
            final t = (v ?? '').trim();
            if (t.isEmpty) return 'Enter a board or affiliation';
            if (t.length > 100) return 'Keep it under 100 characters';
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!key.currentState!.validate()) return;
            Navigator.pop(ctx, ctrl.text.trim());
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
