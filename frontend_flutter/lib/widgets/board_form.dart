import 'student_form_controls.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';

/// Edit the institution's board / affiliation. Returns the new text (1 to 100
/// characters), or null if cancelled.
Future<String?> showBoardForm(BuildContext context, {String? current}) {
  return showEduFlowForm<String>(
    context: context,
    builder: (_) => _BoardForm(current: current),
  );
}

class _BoardForm extends StatefulWidget {
  const _BoardForm({this.current});
  final String? current;
  @override
  State<_BoardForm> createState() => _BoardFormState();
}

class _BoardFormState extends State<_BoardForm> {
  late final ctrl = TextEditingController(text: widget.current ?? '');
  final formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext ctx) => EduFlowDirtyGuard(
      dirty: ctrl.text != (widget.current ?? ''),
      child: EduFlowFormSheet(
        onClose: () => Navigator.of(ctx).maybePop(),
        title: 'Board / affiliation',
        subtitle: 'Set institution educational board or university affiliation',
        icon: Icons.account_balance_outlined,
        body: Form(
          key: formKey,
          child: TextFormField(
            controller: ctrl,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              label: StudentFormLabel('Board or university', required: true),
              hintText: 'e.g. CBSE, ICSE, or State University',
              prefixIcon: EduFlowIcon(Icons.school_outlined, size: 20),
            ),
            autovalidateMode: AutovalidateMode.onUserInteraction,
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
            onPressed: () => Navigator.of(ctx).maybePop(),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(ctx, ctrl.text.trim());
            },
            child: const Text('Save'),
          ),
        ],
      ));
}
