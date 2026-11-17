import 'package:flutter/material.dart';

/// Add or edit a library book. Pass [initial] to edit. Returns the values to send,
/// or null if cancelled.
Future<Map<String, dynamic>?> showBookForm(BuildContext context,
    {Map<String, dynamic>? initial}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _BookForm(initial: initial),
  );
}

class _BookForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  const _BookForm({this.initial});

  @override
  State<_BookForm> createState() => _BookFormState();
}

class _BookFormState extends State<_BookForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _title =
      TextEditingController(text: widget.initial?['title']?.toString() ?? '');
  late final TextEditingController _author =
      TextEditingController(text: widget.initial?['author']?.toString() ?? '');
  late final TextEditingController _isbn =
      TextEditingController(text: widget.initial?['isbn']?.toString() ?? '');
  late final TextEditingController _category = TextEditingController(
      text: widget.initial?['category']?.toString() ?? '');
  late final TextEditingController _copies = TextEditingController(
      text: widget.initial?['total_copies']?.toString() ?? '');
  late final TextEditingController _rack = TextEditingController(
      text: widget.initial?['rack_number']?.toString() ?? '');

  @override
  void dispose() {
    for (final c in [_title, _author, _isbn, _category, _copies, _rack]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v, String message) =>
      (v == null || v.trim().isEmpty) ? message : null;

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return AlertDialog(
      title: Text(editing ? 'Edit book' : 'Add book'),
      content: Form(
        key: _key,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title'),
                validator: (v) => _required(v, 'Enter a title'),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _author,
                decoration: const InputDecoration(labelText: 'Author'),
                validator: (v) => _required(v, 'Enter an author'),
              ),
              const SizedBox(height: 14),
              TextFormField(
                  controller: _isbn,
                  decoration:
                      const InputDecoration(labelText: 'ISBN (optional)')),
              const SizedBox(height: 14),
              TextFormField(
                  controller: _category,
                  decoration:
                      const InputDecoration(labelText: 'Category (optional)')),
              const SizedBox(height: 14),
              TextFormField(
                controller: _copies,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Total copies'),
                validator: (v) {
                  final n = int.tryParse((v ?? '').trim());
                  return (n == null || n < 0 || n > 100000)
                      ? 'Enter a whole number from 0 to 100000'
                      : null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                  controller: _rack,
                  decoration:
                      const InputDecoration(labelText: 'Rack (optional)')),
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
            String? opt(TextEditingController c) =>
                c.text.trim().isEmpty ? null : c.text.trim();
            Navigator.pop(context, {
              'title': _title.text.trim(),
              'author': _author.text.trim(),
              'isbn': opt(_isbn),
              if (opt(_category) != null) 'category': opt(_category),
              'total_copies': int.parse(_copies.text.trim()),
              'rack_number': opt(_rack),
            });
          },
          child: Text(editing ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}
