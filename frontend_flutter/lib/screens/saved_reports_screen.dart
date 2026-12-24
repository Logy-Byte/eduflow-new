import '../core/responsive_layout.dart';
import '../widgets/eduflow_date_picker.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/eduflow_search_select.dart';
import '../widgets/eduflow_icon.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';

import 'package:flutter/material.dart';
import '../widgets/student_form_controls.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/save_text_file.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';

/// Saved reports: a set of filters a school uses often, kept by name, run with one click.
class SavedReportsScreen extends StatefulWidget {
  const SavedReportsScreen({super.key});

  @override
  State<SavedReportsScreen> createState() => _SavedReportsScreenState();
}

class _SavedReportsScreenState extends State<SavedReportsScreen> {
  static const _types = ['students', 'invoices', 'payments', 'attendance'];

  String _query = '';
  int _page = 0, _pageSize = 20;
  List<dynamic> get _shownReports => _reports
      .where((r) =>
          _query.trim().isEmpty ||
          (r is Map &&
              [r['name'], r['report_type']].any((v) =>
                  v
                      ?.toString()
                      .toLowerCase()
                      .contains(_query.trim().toLowerCase()) ==
                  true)))
      .toList();
  bool _isLoading = true;
  List<dynamic> _reports = [];
  List<dynamic> _classes = [];
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/saved-reports'),
        ApiService().get('/classes'),
      ]);
      if (!mounted) return;
      setState(() {
        _reports = results[0] is List ? results[0] as List : [];
        _classes = results[1] is List ? results[1] as List : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<void> _save({Map<String, dynamic>? existing}) async {
    final values = await showEduFlowModal<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _SavedReportDialog(
        existing: existing,
        types: _types,
        classes: _classes,
      ),
    );
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/saved-reports', values);
        _toast('Saved');
      } else {
        await ApiService().put('/saved-reports/${existing['id']}', values);
        _toast('Saved');
      }
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _run(Map<String, dynamic> report) async {
    if (_running) return;
    setState(() => _running = true);
    try {
      final csv = await ApiService().getText(
        '/saved-reports/${report['id']}/run',
      );
      final name = '${report['name'] ?? 'report'}'
          .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-')
          .toLowerCase();
      final stamp = DateTime.now().toIso8601String().split('T').first;
      final saved = await saveTextFile('$name-$stamp.csv', csv);
      if (!mounted) return;
      _toast('Saved $saved');
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _delete(Map<String, dynamic> report) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Delete this saved report?'),
        content: Text(
          'Delete "${report['name']}"? The data is untouched; only this saved set of filters goes away.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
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
      await ApiService().delete('/saved-reports/${report['id']}');
      _toast('Deleted');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  String _filtersText(dynamic filters) {
    if (filters is! Map || filters.isEmpty) return 'No filters';
    final descriptions = <String>[];
    for (final e in filters.entries) {
      if (e.value == null || e.value == '') continue;
      if (e.key == 'class_id') {
        final cls = _classes
            .whereType<Map>()
            .where((c) => '${c['id']}' == '${e.value}')
            .firstOrNull;
        descriptions.add('Class: ${cls == null ? 'Unavailable' : [
            cls['name'],
            cls['section']
          ].where((v) => v != null).join(' ')}');
      } else {
        final label = switch (e.key) {
          'start' => 'From',
          'end' => 'To',
          'voided' => 'Include voided payments',
          'method' => 'Payment method',
          'status' => 'Status',
          _ => e.key.toString().replaceAll('_', ' ')
        };
        descriptions.add(
            '$label: ${e.value is bool ? e.value == true ? 'Yes' : 'No' : e.value.toString().replaceAll('_', ' ')}');
      }
    }
    return descriptions.isEmpty ? 'No filters' : descriptions.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('reports.view') ||
        auth.hasPermission('settings.manage');
    final rows = _shownReports;
    final page =
        _page.clamp(0, rows.isEmpty ? 0 : (rows.length - 1) ~/ _pageSize);
    final pageRows = rows.skip(page * _pageSize).take(_pageSize).toList();
    return EduFlowModuleScaffold(
      maxContentWidth: EduFlowResponsive.directoryMaxWidth,
      title: 'Saved reports',
      subtitle: 'Reusable report filters and CSV exports',
      icon: Icons.table_view_rounded,
      onReload: _load,
      refreshEnabled: !_isLoading && !_running,
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: () => _save(),
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Save a view'),
            )
          : null,
      body: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            RoundedExpandableSearch(
              initiallyExpanded: true,
              hintText: 'Search saved reports…',
              tooltip: 'Search saved reports',
              onChanged: (q) => setState(() {
                _query = q;
                _page = 0;
              }),
            ),
            const SizedBox(height: 10),
            if (!_isLoading)
              Text('Records: ${(_shownReports).length}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            Expanded(
              child: _isLoading
                  ? const Center(child: EduFlowLoadingIndicator())
                  : _shownReports.isEmpty
                      ? ServiceDirectoryEmpty(
                          icon: Icons.table_view_rounded,
                          title: _query.trim().isNotEmpty
                              ? 'No matching records.'
                              : 'No saved reports yet.',
                          message: _query.trim().isEmpty
                              ? 'Save the filters you use every month — a class, a term, unpaid invoices — and run them with one click.'
                              : null,
                        )
                      : EduFlowModuleListView.separated(
                          adaptiveDirectory: true,
                          fullWidthTrailingItems: rows.length > 10 ? 1 : 0,
                          padding: EdgeInsets.zero,
                          key: ValueKey('saved-reports-page-$page-$_pageSize'),
                          itemCount:
                              pageRows.length + (rows.length > 10 ? 1 : 0),
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 4),
                          itemBuilder: (context, i) {
                            if (i == pageRows.length) {
                              return EduFlowPaginator(
                                totalItems: rows.length,
                                page: page,
                                pageSize: _pageSize,
                                onPageChanged: (v) => setState(() => _page = v),
                                onPageSizeChanged: (v) => setState(() {
                                  _pageSize = v;
                                  _page = 0;
                                }),
                              );
                            }
                            final report = pageRows[i] as Map<String, dynamic>;
                            final title =
                                report['name']?.toString() ?? 'Report';
                            final recordActions = <ModuleDirectoryAction>[
                              ModuleDirectoryAction(Icons.download_rounded,
                                  'CSV', () => _run(report),
                                  enabled: !_running),
                              if (canManage) ...[
                                ModuleDirectoryAction(Icons.edit_outlined,
                                    'Edit', () => _save(existing: report)),
                                ModuleDirectoryAction(Icons.delete_outline,
                                    'Delete', () => _delete(report),
                                    destructive: true),
                              ],
                            ];
                            void open([Object? identity]) =>
                                showReadOnlyRecord(context,
                                    titleHeroTag: identity,
                                    heading: 'Saved report details',
                                    title: title,
                                    icon: Icons.table_view_rounded,
                                    fields: {
                                      'Report type': report['report_type'],
                                      'Visibility': report['is_shared'] == true
                                          ? 'Shared'
                                          : 'Private',
                                      'Filters':
                                          _filtersText(report['filters']),
                                    },
                                    actions: recordActions);
                            return ModuleDirectoryRow(
                              title: title,
                              icon: Icons.table_view_rounded,
                              caption:
                                  "${report['report_type'] ?? 'Report'} · ${report['is_shared'] == true ? 'Shared' : 'Private'}",
                              menuTooltip: 'Report actions',
                              onOpenWithIdentity: open,
                              actions: recordActions,
                            );
                          },
                        ),
            ),
          ])),
    );
  }
}

class _SavedReportDialog extends StatefulWidget {
  final Map<String, dynamic>? existing;
  final List<String> types;
  final List<dynamic> classes;

  const _SavedReportDialog({
    this.existing,
    required this.types,
    required this.classes,
  });

  @override
  State<_SavedReportDialog> createState() => _SavedReportDialogState();
}

class _SavedReportDialogState extends State<_SavedReportDialog> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.existing?['name']?.toString() ?? '',
  );
  late final _status = TextEditingController(
    text: widget.existing?['filters']?['status']?.toString() ?? '',
  );
  late final _method = TextEditingController(
    text: widget.existing?['filters']?['method']?.toString() ?? '',
  );
  late String _type = widget.existing?['report_type']?.toString() ?? 'students';
  late int? _classId = widget.existing?['filters']?['class_id'] as int?;
  late bool _voided = widget.existing?['filters']?['voided'] == true;
  late bool _shared = widget.existing?['is_shared'] == true;
  DateTime? _start;
  DateTime? _end;

  @override
  void initState() {
    super.initState();
    final filters = widget.existing?['filters'];
    if (filters is Map) {
      final start = filters['start']?.toString();
      final end = filters['end']?.toString();
      if (start != null) _start = DateTime.tryParse(start);
      if (end != null) _end = DateTime.tryParse(end);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _status.dispose();
    _method.dispose();
    super.dispose();
  }

  String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    final needsStatus = _type == 'invoices' || _type == 'students';
    final needsMethod = _type == 'payments';
    return EduFlowFormSheet(
      title: editing ? 'Edit saved report' : 'Save a report view',
      icon: Icons.bookmark_add_outlined,
      body: Form(
        key: _key,
        onChanged: () => setState(() {}),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _name,
                decoration: const InputDecoration(
                  label: StudentFormLabel('Name', required: true),
                  hintText: 'e.g. Class 8 unpaid invoices',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Give it a name' : null,
              ),
              const SizedBox(height: 12),
              EduFlowSearchSelect<String>(
                value: _type,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Report'),
                items: widget.types
                    .map(
                      (t) => DropdownMenuItem(
                        value: t,
                        child: Text(t[0].toUpperCase() + t.substring(1)),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _type = v ?? 'students'),
              ),
              const SizedBox(height: 12),
              EduFlowSearchSelect<int?>(
                value: _classId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Class (optional)',
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('All classes'),
                  ),
                  ...widget.classes.map((c) {
                    final klass = c as Map<String, dynamic>;
                    final name = klass['name']?.toString() ?? 'Class';
                    final section = klass['section']?.toString();
                    return DropdownMenuItem<int?>(
                      value: klass['id'] as int,
                      child: Text(
                        section == null || section.isEmpty
                            ? name
                            : '$name - $section',
                      ),
                    );
                  }),
                ],
                onChanged: (v) => setState(() => _classId = v),
              ),
              if (needsStatus) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _status,
                  decoration: const InputDecoration(
                    labelText: 'Status (optional)',
                    hintText: 'e.g. unpaid',
                  ),
                ),
              ],
              if (needsMethod) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _method,
                  decoration: const InputDecoration(
                    labelText: 'Payment method (optional)',
                    hintText: 'e.g. cash',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showEduFlowDatePicker(
                          context: context,
                          initialDate: _start ?? DateTime.now(),
                          firstDate: DateTime(2000),
                          lastDate: _end ?? DateTime(2100),
                        );
                        if (picked != null) setState(() => _start = picked);
                      },
                      icon: const EduFlowIcon(Icons.event_rounded, size: 16),
                      label: Text(
                        _start == null ? 'From date' : _date(_start!),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showEduFlowDatePicker(
                          context: context,
                          initialDate: _end ?? DateTime.now(),
                          firstDate: _start ?? DateTime(2000),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) setState(() => _end = picked);
                      },
                      icon: const EduFlowIcon(Icons.event_rounded, size: 16),
                      label: Text(_end == null ? 'To date' : _date(_end!)),
                    ),
                  ),
                ],
              ),
              if (needsMethod)
                CheckboxListTile(
                  value: _voided,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (v) => setState(() => _voided = v ?? false),
                  title: const Text(
                    'Include voided payments',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              CheckboxListTile(
                value: _shared,
                contentPadding: EdgeInsets.zero,
                onChanged: (v) => setState(() => _shared = v ?? false),
                title: const Text(
                  'Share with other staff',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          icon: const EduFlowIcon(Icons.save_outlined),
          onPressed: _name.text.trim().isEmpty ||
                  (_start != null && _end != null && _end!.isBefore(_start!))
              ? null
              : () {
                  if (!_key.currentState!.validate()) return;
                  Navigator.pop(context, {
                    'name': _name.text.trim(),
                    'report_type': _type,
                    'is_shared': _shared,
                    'filters': {
                      if (_classId != null) 'class_id': _classId,
                      if (needsStatus && _status.text.trim().isNotEmpty)
                        'status': _status.text.trim(),
                      if (needsMethod && _method.text.trim().isNotEmpty)
                        'method': _method.text.trim(),
                      if (_start != null) 'start': _date(_start!),
                      if (_end != null) 'end': _date(_end!),
                      if (needsMethod && _voided) 'voided': true,
                    },
                  });
                },
          label: Text(editing ? 'Save' : 'Save view'),
        ),
      ],
    );
  }
}
