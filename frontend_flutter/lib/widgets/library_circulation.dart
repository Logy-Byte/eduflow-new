import 'package:flutter/material.dart';

String _date(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Choose who borrows a book and the due date. Returns {user_id, due_date}
/// or null if cancelled. [people] items need `user_id` and `full_name`.
Future<Map<String, dynamic>?> showIssueBookForm(
  BuildContext context, {
  required String bookTitle,
  required List<dynamic> people,
  DateTime? today,
}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _IssueForm(
        bookTitle: bookTitle, people: people, today: today ?? DateTime.now()),
  );
}

class _IssueForm extends StatefulWidget {
  final String bookTitle;
  final List<dynamic> people;
  final DateTime today;
  const _IssueForm(
      {required this.bookTitle, required this.people, required this.today});

  @override
  State<_IssueForm> createState() => _IssueFormState();
}

class _IssueFormState extends State<_IssueForm> {
  final _key = GlobalKey<FormState>();
  int? _userId;
  late DateTime _due = widget.today.add(const Duration(days: 14));

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Issue "${widget.bookTitle}"'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                value: _userId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Borrower'),
                items: widget.people
                    .map((p) => DropdownMenuItem<int>(
                        value: p['user_id'] as int,
                        child: Text('${p['full_name']}')))
                    .toList(),
                onChanged: (v) => setState(() => _userId = v),
                validator: (v) => v == null ? 'Choose a borrower' : null,
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Due date'),
                subtitle: Text(_date(_due)),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _due,
                    firstDate: widget.today,
                    lastDate: widget.today.add(const Duration(days: 365)),
                  );
                  if (d != null) setState(() => _due = d);
                },
              ),
            ],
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
            Navigator.pop(
                context, {'user_id': _userId, 'due_date': _date(_due)});
          },
          child: const Text('Issue'),
        ),
      ],
    );
  }
}

/// True when the due date (yyyy-mm-dd) is before [today]. An unreadable date
/// counts as overdue, so a fine is always asked for when unsure.
bool isOverdue(dynamic dueDate, DateTime today) {
  final d = DateTime.tryParse('${dueDate ?? ''}');
  if (d == null) return true;
  final t = DateTime(today.year, today.month, today.day);
  return DateTime(d.year, d.month, d.day).isBefore(t);
}

/// Staff must enter the fine for an overdue return; 0 is a deliberate entry.
/// Returns the amount, or null if cancelled.
Future<double?> showFineDialog(BuildContext context, {required String title}) {
  return showDialog<double>(
    context: context,
    builder: (ctx) => _FineDialog(title: title),
  );
}

class _FineDialog extends StatefulWidget {
  final String title;
  const _FineDialog({required this.title});

  @override
  State<_FineDialog> createState() => _FineDialogState();
}

class _FineDialogState extends State<_FineDialog> {
  final _key = GlobalKey<FormState>();
  final _amount = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('This book is overdue. Enter the fine, or 0 for none.'),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Fine amount'),
              validator: (v) {
                final n = double.tryParse((v ?? '').trim());
                return (n == null || n < 0) ? 'Enter 0 or more' : null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, double.parse(_amount.text.trim()));
          },
          child: const Text('Return book'),
        ),
      ],
    );
  }
}

/// Lists books that are out. Returns the chosen issue (to mark returned),
/// or null if closed. The caller asks for a fine when it is overdue.
Future<Map<String, dynamic>?> showReturnBookDialog(
  BuildContext context, {
  required List<dynamic> issues,
}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Books out'),
      content: SizedBox(
        width: 460,
        child: issues.isEmpty
            ? const Text('No books are out right now.')
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final i in issues)
                    ListTile(
                      title: Text('${i['book_title'] ?? 'Book'}'),
                      subtitle: Text(
                          '${i['user_name'] ?? 'Borrower'} • due ${i['due_date'] ?? '-'}'),
                      trailing: TextButton(
                        onPressed: () =>
                            Navigator.pop(ctx, Map<String, dynamic>.from(i as Map)),
                        child: const Text('Return'),
                      ),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
      ],
    ),
  );
}
