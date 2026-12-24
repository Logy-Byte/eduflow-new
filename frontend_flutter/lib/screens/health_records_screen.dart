import '../core/responsive_layout.dart';
import '../widgets/eduflow_record_title.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_spring_switch.dart';
import '../widgets/student_form_controls.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/eduflow_date_picker.dart';
import '../widgets/eduflow_ui_components.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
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
  const HealthRecordsScreen(
      {super.key,
      this.selectFirstStudent = false,
      this.initialStudent,
      this.titleHeroTag});
  final bool selectFirstStudent;
  final Map<String, dynamic>? initialStudent;
  final Object? titleHeroTag;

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
  int _requestGeneration = 0;
  String? _kindFilter;
  String _query = '';
  String _studentQuery = '';
  final _studentSearchController = TextEditingController();
  int _studentPage = 0, _studentPageSize = 10;
  List<dynamic> get _shownRecords => filterServiceDirectory(_records, _query,
      ['title', 'details', 'kind', 'recorded_on', 'follow_up_on']);

  @override
  void initState() {
    super.initState();
    _student = widget.initialStudent;
    _loadStudents();
  }

  @override
  void dispose() {
    _studentSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadStudents() async {
    setState(() => _loadingStudents = true);
    try {
      final res = await ApiService().get('/students');
      if (!mounted) return;
      setState(() {
        _students = res is List ? res : [];
        _loadingStudents = false;
        if (_student != null) {
          final id = _student!['id'];
          _student = _students
              .whereType<Map<String, dynamic>>()
              .where((s) => s['id'] == id)
              .firstOrNull;
        }
        if (widget.selectFirstStudent &&
            _student == null &&
            _students.isNotEmpty) {
          _student = _students.whereType<Map<String, dynamic>>().firstOrNull;
        }
      });
      if (_student != null) await _load();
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
    final generation = ++_requestGeneration;
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get(
        '/health/students/${student['id']}',
        queryParams: {if (_kindFilter != null) 'kind': _kindFilter},
      );
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _records = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  Future<void> _add() async {
    final student = _student;
    if (student == null) return;
    final values = await showEduFlowForm<Map<String, dynamic>>(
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

  Future<bool> _delete(Map<String, dynamic> record) async {
    if (!context.read<AuthProvider>().hasPermission('students.manage'))
      return false;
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
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              EduFlowIcon(Icons.delete_outline, size: 18),
              SizedBox(width: 8),
              Text('Delete')
            ]),
          ),
        ],
      ),
    );
    if (ok != true ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('students.manage'))
      return false;
    try {
      await ApiService().delete('/health/records/${record['id']}');
      _toast('Record deleted');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  String _label(Map<String, dynamic> s) {
    final cls = s['class_name']?.toString();
    final name = s['full_name']?.toString() ?? 'Student';
    return cls == null || cls.isEmpty ? name : '$name · $cls';
  }

  static IconData _kindGlyph(String kind) => switch (kind) {
        'immunisation' => Icons.vaccines_outlined,
        'allergy' => Icons.warning_amber_outlined,
        'condition' => Icons.favorite_border,
        'clinic_visit' => Icons.medical_services_outlined,
        'counselling' => Icons.psychology_outlined,
        _ => Icons.description_outlined
      };
  static String _kindLabel(String kind) {
    switch (kind) {
      case 'clinic_visit':
        return 'Clinic visit';
      default:
        return kind.isEmpty ? kind : kind[0].toUpperCase() + kind.substring(1);
    }
  }

  void _clearStudent() {
    if (widget.initialStudent != null) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {
      _requestGeneration++;
      _student = null;
      _records = [];
      _query = '';
      _kindFilter = null;
      _isLoading = false;
    });
  }

  void _chooseStudent(Map<String, dynamic> student, [Object? identity]) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/health/student'),
      builder: (_) =>
          HealthRecordsScreen(initialStudent: student, titleHeroTag: identity),
    ));
  }

  Widget _studentDirectory() {
    final rows = filterServiceDirectory(_students, _studentQuery, [
      'full_name',
      'class_name',
      'roll_number',
      'admission_number'
    ]).whereType<Map<String, dynamic>>().toList();
    final page = _studentPage.clamp(
        0, rows.isEmpty ? 0 : (rows.length - 1) ~/ _studentPageSize);
    final shown =
        rows.skip(page * _studentPageSize).take(_studentPageSize).toList();
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ServiceDirectorySearch(
            hint: 'Search students…',
            key: const ValueKey('health-student-search'),
            onChanged: (q) => setState(() {
              _studentQuery = q;
              _studentPage = 0;
            }),
            // Retain query for returning from a record.
            controller: _studentSearchController,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: rows.isEmpty
                ? const ServiceDirectoryEmpty(
                    icon: Icons.people_outline, title: 'No matching students')
                : EduFlowModuleListView.separated(
                    adaptiveDirectory: true,
                    key: ValueKey('health-students-page-$page'),
                    itemCount: shown.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final student = shown[i];
                      return ModuleDirectoryRow(
                        title: student['full_name']?.toString() ?? 'Student',
                        caption: student['class_name']?.toString(),
                        icon: Icons.person_outline,
                        menuTooltip: 'Student health actions',
                        onOpenWithIdentity: (identity) =>
                            _chooseStudent(student, identity),
                      );
                    },
                  ),
          ),
          if (rows.length > 10 || _studentPageSize != 10)
            EduFlowPaginator(
                totalItems: rows.length,
                page: page,
                pageSize: _studentPageSize,
                onPageChanged: (p) => setState(() => _studentPage = p),
                onPageSizeChanged: (size) => setState(() {
                      _studentPageSize = size;
                      _studentPage = 0;
                    })),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      maxContentWidth: EduFlowResponsive.directoryMaxWidth,
      title: widget.initialStudent == null
          ? 'Health records'
          : (widget.initialStudent!['full_name'] ?? 'Student').toString(),
      titleHeroTag: widget.titleHeroTag,
      detailRoute: widget.initialStudent != null,
      subtitle: 'Student health history and school clinic notes',
      icon: Icons.health_and_safety_outlined,
      refreshEnabled: !_loadingStudents && !_isLoading,
      onReload: _student == null ? _loadStudents : _load,
      floatingActionButton: canManage && _student != null
          ? EduFlowAdaptiveFab(
              onPressed: _add,
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add record'),
            )
          : null,
      body: _loadingStudents
          ? const Center(child: EduFlowLoadingIndicator())
          : _student == null
              ? _studentDirectory()
              : Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ServiceDirectorySearch(
                        hint: 'Search health records…',
                        key: ValueKey(_student?['id']),
                        onChanged: (v) => setState(() => _query = v),
                      ),
                      const SizedBox(height: 10),
                      if (widget.initialStudent == null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _clearStudent,
                            icon: const EduFlowIcon(Icons.arrow_back_rounded),
                            label: const Text('All students'),
                          ),
                        ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: double.infinity,
                            child: EduFlowSearchSelect<Map<String, dynamic>>(
                              value: _student,
                              decoration: const InputDecoration(
                                labelText: 'Student',
                                prefixIcon: EduFlowIcon(
                                    Icons.person_search_rounded,
                                    size: 20),
                              ),
                              items: [
                                for (final raw in _students)
                                  DropdownMenuItem<Map<String, dynamic>>(
                                    value: raw as Map<String, dynamic>,
                                    child: Text(_label(raw)),
                                  ),
                              ],
                              onChanged: (s) {
                                setState(() {
                                  _requestGeneration++;
                                  _student = s;
                                  _records = [];
                                  _query = "";
                                  _isLoading = false;
                                });
                                if (s != null) _load();
                              },
                            ),
                          ),
                          EduFlowFilterMenu<String>(
                            items: ['all', ..._kinds],
                            selectedItem: _kindFilter ?? 'all',
                            labelBuilder: (kind) =>
                                kind == 'all' ? 'All kinds' : _kindLabel(kind),
                            prefix: 'Record type',
                            onSelected: (v) {
                              setState(
                                  () => _kindFilter = v == 'all' ? null : v);
                              if (_student != null) _load();
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: _student == null
                            ? const ServiceDirectoryEmpty(
                                icon: Icons.health_and_safety_outlined,
                                title: 'Choose a student',
                                message:
                                    'Select a student to view their authorised health records.')
                            : _isLoading
                                ? const Center(child: EduFlowLoadingIndicator())
                                : _shownRecords.isEmpty
                                    ? ServiceDirectoryEmpty(
                                        icon: Icons.health_and_safety_outlined,
                                        title: _query.trim().isEmpty
                                            ? 'No health record for this student yet.'
                                            : 'No records match that search.',
                                        message: _query.trim().isEmpty
                                            ? 'Records and clinic visits appear here.'
                                            : 'Try another search.')
                                    : EduFlowModuleListView.separated(
                                        adaptiveDirectory: true,
                                        itemCount: _shownRecords.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(height: 10),
                                        itemBuilder: (context, i) {
                                          final record = _shownRecords[i]
                                              as Map<String, dynamic>;
                                          final confidential =
                                              record['confidential'] == true ||
                                                  record['is_confidential'] ==
                                                      true;
                                          final followUp =
                                              record['follow_up_on']
                                                  ?.toString();
                                          final on = record['recorded_on']
                                              ?.toString()
                                              .split('T')
                                              .first;
                                          final scheme =
                                              Theme.of(context).colorScheme;
                                          final privacy = isDark
                                              ? Colors.orange.shade300
                                              : Colors.orange.shade800;
                                          return EduFlowModuleCard(
                                            child: ServiceRecordTile(
                                              leading: CircleAvatar(
                                                radius: 20,
                                                backgroundColor: scheme.primary
                                                    .withValues(alpha: .12),
                                                child: EduFlowIcon(
                                                    _kindGlyph(record['kind']
                                                            ?.toString() ??
                                                        ''),
                                                    color: scheme.primary,
                                                    size: 20),
                                              ),
                                              title: EduFlowRecordTitle(
                                                  title: record['title']
                                                          ?.toString() ??
                                                      'Health record',
                                                  tag: record['id'] == null
                                                      ? null
                                                      : 'health-record-${record['id']}',
                                                  maxLines: 2,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600)),
                                              dense: true,
                                              onTap: () async {
                                                await showReadOnlyRecord(
                                                  context,
                                                  heading: 'Health record',
                                                  titleHeroTag: record['id'] ==
                                                          null
                                                      ? null
                                                      : 'health-record-${record['id']}',
                                                  title: record['title']
                                                          ?.toString() ??
                                                      'Health record',
                                                  icon: _kindGlyph(
                                                      record['kind']
                                                              ?.toString() ??
                                                          ''),
                                                  fields: {
                                                    'Student':
                                                        _label(_student!),
                                                    'Type': _kindLabel(
                                                        record['kind']
                                                                ?.toString() ??
                                                            ''),
                                                    'Confidential': confidential
                                                        ? 'Yes'
                                                        : 'No',
                                                    'Details':
                                                        record['details'],
                                                    'Date': on,
                                                    'Follow up': followUp,
                                                  },
                                                  canDelete: canManage,
                                                  onDelete: canManage
                                                      ? () => _delete(record)
                                                      : null,
                                                );
                                              },
                                              subtitle: Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                children: [
                                                  Text(_kindLabel(record['kind']
                                                          ?.toString() ??
                                                      '')),
                                                  if (confidential)
                                                    Text('Confidential',
                                                        style: TextStyle(
                                                            color: privacy)),
                                                ],
                                              ),
                                              trailing: canManage
                                                  ? PopupMenuButton<String>(
                                                      icon: const EduFlowIcon(
                                                          Icons
                                                              .more_vert_rounded),
                                                      tooltip: 'Record actions',
                                                      onSelected: (v) {
                                                        if (v == 'delete')
                                                          _delete(record);
                                                      },
                                                      itemBuilder: (_) =>
                                                          const [
                                                        PopupMenuItem(
                                                            value: 'delete',
                                                            child: EduFlowActionLabel(
                                                                icon: Icons
                                                                    .delete_outline,
                                                                label:
                                                                    'Delete')),
                                                      ],
                                                    )
                                                  : null,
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
    return EduFlowFormSheet(
      title: 'Add a health record',
      icon: Icons.health_and_safety_outlined,
      body: SizedBox(
        width: double.infinity,
        child: Form(
          key: _key,
          autovalidateMode: AutovalidateMode.onUnfocus,
          onChanged: () => setState(() {}),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EduFlowSearchSelect<String>(
                value: _kind,
                isExpanded: true,
                decoration: const InputDecoration(
                    label: StudentFormLabel('Kind', required: true),
                    prefixIcon:
                        EduFlowIcon(Icons.medical_services_outlined, size: 22)),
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
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _title,
                decoration: const InputDecoration(
                    label: StudentFormLabel('Title', required: true),
                    hintText: 'e.g. Tetanus booster',
                    prefixIcon: EduFlowIcon(Icons.title_rounded, size: 22)),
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
                    hintText: 'What happened, what was given, what to watch',
                    prefixIcon: EduFlowIcon(Icons.notes_rounded, size: 22)),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, constraints) {
                final width = constraints.maxWidth;
                final fieldWidth = width < 400 ? width : (width - 8) / 2;
                return Wrap(spacing: 8, runSpacing: 8, children: [
                  SizedBox(
                    width: fieldWidth,
                    child: ServiceDateField(
                      label: 'Recorded date',
                      onTap: () async {
                        final picked = await showEduFlowDatePicker(
                          context: context,
                          initialDate: _recordedOn ?? DateTime.now(),
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          setState(() => _recordedOn = picked);
                        }
                      },
                      icon: Icons.event_rounded,
                      value: _recordedOn == null
                          ? 'Recorded today'
                          : _date(_recordedOn!),
                    ),
                  ),
                  SizedBox(
                    width: fieldWidth,
                    child: ServiceDateField(
                      label: 'Follow-up date',
                      onTap: () async {
                        final picked = await showEduFlowDatePicker(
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
                      icon: Icons.update_rounded,
                      value: _followUpOn == null
                          ? 'Follow-up date'
                          : _date(_followUpOn!),
                    ),
                  ),
                ]);
              }),
              const SizedBox(height: 8),
              EduFlowSpringSwitchTile(
                value: _confidential,
                contentPadding: EdgeInsets.zero,
                onChanged: (v) => setState(() => _confidential = v),
                title:
                    const Text('Confidential', style: TextStyle(fontSize: 13)),
                subtitle: const Text(
                  'Only staff who manage student records can see this note',
                  style: TextStyle(fontSize: 11),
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
          icon: const EduFlowIcon(Icons.add_rounded),
          onPressed: _title.text.trim().isEmpty
              ? null
              : () {
                  if (!_key.currentState!.validate()) return;
                  Navigator.pop(context, {
                    'kind': _kind,
                    'title': _title.text.trim(),
                    if (_details.text.trim().isNotEmpty)
                      'details': _details.text.trim(),
                    if (_recordedOn != null) 'recorded_on': _date(_recordedOn!),
                    if (_followUpOn != null)
                      'follow_up_on': _date(_followUpOn!),
                    'is_confidential': _confidential,
                  });
                },
          label: const Text('Add record'),
        ),
      ],
    );
  }
}
