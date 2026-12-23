import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';

import 'package:flutter/material.dart';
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
    final values = await showDialog<Map<String, dynamic>>(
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

  static String _filtersText(dynamic filters) {
    if (filters is! Map || filters.isEmpty) return 'No filters';
    return filters.entries
        .where((e) => e.value != null && e.value != '')
        .map((e) => '${e.key}: ${e.value}')
        .join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage =
        auth.hasPermission('reports.view') ||
        auth.hasPermission('settings.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Saved reports',
      subtitle: 'Reusable report filters and CSV exports',
      icon: Icons.table_view_rounded,
      onReload: _load,
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: () => _save(),
              icon: const Icon(Icons.add),
              label: const Text('Save a view'),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _reports.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'No saved reports yet. Save the filters you use every month — a class, a term, unpaid invoices — and run them with one click.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: _reports.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final report = _reports[i] as Map<String, dynamic>;
                return EduFlowModuleCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary
                                .withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.table_view_rounded,
                            size: 20,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        title: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              report['name']?.toString() ?? 'Report',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (report['is_shared'] == true) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Shared',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          '${report['report_type'] ?? ''} · ${_filtersText(report['filters'])}',
                        ),
                        trailing: canManage
                            ? PopupMenuButton<String>(
                                tooltip: 'Report actions',
                                padding: EdgeInsets.zero,
                                onSelected: (v) {
                                  if (v == 'edit') _save(existing: report);
                                  if (v == 'delete') _delete(report);
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Edit'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Delete'),
                                  ),
                                ],
                              )
                            : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _running ? null : () => _run(report),
                            icon: const Icon(Icons.download_rounded, size: 18),
                            label: const Text('CSV'),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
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
    return AlertDialog(
      scrollable: true,
      title: Text(editing ? 'Edit saved report' : 'Save a report view'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _key,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    hintText: 'e.g. Class 8 unpaid invoices',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Give it a name' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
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
                DropdownButtonFormField<int?>(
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
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _start ?? DateTime.now(),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) setState(() => _start = picked);
                        },
                        icon: const Icon(Icons.event_rounded, size: 16),
                        label: Text(
                          _start == null ? 'From date' : _date(_start!),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _end ?? DateTime.now(),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) setState(() => _end = picked);
                        },
                        icon: const Icon(Icons.event_rounded, size: 16),
                        label: Text(_end == null ? 'To date' : _date(_end!)),
                      ),
                    ),
                  ],
                ),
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
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'report_type': _type,
              'is_shared': _shared,
              'filters': {
                if (_classId != null) 'class_id': _classId,
                if (_status.text.trim().isNotEmpty)
                  'status': _status.text.trim(),
                if (_method.text.trim().isNotEmpty)
                  'method': _method.text.trim(),
                if (_start != null) 'start': _date(_start!),
                if (_end != null) 'end': _date(_end!),
                if (_voided) 'voided': true,
              },
            });
          },
          child: Text(editing ? 'Save' : 'Save view'),
        ),
      ],
    );
  }
}
