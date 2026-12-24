import '../core/responsive_layout.dart';
import '../widgets/eduflow_edit_guard.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/eduflow_icon.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';

import 'package:flutter/material.dart';
import '../widgets/student_form_controls.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';

/// Programmes for the college wing: the degree, its semesters, and which semesters
/// actually have a cohort set up.
class ProgrammesScreen extends StatefulWidget {
  const ProgrammesScreen({super.key});

  @override
  State<ProgrammesScreen> createState() => _ProgrammesScreenState();
}

class _ProgrammesScreenState extends State<ProgrammesScreen> {
  String _query = '';
  List<dynamic> get _shownProgrammes => _programmes
      .where((r) =>
          _query.trim().isEmpty ||
          (r is Map &&
              [r['name'], r['code'], r['degree_type']].any((v) =>
                  v
                      ?.toString()
                      .toLowerCase()
                      .contains(_query.trim().toLowerCase()) ==
                  true)))
      .toList();
  bool _isLoading = true;
  List<dynamic> _programmes = [];
  bool _openingProgramme = false;
  int _page = 0, _pageSize = 20;
  bool _mayManage() {
    final auth = context.read<AuthProvider>();
    return auth.hasPermission('classes.manage') ||
        auth.hasPermission('settings.manage');
  }

  List<ModuleDirectoryAction> _actions(Map<String, dynamic> programme) {
    final auth = context.read<AuthProvider>();
    if (!auth.hasPermission('classes.manage') &&
        !auth.hasPermission('settings.manage')) return [];
    return [
      ModuleDirectoryAction(
          Icons.edit_outlined, 'Edit', () => _save(existing: programme),
          runFromDetail: () => _save(existing: programme)),
      ModuleDirectoryAction(
          Icons.archive_outlined, 'Retire', () => _retire(programme),
          destructive: true, runFromDetail: () => _retire(programme)),
    ];
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/programmes');
      if (!mounted) return;
      setState(() {
        _programmes = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  Future<void> _openProgramme(Map<String, dynamic> programme,
      [Object? identity]) async {
    if (_openingProgramme) return;
    _openingProgramme = true;
    List<dynamic>? semesters;
    try {
      final res =
          await ApiService().get('/programmes/${programme['id']}/semesters');
      semesters = res is List ? res : [];
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      _openingProgramme = false;
    }
    if (!mounted) return;
    await showReadOnlyRecord(context,
        heading: 'Programme details',
        titleHeroTag: identity,
        title: programme['name']?.toString() ?? 'Programme',
        icon: Icons.school_outlined,
        actions: _actions(programme),
        fields: {
          'Code': programme['code'],
          'Degree type': programme['degree_type'],
          'Semesters': programme['duration_semesters'],
          'Cohorts': programme['class_count'],
          if (semesters == null)
            'Semester setup': 'Not available — reopen to retry',
          if (semesters != null && semesters.isEmpty)
            'Semester setup': 'No semester records returned',
          for (final sem in (semesters ?? []).whereType<Map>())
            'Semester ${sem['semester_number']}': sem['is_set_up'] == true
                ? (sem['classes'] is List
                    ? (sem['classes'] as List)
                        .whereType<Map>()
                        .map((c) => [c['name'], c['section']]
                            .where((n) =>
                                n != null && n.toString().trim().isNotEmpty)
                            .join(' · Section '))
                        .where((n) => n != null)
                        .join(', ')
                    : '')
                : 'Not set up',
        });
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<bool> _save({Map<String, dynamic>? existing}) async {
    final auth = context.read<AuthProvider>();
    if (!auth.hasPermission('classes.manage') &&
        !auth.hasPermission('settings.manage')) return false;
    final values = await showEduFlowModal<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _ProgrammeDialog(existing: existing),
    );
    if (values == null || !mounted || (!_mayManage())) return false;
    try {
      if (existing == null) {
        await ApiService().post('/programmes', values);
        _toast('Programme added');
      } else {
        await ApiService().put('/programmes/${existing['id']}', values);
        _toast('Programme saved');
      }
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _retire(Map<String, dynamic> programme) async {
    final auth = context.read<AuthProvider>();
    if (!auth.hasPermission('classes.manage') &&
        !auth.hasPermission('settings.manage')) return false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Retire this programme?'),
        content: Text(
          'Retire "${programme['name']}"? It stops showing in the list. Existing classes and students keep their records; nothing is deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              EduFlowIcon(Icons.archive_outlined),
              SizedBox(width: 8),
              Flexible(child: Text('Retire'))
            ]),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || (!_mayManage())) return false;
    try {
      await ApiService().put('/programmes/${programme['id']}', {
        'is_active': false,
      });
      _toast('Programme retired');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('classes.manage') ||
        auth.hasPermission('settings.manage');
    final shown = _shownProgrammes.whereType<Map<String, dynamic>>().toList();
    final page =
        _page.clamp(0, shown.isEmpty ? 0 : (shown.length - 1) ~/ _pageSize);
    final pageRows = shown.skip(page * _pageSize).take(_pageSize).toList();
    return EduFlowModuleScaffold(
      maxContentWidth: EduFlowResponsive.directoryMaxWidth,
      title: 'Programmes',
      subtitle: 'Degrees, semester plans and linked cohorts',
      icon: Icons.school_rounded,
      onReload: _load,
      refreshEnabled: !_isLoading && !_openingProgramme,
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: () => _save(),
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add programme'),
            )
          : null,
      body: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            RoundedExpandableSearch(
              initiallyExpanded: true,
              hintText: 'Search programmes…',
              tooltip: 'Search programmes',
              onChanged: (q) => setState(() {
                _query = q;
                _page = 0;
              }),
            ),
            const SizedBox(height: 10),
            if (!_isLoading)
              Text('Records: ${(_shownProgrammes).length}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            Expanded(
              child: _isLoading
                  ? const Center(child: EduFlowLoadingIndicator())
                  : _shownProgrammes.isEmpty
                      ? ServiceDirectoryEmpty(
                          icon: Icons.school_outlined,
                          title: _query.trim().isNotEmpty
                              ? 'No matching records.'
                              : 'No programmes yet.',
                          message: _query.trim().isEmpty
                              ? 'A programme is a degree: its name, how many semesters it runs, and the cohorts attached to each semester.'
                              : null,
                        )
                      : EduFlowModuleListView.separated(
                          adaptiveDirectory: true,
                          fullWidthTrailingItems: 1,
                          padding: EdgeInsets.zero,
                          itemCount: pageRows.length + 1,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 4),
                          itemBuilder: (context, i) {
                            if (i == pageRows.length)
                              return EduFlowPaginator(
                                totalItems: shown.length,
                                page: page,
                                pageSize: _pageSize,
                                onPageChanged: (p) => setState(() => _page = p),
                                onPageSizeChanged: (s) => setState(() {
                                  _pageSize = s;
                                  _page = 0;
                                }),
                              );
                            final programme = pageRows[i];
                            return ModuleDirectoryRow(
                              title:
                                  programme['name']?.toString() ?? 'Programme',
                              icon: Icons.school_outlined,
                              caption: [
                                programme['code'],
                                programme['degree_type']
                              ]
                                  .where((v) =>
                                      v != null && v.toString().isNotEmpty)
                                  .join(' · '),
                              menuTooltip: 'Programme actions',
                              onOpenWithIdentity: (identity) =>
                                  _openProgramme(programme, identity),
                              actions: _actions(programme),
                            );
                          },
                        ),
            ),
          ])),
    );
  }
}

class _ProgrammeDialog extends StatefulWidget {
  final Map<String, dynamic>? existing;
  const _ProgrammeDialog({this.existing});

  @override
  State<_ProgrammeDialog> createState() => _ProgrammeDialogState();
}

class _ProgrammeDialogState extends State<_ProgrammeDialog> {
  final _key = GlobalKey<FormState>();
  bool _dirty = false;
  bool get _valid {
    final n = int.tryParse(_semesters.text.trim());
    return _name.text.trim().isNotEmpty && n != null && n >= 1 && n <= 16;
  }

  late final _name = TextEditingController(
    text: widget.existing?['name']?.toString() ?? '',
  );
  late final _code = TextEditingController(
    text: widget.existing?['code']?.toString() ?? '',
  );
  late final _degree = TextEditingController(
    text: widget.existing?['degree_type']?.toString() ?? '',
  );
  late final _semesters = TextEditingController(
    text: widget.existing?['duration_semesters']?.toString() ?? '6',
  );

  @override
  void dispose() {
    for (final c in [_name, _code, _degree, _semesters]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          onClose: () => Navigator.of(context).maybePop(),
          title: editing ? 'Edit programme' : 'Add programme',
          icon: Icons.school_outlined,
          body: Form(
            key: _key,
            onChanged: () => setState(() => _dirty = true),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _name,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Programme name', required: true),
                    hintText: 'e.g. B.Sc Computer Science',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Name it' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _code,
                        decoration: const InputDecoration(
                          labelText: 'Code (optional)',
                          hintText: 'e.g. BSC-CS',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _degree,
                        decoration: const InputDecoration(
                          labelText: 'Degree (optional)',
                          hintText: 'e.g. B.Sc',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _semesters,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    label:
                        StudentFormLabel('How many semesters', required: true),
                    helperText: 'From 1 to 16',
                  ),
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    return (n == null || n < 1 || n > 16)
                        ? 'Enter 1 to 16'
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
            FilledButton(
              onPressed: !_valid
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      Navigator.pop(context, {
                        'name': _name.text.trim(),
                        if (_code.text.trim().isNotEmpty)
                          'code': _code.text.trim(),
                        if (_degree.text.trim().isNotEmpty)
                          'degree_type': _degree.text.trim(),
                        'duration_semesters': int.parse(_semesters.text.trim()),
                      });
                    },
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const EduFlowIcon(Icons.save_outlined, size: 18),
                const SizedBox(width: 8),
                Flexible(child: Text(editing ? 'Save' : 'Add programme'))
              ]),
            ),
          ],
        ));
  }
}
