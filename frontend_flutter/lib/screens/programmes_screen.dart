import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';

import 'package:flutter/material.dart';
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
  bool _isLoading = true;
  List<dynamic> _programmes = [];
  final Map<int, List<dynamic>> _semesters = {};
  int? _expanded;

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
      if (_expanded != null) await _loadSemesters(_expanded!);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  Future<void> _loadSemesters(int id) async {
    try {
      final res = await ApiService().get('/programmes/$id/semesters');
      if (!mounted) return;
      setState(() {
        _semesters[id] = res is List ? res : [];
      });
    } catch (e) {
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
      builder: (ctx) => _ProgrammeDialog(existing: existing),
    );
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/programmes', values);
        _toast('Programme added');
      } else {
        await ApiService().put('/programmes/${existing['id']}', values);
        _toast('Programme saved');
      }
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _retire(Map<String, dynamic> programme) async {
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
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Retire'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().put('/programmes/${programme['id']}', {
        'is_active': false,
      });
      _toast('Programme retired');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage =
        auth.hasPermission('classes.manage') ||
        auth.hasPermission('settings.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Programmes',
      subtitle: 'Degrees, semester plans and linked cohorts',
      icon: Icons.school_rounded,
      onReload: _load,
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: () => _save(),
              icon: const Icon(Icons.add),
              label: const Text('Add programme'),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _programmes.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'No programmes yet. A programme is a degree: its name, how many semesters it runs, and the cohorts attached to each semester.',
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
              itemCount: _programmes.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final programme = _programmes[i] as Map<String, dynamic>;
                final id = programme['id'] as int;
                final open = _expanded == id;
                final semesters = _semesters[id] ?? [];
                return EduFlowModuleCard(
                  child: Column(
                    children: [
                      ListTile(
                        onTap: () async {
                          setState(() => _expanded = open ? null : id);
                          if (!open) await _loadSemesters(id);
                        },
                        leading: Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary
                                .withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.school_outlined,
                            size: 20,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        title: Text(
                          programme['name']?.toString() ?? 'Programme',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          [
                            if (programme['code'] != null)
                              programme['code'].toString(),
                            if (programme['degree_type'] != null)
                              programme['degree_type'].toString(),
                            '${programme['duration_semesters'] ?? 0} semesters',
                            '${programme['class_count'] ?? 0} cohort(s)',
                          ].join(' · '),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              open
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                            ),
                            if (canManage)
                              PopupMenuButton<String>(
                                tooltip: 'Programme actions',
                                padding: EdgeInsets.zero,
                                onSelected: (v) {
                                  if (v == 'edit') {
                                    _save(existing: programme);
                                  }
                                  if (v == 'retire') _retire(programme);
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Edit'),
                                  ),
                                  PopupMenuItem(
                                    value: 'retire',
                                    child: Text('Retire'),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                      if (open)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Divider(height: 1),
                              const SizedBox(height: 10),
                              if (semesters.isEmpty)
                                const Text(
                                  'Loading semesters…',
                                  style: TextStyle(fontSize: 12),
                                )
                              else
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: semesters.map((entry) {
                                    final sem = entry as Map<String, dynamic>;
                                    final set = sem['is_set_up'] == true;
                                    final classes = sem['classes'] is List
                                        ? sem['classes'] as List
                                        : [];
                                    final names = classes
                                        .map(
                                          (c) =>
                                              (c
                                                      as Map<
                                                        String,
                                                        dynamic
                                                      >)['name']
                                                  ?.toString() ??
                                              '',
                                        )
                                        .where((n) => n.isNotEmpty)
                                        .join(', ');
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: set
                                            ? Colors.green.withValues(
                                                alpha: 0.12,
                                              )
                                            : (isDark
                                                  ? Colors.white10
                                                  : Colors.black12),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        'Sem ${sem['semester_number']}'
                                        '${set ? ': $names' : ' · not set up'}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: set
                                              ? FontWeight.w600
                                              : FontWeight.normal,
                                          color: set
                                              ? Colors.green.shade800
                                              : (isDark
                                                    ? Colors.white54
                                                    : Colors.black45),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                            ],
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

class _ProgrammeDialog extends StatefulWidget {
  final Map<String, dynamic>? existing;
  const _ProgrammeDialog({this.existing});

  @override
  State<_ProgrammeDialog> createState() => _ProgrammeDialogState();
}

class _ProgrammeDialogState extends State<_ProgrammeDialog> {
  final _key = GlobalKey<FormState>();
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
    return AlertDialog(
      scrollable: true,
      title: Text(editing ? 'Edit programme' : 'Add programme'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Programme name',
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
                controller: _semesters,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'How many semesters',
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
              if (_code.text.trim().isNotEmpty) 'code': _code.text.trim(),
              if (_degree.text.trim().isNotEmpty)
                'degree_type': _degree.text.trim(),
              'duration_semesters': int.parse(_semesters.text.trim()),
            });
          },
          child: Text(editing ? 'Save' : 'Add programme'),
        ),
      ],
    );
  }
}
