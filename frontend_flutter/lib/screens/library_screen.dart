import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_paginator.dart';
import 'dart:async';
import '../widgets/api_error_notice.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../widgets/book_form.dart';
import '../widgets/library_circulation.dart';
import '../widgets/eduflow_toast.dart';
import '../core/friendly_error.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  List<dynamic> _books = [];
  bool _isLoading = true;
  String _search = '';
  String? _error;
  int _generation = 0;
  Timer? _searchDebounce;

  int _page = 0, _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _loadBooks();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadBooks() async {
    final generation = ++_generation;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ApiService().get('/library/books', queryParams: {
        if (_search.isNotEmpty) 'search': _search,
      });
      if (!mounted || generation != _generation) return;
      setState(() {
        _books = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _isLoading = false;
        _error = friendlyError(e);
      });
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    EduFlowToast.show(context, msg);
  }

  Future<void> _saveBook({Map<String, dynamic>? existing}) async {
    final values = await showBookForm(context, initial: existing);
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/library/books', values);
      } else {
        await ApiService().put('/library/books/${existing['id']}', values);
      }
      _toast(existing == null ? 'Book added' : 'Book saved');
      await _loadBooks();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _deleteBook(Map<String, dynamic> b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete book?'),
        content: Text(
            'Delete "${b['title']}"? This cannot be undone. It is blocked if the book has issue records.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().delete('/library/books/${b['id']}');
      _toast('Book deleted');
      await _loadBooks();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _issueBook(Map<String, dynamic> book) async {
    try {
      final students = await ApiService().get('/students');
      final teachers = await ApiService().get('/teachers');
      if (!mounted) return;
      final people = [
        ...(students is List ? students : []),
        ...(teachers is List ? teachers : []),
      ];
      final data = await showIssueBookForm(context,
          bookTitle: '${book['title']}', people: people);
      if (data == null) return;
      await ApiService()
          .post('/library/issue', {'book_id': book['id'], ...data});
      if (!mounted) return;
      _toast('Book issued.');
      _loadBooks();
    } catch (e) {
      if (mounted) {
        _toast(friendlyError(e));
      }
    }
  }

  Future<void> _booksOut() async {
    try {
      final issues = await ApiService().get('/library/issues');
      if (!mounted) return;
      final issue = await showReturnBookDialog(context,
          issues: issues is List ? issues : []);
      if (issue == null) return;
      double fine = 0;
      if (isOverdue(issue['due_date'], DateTime.now())) {
        if (!mounted) return;
        final entered = await showFineDialog(context,
            title: 'Return "${issue['book_title'] ?? 'book'}"');
        if (entered == null) return;
        fine = entered;
      }
      await ApiService()
          .post('/library/issues/${issue['id']}/return', {'fine_amount': fine});
      if (!mounted) return;
      _toast('Book returned.');
      _loadBooks();
    } catch (e) {
      if (mounted) {
        _toast(friendlyError(e));
      }
    }
  }

  Future<void> _bookDetails(Map<String, dynamic> book, bool canManage) async {
    final action = await showReadOnlyRecord(context,
        heading: 'Book details',
        title: '${book['title'] ?? 'Book'}',
        icon: Icons.book_outlined,
        fields: {
          'Author': book['author'],
          'ISBN': book['isbn'],
          'Rack': book['rack_number'],
          'Available copies': book['available_copies'],
          'Total copies': book['total_copies']
        },
        canEdit: canManage,
        canDelete: canManage);
    if (!mounted) return;
    if (action == RecordPageAction.edit) await _saveBook(existing: book);
    if (action == RecordPageAction.delete) await _deleteBook(book);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('library.manage');
    final canIssue = auth.hasPermission('library.issue');
    final currentPage =
        _page.clamp(0, _books.isEmpty ? 0 : (_books.length - 1) ~/ _pageSize);
    final pageRows =
        _books.skip(currentPage * _pageSize).take(_pageSize).toList();
    return Scaffold(
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: () => _saveBook(),
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add book'),
            )
          : null,
      appBar: AppBar(
        leading: EduFlowBackButton.maybe(context),
        title: const Text('Library',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (canIssue)
            TextButton.icon(
              onPressed: _booksOut,
              icon: const EduFlowIcon(Icons.assignment_return_outlined),
              label: const Text('Books out'),
            ),
          const SizedBox(width: 12),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            RoundedExpandableSearch(
              key: const ValueKey('library-search'),
              hintText: 'Title, author or ISBN',
              tooltip: 'Search books',
              initiallyExpanded: true,
              onChanged: (value) {
                _searchDebounce?.cancel();
                ++_generation;
                _search = value.trim();
                _page = 0;
                _searchDebounce = Timer(const Duration(milliseconds: 260), () {
                  if (mounted) _loadBooks();
                });
              },
            ),
            const SizedBox(height: 12),
            if (!_isLoading && _error == null)
              Align(
                  alignment: Alignment.centerLeft,
                  child: Text("${_books.length} catalog entries",
                      style: Theme.of(context).textTheme.labelLarge)),
            const SizedBox(height: 8),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? ApiErrorNotice(message: _error!, onRetry: _loadBooks)
                      : _books.isEmpty
                          ? Center(
                              child: Text(_search.isEmpty && canManage
                                  ? 'No books yet. Tap Add book to create one.'
                                  : 'No books matching query.'))
                          : ListView.separated(
                              padding: EdgeInsets.only(
                                  bottom: AppShell.floatingFabPadding(context,
                                      hasFab: canManage)),
                              key: ValueKey(
                                  'library-page-$currentPage-$_pageSize'),
                              itemCount: pageRows.length +
                                  (_books.length > 10 ? 1 : 0),
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, i) {
                                if (i == pageRows.length)
                                  return EduFlowPaginator(
                                      totalItems: _books.length,
                                      page: currentPage,
                                      pageSize: _pageSize,
                                      onPageChanged: (v) =>
                                          setState(() => _page = v),
                                      onPageSizeChanged: (v) => setState(() {
                                            _pageSize = v;
                                            _page = 0;
                                          }));
                                final b = pageRows[i] as Map<String, dynamic>;
                                final avail = b['available_copies'] ?? 0;
                                return Card(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      ListTile(
                                        leading: Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: EduFlowIcon(
                                              Icons.book_outlined,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary),
                                        ),
                                        onTap: () => _bookDetails(b, canManage),
                                        trailing: canManage
                                            ? PopupMenuButton<String>(
                                                tooltip: 'Book actions',
                                                icon: const EduFlowIcon(
                                                    Icons.more_vert,
                                                    size: 22),
                                                onSelected: (v) => v == 'edit'
                                                    ? _saveBook(existing: b)
                                                    : _deleteBook(b),
                                                itemBuilder: (_) => const [
                                                  PopupMenuItem(
                                                      value: 'edit',
                                                      child: Row(children: [
                                                        EduFlowIcon(
                                                            Icons.edit_outlined,
                                                            size: 18),
                                                        SizedBox(width: 8),
                                                        Text('Edit')
                                                      ])),
                                                  PopupMenuItem(
                                                      value: 'delete',
                                                      child: Row(children: [
                                                        EduFlowIcon(
                                                            Icons
                                                                .delete_outline_rounded,
                                                            size: 18),
                                                        SizedBox(width: 8),
                                                        Text('Delete')
                                                      ])),
                                                ],
                                              )
                                            : null,
                                        title: Text(b['title'] ?? '',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold)),
                                        subtitle: Text(
                                            'Author: ${b['author']} • ISBN: ${b['isbn'] ?? 'N/A'} • Rack: ${b['rack_number'] ?? 'General'}'),
                                      ),
                                      const Divider(height: 1),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 5),
                                        child: Wrap(
                                          spacing: 6,
                                          runSpacing: 2,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 4),
                                              decoration: BoxDecoration(
                                                color: avail > 0
                                                    ? Colors.green.shade50
                                                    : Colors.red.shade50,
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              child: Text(
                                                '$avail / ${b['total_copies']} Available',
                                                style: TextStyle(
                                                  color: avail > 0
                                                      ? Colors.green.shade800
                                                      : Colors.red.shade800,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ),
                                            if (canIssue && avail > 0)
                                              IconButton(
                                                tooltip: 'Issue this book',
                                                icon: const EduFlowIcon(
                                                    Icons.outbox_outlined),
                                                onPressed: () => _issueBook(b),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
