import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';

/// Health and counselling records for one student: immunisations, allergies, clinic visits
/// and the notes staff must be trusted with.
class HealthRecordsScreen extends StatefulWidget {
  const HealthRecordsScreen({super.key});

  @override
  State<HealthRecordsScreen> createState() => _HealthRecordsScreenState();
}

class _HealthRecordsScreenState extends State<HealthRecordsScreen> {
  static const _kinds = [
    'immunisation',
    'allergy',
    'condition',
    'clinic_visit',
    'counselling',
    'note',
  ];

  List<dynamic> _students = [];
  Map<String, dynamic>? _student;
  List<dynamic> _records = [];
  bool _loadingStudents = true;
  bool _isLoading = false;
  String? _kindFilter;

  @override
  void initState() {
    super.initState();
    _loadStudents();
  }

  Future<void> _loadStudents() async {
    setState(() => _loadingStudents = true);
    try {
      final res = await ApiService().get('/students');
      if (!mounted) return;
      setState(() {
        _students = res is List ? res : [];
        _loadingStudents = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingStudents = false);
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<void> _load() async {
    final student = _student;
    if (student == null) return;
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get(
        '/health/students/${student['id']}',
        queryParams: {if (_kindFilter != null) 'kind': _kindFilter},
      );
      if (!mounted) return;
      setState(() {
        _records = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  Future<void> _add() async {
    final student = _student;
    if (student == null) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _HealthRecordDialog(kinds: _kinds),
    );
    if (values == null) return;
    try {
      await ApiService().post('/health/students/${student['id']}', values);
      _toast('Record added');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _delete(Map<String, dynamic> record) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Delete this record?'),
        content: Text(
            'Delete "${record['title']}"? Health records are part of the child\'s file; this cannot be undone and the deletion is recorded in the audit trail.'),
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
      await ApiService().delete('/health/records/${record['id']}');
      _toast('Record deleted');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  String _label(Map<String, dynamic> s) {
    final cls = s['class_name']?.toString();
    final name = s['full_name']?.toString() ?? 'Student';
    return cls == null || cls.isEmpty ? name : '$name · $cls';
  }

  static String _kindLabel(String kind) {
    switch (kind) {
      case 'clinic_visit':
        return 'Clinic visit';
      default:
        return kind.isEmpty ? kind : kind[0].toUpperCase() + kind.substring(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Health records',
      subtitle: 'Student health history and school clinic notes',
      icon: Icons.health_and_safety_outlined,
      onReload: _student == null ? null : _load,
      floatingActionButton: canManage && _student != null
          ? EduFlowAdaptiveFab(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: const Text('Add record'),
            )
          : null,
      body: _loadingStudents
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: MediaQuery.sizeOf(context).width < 600
                            ? double.infinity
                            : 380,
                        child: Autocomplete<Map<String, dynamic>>(
                          displayStringForOption: _label,
                          optionsBuilder: (value) {
                            final query = value.text.trim().toLowerCase();
                            final all = _students
                                .map((s) => s as Map<String, dynamic>)
                                .toList();
                            if (query.isEmpty) return all.take(20);
                            return all
                                .where((s) =>
                                    _label(s).toLowerCase().contains(query))
                                .take(20);
                          },
                          onSelected: (s) {
                            setState(() => _student = s);
                            _load();
                          },
                          fieldViewBuilder:
                              (context, controller, focusNode, onSubmit) {
                            return TextField(
                              controller: controller,
                              focusNode: focusNode,
                              decoration: const InputDecoration(
                                labelText: 'Student',
                                hintText: 'Search by name or class',
                                isDense: true,
                                prefixIcon:
                                    Icon(Icons.person_search_rounded, size: 20),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      DropdownButton<String?>(
                        value: _kindFilter,
                        hint: const Text('All kinds'),
                        items: [
                          const DropdownMenuItem<String?>(
                              value: null, child: Text('All kinds')),
                          ..._kinds.map((k) => DropdownMenuItem<String?>(
                              value: k, child: Text(_kindLabel(k)))),
                        ],
                        onChanged: (v) {
                          setState(() => _kindFilter = v);
                          if (_student != null) _load();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: _student == null
                        ? Center(
                            child: Text(
                              'Pick a student to see their health record: immunisations, allergies, conditions, clinic visits and staff notes.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 13,
                                  color:
                                      isDark ? Colors.white60 : Colors.black54),
                            ),
                          )
                        : _isLoading
                            ? const Center(child: CircularProgressIndicator())
                            : _records.isEmpty
                                ? Center(
                                    child: Text(
                                      'No health record for this student yet.',
                                      style: TextStyle(
                                          fontSize: 13,
                                          color: isDark
                                              ? Colors.white60
                                              : Colors.black54),
                                    ),
                                  )
                                : ListView.separated(
                                    itemCount: _records.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 10),
                                    itemBuilder: (context, i) {
                                      final record =
                                          _records[i] as Map<String, dynamic>;
                                      final confidential =
                                          record['confidential'] == true;
                                      final followUp =
                                          record['follow_up_on']?.toString();
                                      final on = record['recorded_on']
                                          ?.toString()
                                          .split('T')
                                          .first;
                                      return EduFlowModuleCard(
                                        child: Padding(
                                          padding: const EdgeInsets.all(16),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 8,
                                                        vertical: 3),
                                                    decoration: BoxDecoration(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .primary
                                                          .withValues(
                                                              alpha: 0.10),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              10),
                                                    ),
                                                    child: Text(
                                                      _kindLabel(record['kind']
                                                              ?.toString() ??
                                                          ''),
                                                      style: TextStyle(
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          color:
                                                              Theme.of(context)
                                                                  .colorScheme
                                                                  .primary),
                                                    ),
                                                  ),
                                                  if (confidential) ...[
                                                    const SizedBox(width: 6),
                                                    Icon(Icons.lock_outline,
                                                        size: 14,
                                                        color: Colors
                                                            .orange.shade800),
                                                    const SizedBox(width: 4),
                                                    Text('Confidential',
                                                        style: TextStyle(
                                                            fontSize: 10,
                                                            color: Colors.orange
                                                                .shade800)),
                                                  ],
                                                  const Spacer(),
                                                  if (canManage)
                                                    PopupMenuButton<String>(
                                                      tooltip: 'Record actions',
                                                      padding: EdgeInsets.zero,
                                                      onSelected: (v) =>
                                                          v == 'delete'
                                                              ? _delete(record)
                                                              : null,
                                                      itemBuilder: (_) =>
                                                          const [
                                                        PopupMenuItem(
                                                            value: 'delete',
                                                            child:
                                                                Text('Delete')),
                                                      ],
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                  record['title']?.toString() ??
                                                      '',
                                                  style: const TextStyle(
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.bold)),
                                              if (record['details'] !=
                                                  null) ...[
                                                const SizedBox(height: 4),
                                                Text(
                                                    record['details']
                                                        .toString(),
                                                    style: TextStyle(
                                                        fontSize: 12,
                                                        color: isDark
                                                            ? Colors.white70
                                                            : Colors.black87)),
                                              ],
                                              const SizedBox(height: 6),
                                              Text(
                                                [
                                                  if (on != null) on,
                                                  if (followUp != null)
                                                    'Follow up $followUp',
                                                ].join(' · '),
                                                style: TextStyle(
                                                    fontSize: 11,
                                                    color: isDark
                                                        ? Colors.white54
                                                        : Colors.black45),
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

class _HealthRecordDialog extends StatefulWidget {
  final List<String> kinds;
  const _HealthRecordDialog({required this.kinds});

  @override
  State<_HealthRecordDialog> createState() => _HealthRecordDialogState();
}

class _HealthRecordDialogState extends State<_HealthRecordDialog> {
  final _key = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _details = TextEditingController();
  String _kind = 'note';
  DateTime? _recordedOn;
  DateTime? _followUpOn;
  bool _confidential = false;

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    super.dispose();
  }

  String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Add a health record'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _key,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  value: _kind,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Kind'),
                  items: widget.kinds
                      .map((k) => DropdownMenuItem(
                            value: k,
                            child: Text(k == 'clinic_visit'
                                ? 'Clinic visit'
                                : k[0].toUpperCase() + k.substring(1)),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() {
                    _kind = v ?? 'note';
                    if (_kind == 'counselling') _confidential = true;
                  }),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(
                      labelText: 'Title', hintText: 'e.g. Tetanus booster'),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Give the record a title'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _details,
                  maxLines: 3,
                  decoration: const InputDecoration(
                      labelText: 'Details (optional)',
                      hintText: 'What happened, what was given, what to watch'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _recordedOn ?? DateTime.now(),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            setState(() => _recordedOn = picked);
                          }
                        },
                        icon: const Icon(Icons.event_rounded, size: 16),
                        label: Text(_recordedOn == null
                            ? 'Recorded today'
                            : _date(_recordedOn!)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _followUpOn ??
                                DateTime.now().add(const Duration(days: 30)),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            setState(() => _followUpOn = picked);
                          }
                        },
                        icon: const Icon(Icons.update_rounded, size: 16),
                        label: Text(_followUpOn == null
                            ? 'Follow-up date'
                            : _date(_followUpOn!)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  value: _confidential,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (v) => setState(() => _confidential = v ?? false),
                  title: const Text('Confidential',
                      style: TextStyle(fontSize: 13)),
                  subtitle: const Text(
                    'Only staff who manage student records can see this note',
                    style: TextStyle(fontSize: 11),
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
              'kind': _kind,
              'title': _title.text.trim(),
              if (_details.text.trim().isNotEmpty)
                'details': _details.text.trim(),
              if (_recordedOn != null) 'recorded_on': _date(_recordedOn!),
              if (_followUpOn != null) 'follow_up_on': _date(_followUpOn!),
              'is_confidential': _confidential,
            });
          },
          child: const Text('Add record'),
        ),
      ],
    );
  }
}
