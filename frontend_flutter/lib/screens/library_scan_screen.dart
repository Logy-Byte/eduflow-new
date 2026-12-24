import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';

/// The issue desk with a scanner: scan the book, scan the member, issue or return.
///
/// A wedge scanner types the code and presses enter, so each field is a plain
/// text field that acts on submit - no mouse needed between two students.
class LibraryScanScreen extends StatefulWidget {
  const LibraryScanScreen({super.key});

  @override
  State<LibraryScanScreen> createState() => _LibraryScanScreenState();
}

class _LibraryScanScreenState extends State<LibraryScanScreen> {
  final _bookCode = TextEditingController();
  final _memberCode = TextEditingController();
  final _bookFocus = FocusNode();
  final _memberFocus = FocusNode();

  bool _busy = false;
  Map<String, dynamic>? _book;
  Map<String, dynamic>? _person;
  List<dynamic> _issues = [];
  int _dueDays = 14;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bookFocus.requestFocus());
  }

  @override
  void dispose() {
    _bookCode.dispose();
    _memberCode.dispose();
    _bookFocus.dispose();
    _memberFocus.dispose();
    super.dispose();
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<void> _scan(String code, {required bool book}) async {
    final value = code.trim();
    if (value.isEmpty) return;
    setState(() => _busy = true);
    try {
      final res = await ApiService().get('/library/scan', queryParams: {'code': value});
      if (!mounted) return;
      final data = res is Map<String, dynamic> ? res : <String, dynamic>{};
      setState(() {
        if (data['book'] is Map<String, dynamic>) {
          _book = data['book'] as Map<String, dynamic>;
        }
        if (data['person'] is Map<String, dynamic>) {
          _person = data['person'] as Map<String, dynamic>;
        }
        _issues = data['open_issues'] is List ? data['open_issues'] as List : [];
      });
      if (book && data['book'] == null) {
        _toast('That code is a person, not a book');
      }
      if (book) {
        _memberFocus.requestFocus();
      }
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _issue() async {
    final bookId = _book?['id'];
    final userId = _person?['user_id'];
    if (bookId == null || userId == null) {
      _toast('Scan the book and the member first');
      return;
    }
    setState(() => _busy = true);
    try {
      final due = DateTime.now().add(Duration(days: _dueDays));
      await ApiService().post('/library/issue', {
        'book_id': bookId,
        'user_id': userId,
        'due_date': due.toIso8601String().split('T').first,
      });
      if (!mounted) return;
      _toast('Issued until ${due.toIso8601String().split('T').first}');
      _resetForNext();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _return(Map<String, dynamic> issue) async {
    final fine = TextEditingController(text: '0');
    final amount = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Return ${issue['title'] ?? 'this book'}'),
        content: TextField(
          controller: fine,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
              labelText: 'Fine collected', prefixText: '₹ '),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, double.tryParse(fine.text.trim()) ?? 0),
            child: const Text('Return'),
          ),
        ],
      ),
    );
    if (amount == null) return;
    setState(() => _busy = true);
    try {
      await ApiService().post('/library/issues/${issue['issue_id']}/return',
          {'fine_amount': amount});
      if (!mounted) return;
      _toast('Returned');
      _resetForNext();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _resetForNext() {
    setState(() {
      _book = null;
      _person = null;
      _issues = [];
      _bookCode.clear();
      _memberCode.clear();
    });
    _bookFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canIssue = auth.hasPermission('library.issue');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Library scan desk',
      subtitle: 'Scan the book, scan the member, issue or return',
      icon: Icons.qr_code_scanner_rounded,
      onReload: _resetForNext,
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ListView(
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Scan',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _bookCode,
                      focusNode: _bookFocus,
                      enabled: canIssue,
                      textInputAction: TextInputAction.next,
                      autofocus: true,
                      inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
                      decoration: const InputDecoration(
                        labelText: 'Book code',
                        hintText: 'ISBN, or BK-<number>',
                        prefixIcon: Icon(Icons.menu_book_rounded),
                      ),
                      onSubmitted: (value) => _scan(value, book: true),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _memberCode,
                      focusNode: _memberFocus,
                      enabled: canIssue,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
                      decoration: const InputDecoration(
                        labelText: 'Member code',
                        hintText: 'Admission number, or employee code',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                      onSubmitted: (value) => _scan(value, book: false),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        DropdownButton<int>(
                          value: _dueDays,
                          items: const [7, 14, 21, 30]
                              .map((days) => DropdownMenuItem(
                                  value: days, child: Text('$days days')))
                              .toList(),
                          onChanged: (v) => setState(() => _dueDays = v ?? 14),
                        ),
                        FilledButton.icon(
                          onPressed: _busy || !canIssue ? null : _issue,
                          icon: const Icon(Icons.login_rounded, size: 18),
                          label: const Text('Issue'),
                        ),
                        TextButton.icon(
                          onPressed: _resetForNext,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Clear'),
                        ),
                      ],
                    ),
                    if (_busy) ...[
                      const SizedBox(height: 8),
                      const LinearProgressIndicator(),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('On the desk',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    if (_book == null && _person == null)
                      Text(
                        'Scan a book code and a member code. A scanner types the code and presses enter; the field acts on it, so a queue moves without a mouse.',
                        style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white60 : Colors.black54),
                      ),
                    if (_book != null)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.menu_book_rounded),
                        title: Text(_book!['title']?.toString() ?? 'Book',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text([
                          _book!['author']?.toString() ?? '',
                          '${_book!['available_copies'] ?? 0} of ${_book!['total_copies'] ?? 0} available',
                          if (_book!['rack_number'] != null)
                            'rack ${_book!['rack_number']}',
                        ].join(' · ')),
                      ),
                    if (_person != null)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.person_outline_rounded),
                        title: Text(_person!['name']?.toString() ?? 'Member',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text([
                          _person!['kind']?.toString() ?? '',
                          if (_person!['class_name'] != null)
                            _person!['class_name'].toString(),
                          '${_issues.length} book(s) out',
                        ].join(' · ')),
                      ),
                    if (_issues.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      const Text('Currently out',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      ..._issues.map((raw) {
                        final issue = raw as Map<String, dynamic>;
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            issue['overdue'] == true
                                ? Icons.warning_amber_rounded
                                : Icons.bookmark_border_rounded,
                            color: issue['overdue'] == true
                                ? Colors.red
                                : (isDark ? Colors.white54 : Colors.black45),
                          ),
                          title: Text(issue['title']?.toString() ?? 'Book',
                              style: const TextStyle(fontSize: 13)),
                          subtitle: Text(
                            'due ${issue['due_date']?.toString().split('T').first ?? ''}'
                            '${issue['overdue'] == true ? ' · overdue' : ''}',
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: TextButton(
                            onPressed:
                                _busy || !canIssue ? null : () => _return(issue),
                            child: const Text('Return'),
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
