import '../core/responsive_layout.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_icon.dart';
import '../widgets/app_shell.dart';
import '../widgets/eduflow_pull_refresh.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/read_only_record_page.dart';
import 'package:flutter/material.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/eduflow_search_select.dart';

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
  final _searchController = TextEditingController();

  int _page = 0, _pageSize = 20;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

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
    final classId = _classId;
    try {
      final classes =
          await ApiService().get('/classes').catchError((_) => const []);
      final rows = await ApiService().get('/admissions/missing', queryParams: {
        if (classId != null) 'class_id': classId,
      });
      if (!mounted || classId != _classId) return;
      setState(() {
        _classes = classes is List ? classes : const [];
        _rows = rows is List ? rows : const [];
        _loading = false;
      });
    } catch (e) {
      if (!mounted || classId != _classId) return;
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
      appBar: context.findAncestorWidgetOfExactType<AppShell>() != null
          ? null
          : AppBar(
              leading: EduFlowBackButton.maybe(context),
              title: const Text('Missing documents')),
      body: EduFlowPullRefresh(
        onRefresh: _load,
        enabled: !_loading,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: EduFlowResponsive.directoryMaxWidth),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                      child: RoundedExpandableSearch(
                          key: const ValueKey('documents-search'),
                          controller: _searchController,
                          initiallyExpanded: true,
                          hintText: 'Search missing documents',
                          tooltip: 'Search documents',
                          onChanged: (q) => setState(() {
                                _query = q;
                                _page = 0;
                              }))),
                  Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Align(
                          alignment: Alignment.centerLeft,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: EduFlowSearchSelect<int>(
                              value: _classId ?? 0,
                              decoration: const InputDecoration(
                                  labelText: 'Class',
                                  prefixIcon:
                                      EduFlowIcon(Icons.school_outlined)),
                              searchTitle: 'Search classes',
                              items: [
                                const DropdownMenuItem(
                                    value: 0, child: Text('All classes')),
                                for (final c in _classes.whereType<Map>())
                                  if (c['id'] is int)
                                    DropdownMenuItem<int>(
                                        value: c['id'] as int,
                                        child: Text([
                                          c['name'] ??
                                              c['class_name'] ??
                                              'Class',
                                          c['division'] ?? c['section'],
                                          c['campus_name']
                                        ]
                                            .where((v) =>
                                                v != null &&
                                                v.toString().trim().isNotEmpty)
                                            .join(' · '))),
                              ],
                              onChanged: (v) {
                                setState(() {
                                  _classId = v == 0 ? null : v;
                                  _page = 0;
                                });
                                _load();
                              },
                            ),
                          ))),
                  if (!_loading && _error == null)
                    Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                                '${shown.length} ${shown.length == 1 ? 'record' : 'records'} missing documents',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant)))),
                  Expanded(
                      child: _loading
                          ? const Center(child: EduFlowLoadingIndicator())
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
                                  : EduFlowModuleListView.separated(
                                      adaptiveDirectory: true,
                                      fullWidthTrailingItems:
                                          shown.length > 10 ? 1 : 0,
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 4, 16, 16),
                                      key: ValueKey(
                                          'missing-documents-page-$currentPage-$_pageSize'),
                                      itemCount: pageRows.length +
                                          (shown.length > 10 ? 1 : 0),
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
                                              onPageSizeChanged: (v) =>
                                                  setState(() {
                                                    _pageSize = v;
                                                    _page = 0;
                                                  }));
                                        final r =
                                            pageRows[i].cast<String, dynamic>();
                                        final missing =
                                            ((r['missing'] as List?) ??
                                                    const [])
                                                .map((v) => v.toString())
                                                .toList();
                                        final title =
                                            (r['student_name'] ?? 'Student')
                                                .toString();
                                        return ModuleDirectoryRow(
                                          title: title,
                                          icon: Icons.description_outlined,
                                          caption:
                                              '${(r['missing'] as List?)?.length ?? 0} missing document(s)',
                                          menuTooltip:
                                              'Document requirement actions',
                                          onOpenWithIdentity: (identity) =>
                                              showReadOnlyRecord(context,
                                                  titleHeroTag: identity,
                                                  heading:
                                                      'Document requirements',
                                                  title: title,
                                                  icon: Icons
                                                      .description_outlined,
                                                  fields: {
                                                    'Roll number':
                                                        r['roll_number'],
                                                    'Missing documents':
                                                        missing.length,
                                                  },
                                                  detailBuilder: (context) =>
                                                      Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            const Text(
                                                                'Outstanding checklist',
                                                                style: TextStyle(
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .bold)),
                                                            for (final name
                                                                in missing)
                                                              ListTile(
                                                                  contentPadding:
                                                                      EdgeInsets
                                                                          .zero,
                                                                  leading:
                                                                      const EduFlowIcon(
                                                                          Icons
                                                                              .pending_actions_outlined),
                                                                  title: Text(
                                                                      name),
                                                                  subtitle:
                                                                      const Text(
                                                                          'Missing')),
                                                          ])),
                                        );
                                      })),
                ]),
          ),
        ),
      ),
    );
  }
}
