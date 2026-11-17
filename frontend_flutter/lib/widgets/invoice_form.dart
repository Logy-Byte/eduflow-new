import 'package:flutter/material.dart';

/// Create one fee invoice for a student. [students] items need `id` and
/// `full_name`. Returns the request body, or null if cancelled.
Future<Map<String, dynamic>?> showInvoiceForm(
  BuildContext context, {
  required List<dynamic> students,
}) {
  return showDialog<Map<String, dynamic>>(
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
    final d = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (d != null) {
      _due.text = '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New fee invoice'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _key,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  value: _studentId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Student *'),
                  items: [
                    for (final s in widget.students)
                      DropdownMenuItem<int>(
                          value: s['id'] as int, child: Text('${s['full_name']}')),
                  ],
                  onChanged: (v) => setState(() => _studentId = v),
                  validator: (v) => v == null ? 'Choose a student' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'Fee title *'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter a title' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Amount (INR) *'),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    return (n == null || n <= 0)
                        ? 'Enter an amount greater than zero'
                        : null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _due,
                  readOnly: true,
                  onTap: _pickDate,
                  decoration: const InputDecoration(
                      labelText: 'Due date *',
                      suffixIcon: Icon(Icons.calendar_today, size: 18)),
                  validator: (v) =>
                      (v ?? '').isEmpty ? 'Choose a due date' : null,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, {
              'student_id': _studentId,
              'title': _title.text.trim(),
              'total_amount': double.parse(_amount.text.trim()),
              'due_date': _due.text,
            });
          },
          child: const Text('Create invoice'),
        ),
      ],
    );
  }
}
