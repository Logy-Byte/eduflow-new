import 'student_form_controls.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_date_picker.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';

/// Create one fee invoice for a student. [students] items need `id` and
/// `full_name`. Returns the request body, or null if cancelled.
Future<Map<String, dynamic>?> showInvoiceForm(
  BuildContext context, {
  required List<dynamic> students,
}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _InvoiceForm(students: students),
  );
}

class _InvoiceForm extends StatefulWidget {
  final List<dynamic> students;
  const _InvoiceForm({required this.students});

  @override
  State<_InvoiceForm> createState() => _InvoiceFormState();
}

class _InvoiceFormState extends State<_InvoiceForm> {
  final _key = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _due = TextEditingController();
  int? _studentId;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _due.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showEduFlowDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_due.text) ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (d != null && mounted) {
      setState(() => _due.text = '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowDirtyGuard(
        dirty: _studentId != null ||
            _title.text.isNotEmpty ||
            _amount.text.isNotEmpty ||
            _due.text.isNotEmpty,
        child: EduFlowFormSheet(
          title: 'New fee invoice',
          subtitle: 'Generate fee invoice and set due date for student',
          icon: Icons.receipt_long_rounded,
          body: Form(
            key: _key,
            onChanged: () => setState(() {}),
            autovalidateMode: AutovalidateMode.onUnfocus,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                EduFlowSearchSelect<int>(
                  value: _studentId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Student', required: true),
                    prefixIcon:
                        EduFlowIcon(Icons.person_outline_rounded, size: 20),
                  ),
                  items: [
                    for (final s in widget.students)
                      DropdownMenuItem<int>(
                          value: s['id'] as int,
                          child: Text('${s['full_name']}')),
                  ],
                  onChanged: (v) => setState(() => _studentId = v),
                  validator: (v) => v == null ? 'Choose a student' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _title,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Fee title', required: true),
                    hintText: 'e.g. Term 1 Tuition Fee',
                    prefixIcon: EduFlowIcon(Icons.title_rounded, size: 20),
                  ),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter a title' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Amount (INR)', required: true),
                    hintText: 'e.g. 5000',
                    prefixIcon:
                        EduFlowIcon(Icons.currency_rupee_rounded, size: 20),
                  ),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    return (n == null || !n.isFinite || n <= 0)
                        ? 'Enter an amount greater than zero'
                        : null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _due,
                  readOnly: true,
                  onTap: _pickDate,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Due date', required: true),
                    prefixIcon:
                        EduFlowIcon(Icons.calendar_month_outlined, size: 20),
                    suffixIcon: EduFlowIcon(Icons.calendar_today, size: 18),
                  ),
                  validator: (v) =>
                      (v ?? '').isEmpty ? 'Choose a due date' : null,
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
              icon: const EduFlowIcon(Icons.add_rounded),
              onPressed: _studentId == null ||
                      _title.text.trim().isEmpty ||
                      _due.text.isEmpty ||
                      (double.tryParse(_amount.text.trim())?.isFinite !=
                          true) ||
                      (double.tryParse(_amount.text.trim()) ?? 0) <= 0
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      Navigator.pop(context, {
                        'student_id': _studentId,
                        'title': _title.text.trim(),
                        'total_amount': double.parse(_amount.text.trim()),
                        'due_date': _due.text,
                      });
                    },
              label: const Text('Create invoice'),
            ),
          ],
        ));
  }
}
