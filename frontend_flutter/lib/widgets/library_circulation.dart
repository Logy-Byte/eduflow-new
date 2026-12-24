import '../core/responsive_layout.dart';
import 'student_form_controls.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_date_picker.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'academic_page.dart';
import 'module_directory_row.dart';
import 'service_directory_controls.dart';
import 'eduflow_paginator.dart';
import 'eduflow_module_scaffold.dart';
import 'package:intl/intl.dart';

String _date(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Older active-loan responses may omit status; explicit return state/date
/// always wins. Never offer a return on an already-completed loan.
bool isActiveLibraryLoan(Map<dynamic, dynamic> issue) {
  final status = issue['status']?.toString().trim().toLowerCase();
  final returned =
      issue['returned_at'] ?? issue['return_date'] ?? issue['returned_date'];
  return (returned == null || '$returned'.trim().isEmpty) &&
      (status == null ||
          status.isEmpty ||
          status == 'issued' ||
          status == 'borrowed' ||
          status == 'overdue' ||
          status == 'checked_out' ||
          status == 'outstanding' ||
          status == 'active');
}

String _borrowerLabel(Map<dynamic, dynamic> person) {
  final name = person['full_name'] ?? person['name'] ?? 'Borrower';
  final rawClass = person['class_name'] ?? person['class'];
  final className = rawClass is Map ? rawClass['name'] : rawClass;
  final roll = person['roll_number'] ?? person['roll_no'];
  final values = [
    if (className != null && '$className'.trim().isNotEmpty) '$className',
    if (roll != null && '$roll'.trim().isNotEmpty) 'Roll $roll'
  ];
  return values.isEmpty ? '$name' : '$name · ${values.join(' · ')}';
}

/// Choose who borrows a book and the due date. Returns {user_id, due_date}
/// or null if cancelled. [people] items need `user_id` and `full_name`.
Future<Map<String, dynamic>?> showIssueBookForm(
  BuildContext context, {
  required String bookTitle,
  required List<dynamic> people,
  DateTime? today,
}) {
  return showEduFlowForm<Map<String, dynamic>>(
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
    return EduFlowDirtyGuard(
        dirty: _userId != null ||
            _date(_due) != _date(widget.today.add(const Duration(days: 14))),
        child: EduFlowFormSheet(
          title: 'Issue "${widget.bookTitle}"',
          subtitle: 'Assign book loan to student or teacher with due date',
          icon: Icons.book_online_outlined,
          body: Form(
            key: _key,
            autovalidateMode: AutovalidateMode.onUnfocus,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                EduFlowSearchSelect<int>(
                  value: _userId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Borrower', required: true),
                    prefixIcon:
                        EduFlowIcon(Icons.person_outline_rounded, size: 20),
                  ),
                  items: widget.people
                      .map((p) => DropdownMenuItem<int>(
                          value: p['user_id'] as int,
                          child: Text(_borrowerLabel(p))))
                      .toList(),
                  onChanged: (v) => setState(() => _userId = v),
                  validator: (v) => v == null ? 'Choose a borrower' : null,
                ),
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF1B242E)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF34404B)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    children: [
                      EduFlowIcon(
                        Icons.calendar_month_outlined,
                        size: 20,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Return Due Date',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withOpacity(0.6),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _date(_due),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Change due date',
                        icon: const EduFlowIcon(Icons.edit_calendar_outlined),
                        onPressed: () async {
                          final d = await showEduFlowDatePicker(
                            context: context,
                            initialDate: _due,
                            firstDate: widget.today,
                            lastDate:
                                widget.today.add(const Duration(days: 365)),
                          );
                          if (d != null && mounted) setState(() => _due = d);
                        },
                      ),
                    ],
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
              icon: const EduFlowIcon(Icons.book_online_outlined),
              onPressed: _userId == null
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      Navigator.pop(context,
                          {'user_id': _userId, 'due_date': _date(_due)});
                    },
              label: const Text('Issue'),
            ),
          ],
        ));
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
  return showEduFlowForm<double>(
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
    return EduFlowDirtyGuard(
        dirty: _amount.text.isNotEmpty,
        child: EduFlowFormSheet(
          title: widget.title,
          subtitle:
              'This book is overdue. Enter collected fine, or 0 for none.',
          icon: Icons.payments_outlined,
          body: Form(
            key: _key,
            onChanged: () => setState(() {}),
            autovalidateMode: AutovalidateMode.onUnfocus,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Fine amount', required: true),
                    hintText: 'e.g. 10 or 0',
                    prefixIcon:
                        EduFlowIcon(Icons.currency_rupee_rounded, size: 20),
                  ),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    return (n == null || !n.isFinite || n < 0)
                        ? 'Enter 0 or more'
                        : null;
                  },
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
              icon: const EduFlowIcon(Icons.assignment_return_outlined),
              onPressed: () {
                if (!_key.currentState!.validate()) return;
                Navigator.pop(context, double.parse(_amount.text.trim()));
              },
              label: const Text('Return book'),
            ),
          ],
        ));
  }
}

String _shortDue(dynamic value) {
  final parsed = DateTime.tryParse(value?.toString() ?? '');
  return parsed == null ? 'unknown' : DateFormat('d MMM').format(parsed);
}

/// Lists books that are out. Returns the chosen issue (to mark returned),
/// or null if closed. The caller asks for a fine when it is overdue.
Future<Map<String, dynamic>?> showReturnBookDialog(
  BuildContext context, {
  required List<dynamic> issues,
}) {
  var query = '';
  var page = 0;
  var pageSize = 20;
  return openAcademicPage<Map<String, dynamic>>(
      context,
      (routeCtx) => StatefulBuilder(builder: (ctx, setState) {
            final shown = filterServiceDirectory(
                    issues, query, ['book_title', 'user_name', 'due_date'])
                .whereType<Map>()
                .where(isActiveLibraryLoan)
                .toList();
            final activePage = page
                .clamp(0, shown.isEmpty ? 0 : (shown.length - 1) ~/ pageSize)
                .toInt();
            final rows =
                shown.skip(activePage * pageSize).take(pageSize).toList();
            Future<bool> confirmReturn(BuildContext source, Map issue) async {
              return await showDialog<bool>(
                      context: source,
                      builder: (dialogCtx) => AlertDialog(
                            title: const Text('Confirm book return'),
                            content: Text(
                                'Return “${issue['book_title'] ?? 'Book'}” from ${issue['user_name'] ?? 'this borrower'} to the library?'),
                            actions: [
                              TextButton(
                                  onPressed: () =>
                                      Navigator.pop(dialogCtx, false),
                                  child: const Text('Cancel')),
                              FilledButton.icon(
                                  onPressed: () =>
                                      Navigator.pop(dialogCtx, true),
                                  icon: const EduFlowIcon(
                                      Icons.assignment_return_outlined),
                                  label: const Text('Confirm return')),
                            ],
                          )) ==
                  true;
            }

            Future<void> open(Map i, Object identity) async {
              final picked = await openAcademicPage<bool>(
                  ctx,
                  (detailCtx) => AcademicPage(
                        title: (i['book_title'] ?? 'Book').toString(),
                        titleHeroTag: identity,
                        children: [
                          EduFlowModuleCard(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    EduFlowIcon(Icons.assignment_outlined,
                                        color: Theme.of(detailCtx)
                                            .colorScheme
                                            .primary),
                                    const SizedBox(width: 10),
                                    Expanded(
                                        child: Text('Active loan',
                                            style: Theme.of(detailCtx)
                                                .textTheme
                                                .titleMedium)),
                                  ]),
                                  const SizedBox(height: 16),
                                  AcademicFact(
                                      'Borrower',
                                      (i['user_name'] ?? 'Borrower')
                                          .toString()),
                                  const Divider(),
                                  AcademicFact(
                                      'Due date',
                                      (i['due_date'] ?? 'Not available')
                                          .toString()),
                                  const Divider(),
                                  AcademicFact(
                                      'Issued',
                                      (i['issued_at'] ??
                                              i['issue_date'] ??
                                              'Not available')
                                          .toString()),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (i['id'] != null)
                            Align(
                              alignment: Alignment.centerRight,
                              child: FilledButton.icon(
                                onPressed: () async {
                                  if (await confirmReturn(detailCtx, i) &&
                                      detailCtx.mounted) {
                                    Navigator.pop(detailCtx, true);
                                  }
                                },
                                icon: const EduFlowIcon(
                                    Icons.assignment_return_outlined),
                                label: const Text('Return'),
                              ),
                            ),
                        ],
                      ));
              if (picked == true && ctx.mounted)
                Navigator.pop(routeCtx, Map<String, dynamic>.from(i));
            }

            return Scaffold(
              appBar: AppBar(
                leading: EduFlowBackButton.maybe(ctx),
                title: const Text('Books out'),
              ),
              body: SafeArea(
                top: false,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: EduFlowResponsive.directoryMaxWidth),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ServiceDirectorySearch(
                              hint: 'Search loans…',
                              onChanged: (value) => setState(() {
                                    query = value;
                                    page = 0;
                                  })),
                          const SizedBox(height: 12),
                          Expanded(
                            child: EduFlowAdaptiveDirectoryList(
                              key: ValueKey((query, activePage, pageSize)),
                              itemCount: rows.length,
                              header: [
                                if (shown.isEmpty)
                                  Text(query.trim().isEmpty
                                      ? 'No books are out right now.'
                                      : 'No matching loans.'),
                              ],
                              footer: shown.length > 10
                                  ? EduFlowPaginator(
                                      totalItems: shown.length,
                                      page: activePage,
                                      pageSize: pageSize,
                                      onPageChanged: (n) =>
                                          setState(() => page = n),
                                      onPageSizeChanged: (n) => setState(() {
                                            pageSize = n;
                                            page = 0;
                                          }))
                                  : null,
                              itemBuilder: (context, index) {
                                final i = rows[index];
                                return ModuleDirectoryRow(
                                  title: (i['book_title'] ?? 'Book').toString(),
                                  caption:
                                      "${i['user_name'] ?? 'Borrower'} · due ${_shortDue(i['due_date'])}",
                                  icon: Icons.book_outlined,
                                  menuTooltip: 'Loan actions',
                                  onOpenWithIdentity: (identity) =>
                                      open(i, identity),
                                  actions: [
                                    if (i['id'] != null)
                                      ModuleDirectoryAction(
                                          Icons.assignment_return_outlined,
                                          'Return', () async {
                                        if (await confirmReturn(routeCtx, i) &&
                                            routeCtx.mounted) {
                                          Navigator.pop(routeCtx,
                                              Map<String, dynamic>.from(i));
                                        }
                                      })
                                  ],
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
          }));
}
