import '../core/responsive_layout.dart';
import '../widgets/eduflow_record_title.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_pull_refresh.dart';
import '../widgets/eduflow_ui_components.dart';
import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_paginator.dart';
import 'dart:async';
import '../widgets/api_error_notice.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/app_shell.dart';
import '../widgets/eduflow_module_scaffold.dart';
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
  final _searchController = TextEditingController();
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
    _searchController.dispose();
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

  Future<bool> _saveBook({Map<String, dynamic>? existing}) async {
    if (!context.read<AuthProvider>().hasPermission('library.manage'))
      return false;
    final values = await showBookForm(context, initial: existing);
    if (values == null ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('library.manage'))
      return false;
    try {
      if (existing == null) {
        await ApiService().post('/library/books', values);
      } else {
        await ApiService().put('/library/books/${existing['id']}', values);
      }
      _toast(existing == null ? 'Book added' : 'Book saved');
      await _loadBooks();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _deleteBook(Map<String, dynamic> b) async {
    if (!context.read<AuthProvider>().hasPermission('library.manage'))
      return false;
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
            child: const EduFlowActionLabel(
                icon: Icons.delete_outline, label: 'Delete'),
          ),
        ],
      ),
    );
    if (ok != true ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('library.manage'))
      return false;
    try {
      await ApiService().delete('/library/books/${b['id']}');
      _toast('Book deleted');
      await _loadBooks();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _issueBook(Map<String, dynamic> book) async {
    if (!context.read<AuthProvider>().hasPermission('library.issue'))
      return false;
    try {
      final students = await ApiService().get('/students');
      final teachers = await ApiService().get('/teachers');
      if (!mounted) return false;
      final people = [
        ...(students is List ? students : []),
        ...(teachers is List ? teachers : []),
      ];
      final data = await showIssueBookForm(context,
          bookTitle: '${book['title']}', people: people);
      if (data == null ||
          !mounted ||
          !context.read<AuthProvider>().hasPermission('library.issue'))
        return false;
      await ApiService()
          .post('/library/issue', {'book_id': book['id'], ...data});
      if (!mounted) return false;
      _toast('Book issued.');
      await _loadBooks();
      return true;
    } catch (e) {
      if (mounted) {
        _toast(friendlyError(e));
      }
      return false;
    }
  }

  Future<void> _booksOut() async {
    if (!context.read<AuthProvider>().hasPermission('library.issue')) return;
    try {
      final issues = await ApiService().get('/library/issues');
      if (!mounted) return;
      final issue = await showReturnBookDialog(context,
          issues: issues is List ? issues : []);
      if (issue == null ||
          !isActiveLibraryLoan(issue) ||
          !mounted ||
          !context.read<AuthProvider>().hasPermission('library.issue')) return;
      double fine = 0;
      if (isOverdue(issue['due_date'], DateTime.now())) {
        if (!mounted) return;
        final entered = await showFineDialog(context,
            title: 'Return "${issue['book_title'] ?? 'book'}"');
        if (entered == null) return;
        fine = entered;
      }
      if (!mounted ||
          !context.read<AuthProvider>().hasPermission('library.issue')) return;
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
        titleHeroTag: book['id'] == null ? null : 'book-${book['id']}',
        metricLabel: 'Available copies',
        title: '${book['title'] ?? 'Book'}',
        icon: Icons.book_outlined,
        fields: {
          'Author': book['author'],
          'ISBN': book['isbn'],
          'Rack': book['rack_number'],
          'Available copies': book['available_copies'],
          'Total copies': book['total_copies']
        },
        canEdit: canManage && book['id'] != null,
        canDelete: canManage && book['id'] != null,
        onEdit: canManage && book['id'] != null
            ? () => _saveBook(existing: book)
            : null,
        onDelete:
            canManage && book['id'] != null ? () => _deleteBook(book) : null,
        actions: [
          if (context.read<AuthProvider>().hasPermission('library.issue') &&
              book['id'] != null &&
              (num.tryParse('${book['available_copies']}') ?? 0) > 0)
            ModuleDirectoryAction(Icons.outbox_outlined, 'Issue this book',
                () => _issueBook(book),
                runFromDetail: () => _issueBook(book)),
        ]);
    if (!mounted) return;
    if (action == RecordPageAction.edit) await _saveBook(existing: book);
    if (action == RecordPageAction.delete) await _deleteBook(book);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('library.manage');
    final canIssue = auth.hasPermission('library.issue');
    final inShell = context.findAncestorWidgetOfExactType<AppShell>() != null;
    final currentPage =
        _page.clamp(0, _books.isEmpty ? 0 : (_books.length - 1) ~/ _pageSize);
    final pageRows =
        _books.skip(currentPage * _pageSize).take(_pageSize).toList();
    return Scaffold(
      floatingActionButtonLocation: const EduFlowBoundedFabLocation(1120),
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: () => _saveBook(),
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add book'),
            )
          : null,
      appBar: inShell
          ? null
          : AppBar(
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
      body: EduFlowPullRefresh(
        onRefresh: () async {
          _searchDebounce?.cancel();
          await _loadBooks();
        },
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: EduFlowResponsive.directoryMaxWidth),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  RoundedExpandableSearch(
                    key: const ValueKey('library-search'),
                    controller: _searchController,
                    hintText: 'Title, author or ISBN',
                    tooltip: 'Search books',
                    initiallyExpanded: true,
                    onChanged: (value) {
                      _searchDebounce?.cancel();
                      ++_generation;
                      _search = value.trim();
                      _page = 0;
                      _searchDebounce =
                          Timer(const Duration(milliseconds: 260), () {
                        if (mounted) _loadBooks();
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  if (!_isLoading && _error == null)
                    Row(children: [
                      Expanded(
                          child: Text("${_books.length} catalog entries",
                              style: Theme.of(context).textTheme.labelLarge)),
                      if (inShell && canIssue)
                        TextButton.icon(
                          onPressed: _booksOut,
                          icon: const EduFlowIcon(
                              Icons.assignment_return_outlined),
                          label: const Text('Books out'),
                        ),
                    ]),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _isLoading
                        ? const Center(child: EduFlowLoadingIndicator())
                        : _error != null
                            ? ApiErrorNotice(
                                message: _error!, onRetry: _loadBooks)
                            : _books.isEmpty
                                ? Center(
                                    child: Text(_search.isEmpty && canManage
                                        ? 'No books yet. Tap Add book to create one.'
                                        : 'No books matching query.'))
                                : EduFlowAdaptiveDirectoryList(
                                    padding: EdgeInsets.only(
                                        bottom: AppShell.floatingFabPadding(
                                            context,
                                            hasFab: canManage)),
                                    key: ValueKey(
                                        'library-page-$currentPage-$_pageSize'),
                                    itemCount: pageRows.length,
                                    gap: 10,
                                    footer: _books.length <= 10
                                        ? null
                                        : EduFlowPaginator(
                                            totalItems: _books.length,
                                            page: currentPage,
                                            pageSize: _pageSize,
                                            onPageChanged: (v) =>
                                                setState(() => _page = v),
                                            onPageSizeChanged: (v) =>
                                                setState(() {
                                                  _pageSize = v;
                                                  _page = 0;
                                                })),
                                    itemBuilder: (context, i) {
                                      final b =
                                          pageRows[i] as Map<String, dynamic>;
                                      final avail = num.tryParse(
                                          '${b['available_copies'] ?? ''}');
                                      final canLend =
                                          avail != null && avail > 0;
                                      final total = num.tryParse(
                                          '${b['total_copies'] ?? ''}');
                                      return EduFlowCard(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 8),
                                        onTap: () => _bookDetails(b, canManage),
                                        child: Row(children: [
                                          CircleAvatar(
                                              radius: 20,
                                              backgroundColor: Theme.of(context)
                                                  .colorScheme
                                                  .primary
                                                  .withValues(alpha: .10),
                                              child: EduFlowIcon(
                                                  Icons.book_outlined,
                                                  size: 20,
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .primary)),
                                          const SizedBox(width: 10),
                                          Expanded(
                                              child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                EduFlowRecordTitle(
                                                    title:
                                                        '${b['title'] ?? 'Book'}',
                                                    tag: b['id'] == null
                                                        ? null
                                                        : 'book-${b['id']}',
                                                    maxLines: 2,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .titleSmall!
                                                        .copyWith(
                                                            fontWeight:
                                                                FontWeight
                                                                    .w700)),
                                                Text(
                                                    '${b['author'] ?? 'Author not recorded'}',
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodySmall,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis),
                                                EduFlowStatusBadge(
                                                    label: avail == null
                                                        ? 'Availability not recorded'
                                                        : total == null
                                                            ? '$avail Available'
                                                            : '$avail / $total Available',
                                                    textColor: canLend
                                                        ? Colors.green.shade700
                                                        : Theme.of(context)
                                                            .colorScheme
                                                            .error),
                                              ])),
                                          if (canManage ||
                                              (canIssue && canLend))
                                            PopupMenuButton<String>(
                                              tooltip: 'Book actions',
                                              icon: const EduFlowIcon(
                                                  Icons.more_vert_rounded,
                                                  size: 22),
                                              onSelected: (v) {
                                                if (v == 'edit')
                                                  _saveBook(existing: b);
                                                if (v == 'delete')
                                                  _deleteBook(b);
                                                if (v == 'issue') _issueBook(b);
                                              },
                                              itemBuilder: (_) => [
                                                if (canIssue && canLend)
                                                  const PopupMenuItem(
                                                      value: 'issue',
                                                      child: EduFlowActionLabel(
                                                          icon: Icons
                                                              .outbox_outlined,
                                                          label:
                                                              'Issue this book')),
                                                if (canManage) ...[
                                                  const PopupMenuItem(
                                                      value: 'edit',
                                                      child: EduFlowActionLabel(
                                                          icon: Icons
                                                              .edit_outlined,
                                                          label: 'Edit')),
                                                  const PopupMenuItem(
                                                      value: 'delete',
                                                      child: EduFlowActionLabel(
                                                          icon: Icons
                                                              .delete_outline,
                                                          label: 'Delete')),
                                                ],
                                              ],
                                            )
                                          else
                                            const EduFlowIcon(
                                                Icons.chevron_right_rounded,
                                                size: 20),
                                        ]),
                                      );
                                    },
                                  ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
