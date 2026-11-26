import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';

/// Edit the institution's board / affiliation. Returns the new text (1 to 100
/// characters), or null if cancelled.
Future<String?> showBoardForm(BuildContext context, {String? current}) {
  final ctrl = TextEditingController(text: current ?? '');
  final key = GlobalKey<FormState>();
  return showEduFlowModal<String>(
    context: context,
    builder: (ctx) => EduFlowFormSheet(
      title: 'Board / affiliation',
      subtitle: 'Set institution educational board or university affiliation',
      icon: Icons.account_balance_outlined,
      body: Form(
        key: key,
        child: TextFormField(
          controller: ctrl,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Board or university',
            hintText: 'e.g. CBSE, ICSE, or State University',
            prefixIcon: Icon(Icons.school_outlined, size: 20),
          ),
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
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        const SizedBox(width: 8),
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
