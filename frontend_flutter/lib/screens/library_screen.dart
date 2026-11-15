import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../widgets/book_form.dart';
import '../widgets/library_circulation.dart';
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

  @override
  void initState() {
    super.initState();
    _loadBooks();
  }

  Future<void> _loadBooks() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/library/books', queryParams: {
        if (_search.isNotEmpty) 'search': _search,
      });
      setState(() {
        _books = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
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
      await ApiService().post('/library/issue', {'book_id': book['id'], ...data});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Book issued.')));
      _loadBooks();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  Future<void> _booksOut() async {
    try {
      final issues = await ApiService().get('/library/issues');
      if (!mounted) return;
      final issue = await showReturnBookDialog(context, issues: issues is List ? issues : []);
      if (issue == null) return;
      double fine = 0;
      if (isOverdue(issue['due_date'], DateTime.now())) {
        if (!mounted) return;
        final entered = await showFineDialog(context, title: 'Return "${issue['book_title'] ?? 'book'}"');
        if (entered == null) return;
        fine = entered;
      }
      await ApiService().post('/library/issues/${issue['id']}/return', {'fine_amount': fine});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Book returned.')));
      _loadBooks();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('library.manage');
    final canIssue = auth.hasPermission('library.issue');
    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _saveBook(),
              icon: const Icon(Icons.add),
              label: const Text('Add book'),
            )
          : null,
      appBar: AppBar(
        title: const Text('Library Catalog & Circulation',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (canIssue)
            TextButton.icon(
              onPressed: _booksOut,
              icon: const Icon(Icons.assignment_return_outlined),
              label: const Text('Books out'),
            ),
          const SizedBox(width: 12),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            TextField(
              decoration: InputDecoration(
                hintText: 'Search books by title, author, or ISBN...',
                prefixIcon: const Icon(Icons.search),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onChanged: (val) {
                _search = val;
                _loadBooks();
              },
            ),
            const SizedBox(height: 20),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _books.isEmpty
                      ? Center(
                          child: Text(_search.isEmpty && canManage
                              ? 'No books yet. Tap Add book to create one.'
                              : 'No books matching query.'))
                      : ListView.separated(
                          itemCount: _books.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final b = _books[i] as Map<String, dynamic>;
                            final avail = b['available_copies'] ?? 0;
                            return Card(
                              child: ListTile(
                                leading: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(Icons.book_outlined,
                                      color: Theme.of(context).colorScheme.primary),
                                ),
                                title: Text(b['title'] ?? '',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                    'Author: ${b['author']} • ISBN: ${b['isbn'] ?? 'N/A'} • Rack: ${b['rack_number'] ?? 'General'}'),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: avail > 0
                                            ? Colors.green.shade50
                                            : Colors.red.shade50,
                                        borderRadius: BorderRadius.circular(12),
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
                                        icon: const Icon(Icons.outbox_outlined),
                                        onPressed: () => _issueBook(b),
                                      ),
                                    if (canManage)
                                      PopupMenuButton<String>(
                                        tooltip: 'Book actions',
                                        padding: EdgeInsets.zero,
                                        onSelected: (v) => v == 'edit'
                                            ? _saveBook(existing: b)
                                            : _deleteBook(b),
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(
                                              value: 'edit',
                                              child: Text('Edit')),
                                          PopupMenuItem(
                                              value: 'delete',
                                              child: Text('Delete')),
                                        ],
                                      ),
                                  ],
                                ),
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
