import 'student_form_controls.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';

/// Add or edit a library book. Pass [initial] to edit. Returns the values to send,
/// or null if cancelled.
Future<Map<String, dynamic>?> showBookForm(BuildContext context,
    {Map<String, dynamic>? initial}) {
  return showEduFlowForm<Map<String, dynamic>>(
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

  bool get _dirty => {
        'title': _title.text,
        'author': _author.text,
        'isbn': _isbn.text,
        'category': _category.text,
        'total_copies': _copies.text,
        'rack_number': _rack.text,
      }.entries.any((entry) =>
          entry.value != (widget.initial?[entry.key]?.toString() ?? ''));
  int get _minimumCopies {
    final total = int.tryParse('${widget.initial?['total_copies']}');
    final available = int.tryParse('${widget.initial?['available_copies']}');
    return total != null && available != null && total > available
        ? total - available
        : 0;
  }

  String? _validateCopies(String? value) {
    final n = int.tryParse((value ?? '').trim());
    if (n == null || n < 0 || n > 100000)
      return 'Enter a whole number from 0 to 100000';
    if (n < _minimumCopies)
      return 'At least $_minimumCopies copies currently on loan';
    return null;
  }

  bool get _valid =>
      _title.text.trim().isNotEmpty &&
      _author.text.trim().isNotEmpty &&
      _validateCopies(_copies.text) == null;
  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          title: editing ? 'Edit book' : 'Add book',
          subtitle: 'Catalog book into library archive and inventory',
          icon: Icons.menu_book_rounded,
          body: Form(
            key: _key,
            autovalidateMode: AutovalidateMode.onUnfocus,
            onChanged: () => setState(() {}),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _title,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Title', required: true),
                    hintText: 'e.g. Clean Code',
                    prefixIcon: EduFlowIcon(Icons.book_outlined, size: 20),
                  ),
                  validator: (v) => _required(v, 'Enter a title'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _author,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Author', required: true),
                    hintText: 'e.g. Robert C. Martin',
                    prefixIcon:
                        EduFlowIcon(Icons.person_outline_rounded, size: 20),
                  ),
                  validator: (v) => _required(v, 'Enter an author'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _isbn,
                  decoration: const InputDecoration(
                    labelText: 'ISBN (optional)',
                    hintText: 'e.g. 978-0132350884',
                    prefixIcon: EduFlowIcon(Icons.qr_code_rounded, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _category,
                  decoration: const InputDecoration(
                    labelText: 'Category (optional)',
                    hintText: 'e.g. Computer Science',
                    prefixIcon: EduFlowIcon(Icons.category_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _copies,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Total copies', required: true),
                    hintText: 'e.g. 5',
                    prefixIcon: EduFlowIcon(Icons.copy_rounded, size: 20),
                  ),
                  validator: _validateCopies,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _rack,
                  decoration: const InputDecoration(
                    labelText: 'Rack (optional)',
                    hintText: 'e.g. CS-04',
                    prefixIcon:
                        EduFlowIcon(Icons.inventory_2_outlined, size: 20),
                  ),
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
              icon: EduFlowIcon(
                  editing ? Icons.save_outlined : Icons.add_rounded),
              onPressed: !_valid
                  ? null
                  : () {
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
              label: Text(editing ? 'Save' : 'Add'),
            ),
          ],
        ));
  }
}
