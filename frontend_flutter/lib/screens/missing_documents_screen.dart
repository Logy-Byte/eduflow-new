import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/read_only_record_page.dart';
import 'package:flutter/material.dart';
import '../widgets/eduflow_ui_components.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/api_error_notice.dart';

/// Who is still missing which required admission document, filterable by class.
class MissingDocumentsScreen extends StatefulWidget {
  const MissingDocumentsScreen({super.key});

  @override
  State<MissingDocumentsScreen> createState() => _MissingDocumentsScreenState();
}

class _MissingDocumentsScreenState extends State<MissingDocumentsScreen> {
  bool _loading = true;
  String? _error;
  List<dynamic> _rows = [];
  List<dynamic> _classes = [];
  int? _classId;
  String _query = '';

  int _page = 0, _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final classes =
          await ApiService().get('/classes').catchError((_) => const []);
      final rows = await ApiService().get('/admissions/missing', queryParams: {
        if (_classId != null) 'class_id': _classId,
      });
      if (!mounted) return;
      setState(() {
        _classes = classes is List ? classes : const [];
        _rows = rows is List ? rows : const [];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final shown = _rows
        .whereType<Map>()
        .where((r) =>
            q.isEmpty ||
            [r['student_name'], r['roll_number'], r['missing']]
                .any((v) => v?.toString().toLowerCase().contains(q) == true))
        .toList();
    final currentPage =
        _page.clamp(0, shown.isEmpty ? 0 : (shown.length - 1) ~/ _pageSize);
    final pageRows =
        shown.skip(currentPage * _pageSize).take(_pageSize).toList();
    return Scaffold(
      appBar: AppBar(
          leading: EduFlowBackButton.maybe(context),
          title: const Text('Missing documents')),
      body: Column(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: EduFlowCard(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('Required documents',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  if (!_loading && _error == null)
                    Text('${_rows.length} student records missing documents',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant)),
                  const SizedBox(height: 10),
                  EduFlowSearchSelect<int?>(
                      initialValue: _classId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Filter by class',
                          border: OutlineInputBorder()),
                      items: [
                        const DropdownMenuItem<int?>(
                            value: null, child: Text('All classes')),
                        for (final c in _classes)
                          DropdownMenuItem<int?>(
                              value: (c is Map ? c['id'] : null) as int?,
                              child: Text(
                                  (c is Map ? (c['name'] ?? '') : '')
                                      .toString(),
                                  overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) {
                        setState(() {
                          _classId = v;
                          _page = 0;
                        });
                        _load();
                      }),
                ]))),
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: RoundedExpandableSearch(
                key: const ValueKey('documents-search'),
                initiallyExpanded: true,
                hintText: 'Search missing documents',
                tooltip: 'Search documents',
                onChanged: (q) => setState(() {
                      _query = q;
                      _page = 0;
                    }))),
        Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? ApiErrorNotice(message: _error!, onRetry: _load)
                    : shown.isEmpty
                        ? Center(
                            child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                    q.isEmpty
                                        ? 'Every student has every required document.'
                                        : 'No matching document records.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant))))
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            key: ValueKey(
                                'missing-documents-page-$currentPage-$_pageSize'),
                            itemCount:
                                pageRows.length + (shown.length > 10 ? 1 : 0),
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              if (i == pageRows.length)
                                return EduFlowPaginator(
                                    totalItems: shown.length,
                                    page: currentPage,
                                    pageSize: _pageSize,
                                    onPageChanged: (v) =>
                                        setState(() => _page = v),
                                    onPageSizeChanged: (v) => setState(() {
                                          _pageSize = v;
                                          _page = 0;
                                        }));
                              final r = pageRows[i].cast<String, dynamic>();
                              final missing =
                                  ((r['missing'] as List?) ?? const [])
                                      .join(', ');
                              return EduFlowCard(
                                  onTap: () => showReadOnlyRecord(context,
                                          heading: 'Document requirements',
                                          title:
                                              '${r['student_name'] ?? 'Student'}',
                                          icon: Icons.description_outlined,
                                          fields: {
                                            'Roll number': r['roll_number'],
                                            'Missing documents': missing
                                          }),
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        EduFlowIcon(Icons.description_outlined,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary),
                                        const SizedBox(width: 12),
                                        Expanded(
                                            child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                              Text(
                                                  (r['student_name'] ?? '')
                                                      .toString(),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleSmall
                                                      ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w700)),
                                              const SizedBox(height: 4),
                                              Text(
                                                  'Roll ${r['roll_number'] ?? '-'} · missing: $missing',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                          color:
                                                              Theme.of(context)
                                                                  .colorScheme
                                                                  .error))
                                            ]))
                                      ]));
                            })),
      ]),
    );
  }
}
