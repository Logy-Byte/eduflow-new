import '../core/responsive_layout.dart';
import '../widgets/eduflow_date_picker.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/eduflow_icon.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_edit_guard.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';
import '../widgets/eduflow_spring_switch.dart';

import 'package:flutter/material.dart';
import '../widgets/student_form_controls.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

/// Bell schedules and the rotation: when the periods ring, and which week it is.
class BellsScreen extends StatefulWidget {
  const BellsScreen({super.key});

  @override
  State<BellsScreen> createState() => _BellsScreenState();
}

class _BellsScreenState extends State<BellsScreen> {
  static const _tabs = ['Schedules', 'Rotations'];

  String _tab = 'Schedules';
  String _query = '';
  List<dynamic> get _shownSchedules => _schedules
      .where((r) =>
          _query.trim().isEmpty ||
          (r is Map &&
              [r['name']].any((v) =>
                  v
                      ?.toString()
                      .toLowerCase()
                      .contains(_query.trim().toLowerCase()) ==
                  true)))
      .toList();
  List<dynamic> get _shownRotations => _rotations
      .where((r) =>
          _query.trim().isEmpty ||
          (r is Map &&
              [r['name'], r['weeks']].any((v) =>
                  v
                      ?.toString()
                      .toLowerCase()
                      .contains(_query.trim().toLowerCase()) ==
                  true)))
      .toList();
  bool _isLoading = true;
  List<dynamic> _schedules = [];
  List<dynamic> _rotations = [];
  Map<String, dynamic>? _today;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/bells/schedules'),
        ApiService().get('/bells/rotations'),
      ]);
      if (!mounted) return;
      setState(() {
        _schedules = results[0] is List ? results[0] as List : [];
        _rotations = results[1] is List ? results[1] as List : [];
        _isLoading = false;
      });
      await _loadToday();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  Future<void> _loadToday() async {
    try {
      final res = await ApiService().get('/bells/for-date');
      if (!mounted) return;
      setState(() => _today = res is Map<String, dynamic> ? res : null);
    } catch (_) {
      if (!mounted) return;
      setState(() => _today = null);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<bool> _addSchedule([Map<String, dynamic>? existing]) async {
    final values = await showEduFlowForm<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _ScheduleDialog(existing: existing),
    );
    if (values == null) return false;
    try {
      if (existing == null) {
        await ApiService().post('/bells/schedules', values);
      } else {
        await ApiService().put('/bells/schedules/${existing['id']}', values);
      }
      _toast(
          existing == null ? 'Bell schedule added' : 'Bell schedule updated');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _addRotation([Map<String, dynamic>? existing]) async {
    final values = await showEduFlowForm<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _RotationDialog(existing: existing),
    );
    if (values == null) return false;
    try {
      if (existing == null) {
        await ApiService().post('/bells/rotations', values);
      } else {
        await ApiService().put('/bells/rotations/${existing['id']}', values);
      }
      _toast(existing == null ? 'Rotation added' : 'Rotation updated');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _delete(String path, String what) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('Delete this $what?'),
        content: Text('This cannot be undone.'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.pop(ctx, false),
            icon: const EduFlowIcon(Icons.close_rounded, size: 18),
            label: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return false;
    try {
      await ApiService().delete(path);
      _toast('$what deleted');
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
    final canManage = auth.hasPermission('settings.manage') ||
        auth.hasPermission('students.manage');
    final canDelete = auth.hasPermission('settings.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Bells and rotation',
      subtitle: 'Daily bell schedules and school-week rotations',
      icon: Icons.notifications_paused_outlined,
      maxContentWidth: EduFlowResponsive.directoryMaxWidth,
      onReload: _load,
      refreshEnabled: !_isLoading,
      scrollBehindNavigation: true,
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: _tab == 'Schedules' ? _addSchedule : _addRotation,
              icon: const EduFlowIcon(Icons.add),
              label: Text(
                _tab == 'Schedules' ? 'Add schedule' : 'Add rotation',
              ),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RoundedExpandableSearch(
              initiallyExpanded: true,
              hintText: 'Search schedules or rotations…',
              tooltip: 'Search schedules or rotations',
              onChanged: (q) => setState(() => _query = q),
            ),
            const SizedBox(height: 10),
            if (!_isLoading)
              Text(
                  'Records: ${(_tab == 'Schedules' ? _shownSchedules : _shownRotations).length}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            EduFlowFilterTabs<String>(
              items: _tabs,
              selectedItem: _tab,
              labelBuilder: (t) => t,
              onSelected: (t) => setState(() => _tab = t),
            ),
            const SizedBox(height: 12),
            if (_tab == 'Schedules' && _today != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Today: ${_today!['schedule']?['name'] ?? 'a bell schedule'}'
                  '${_today!['rotation']?['week'] == null ? '' : ' · ${_today!['rotation']?['week']} week'}'
                  ' · ${_slotLabel(_today!['schedule']?['periods'])}',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ),
            const SizedBox(height: 4),
            Expanded(
              child: _isLoading
                  ? const Center(child: EduFlowLoadingIndicator())
                  : _tab == 'Schedules'
                      ? _schedulesList(canManage, canDelete)
                      : _rotationsList(canManage, canDelete),
            ),
          ],
        ),
      ),
    );
  }

  Widget _schedulesList(bool canManage, bool canDelete) {
    if (_shownSchedules.isEmpty) {
      return ServiceDirectoryEmpty(
          icon: Icons.schedule_outlined,
          title: _query.trim().isNotEmpty
              ? 'No matching records.'
              : 'No bell schedule yet. A schedule is the school day: each period, its label and its start and end time.');
    }
    return EduFlowPagedModuleList(
      key: const ValueKey('bells-schedules'),
      resetKey: _query,
      totalItems: _shownSchedules.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final schedule = _shownSchedules[i] as Map<String, dynamic>;
        final periods =
            schedule['periods'] is List ? schedule['periods'] as List : [];
        final title = schedule['name']?.toString() ?? 'Schedule';
        final recordActions = <ModuleDirectoryAction>[
          if (canManage)
            ModuleDirectoryAction(Icons.edit_outlined, 'Edit schedule',
                () => _addSchedule(schedule),
                runFromDetail: () => _addSchedule(schedule)),
          if (canDelete)
            ModuleDirectoryAction(Icons.delete_outline, 'Delete schedule',
                () => _delete('/bells/schedules/${schedule['id']}', 'schedule'),
                runFromDetail: () =>
                    _delete('/bells/schedules/${schedule['id']}', 'schedule'),
                destructive: true)
        ];
        void open([Object? identity]) => showReadOnlyRecord(context,
            titleHeroTag: identity,
            heading: 'Bell schedule',
            title: title,
            icon: Icons.schedule_outlined,
            fields: {
              'Status': schedule['is_default'] == true ? 'Default' : 'Custom',
              'Periods': periods.length,
              for (final (index, entry) in periods.indexed)
                '${entry is Map ? entry['label'] ?? 'Period' : 'Period'} (slot ${entry is Map ? entry['seq'] ?? index + 1 : index + 1})':
                    entry is Map
                        ? "${entry['start'] ?? ''} – ${entry['end'] ?? ''}"
                        : entry,
            },
            actions: recordActions);
        return ModuleDirectoryRow(
          title: title,
          icon: Icons.schedule_outlined,
          caption:
              '${periods.length} ${periods.length == 1 ? 'slot' : 'slots'}${schedule['is_default'] == true ? ' · Default' : ''}',
          menuTooltip: 'Schedule actions',
          onOpenWithIdentity: open,
          actions: recordActions,
        );
      },
    );
  }

  String _slotLabel(dynamic periods) {
    if (periods is! List) return 'Schedule slots unavailable';
    return '${periods.length} ${periods.length == 1 ? 'slot' : 'slots'}';
  }

  Widget _rotationsList(bool canManage, bool canDelete) {
    if (_shownRotations.isEmpty) {
      return ServiceDirectoryEmpty(
          icon: Icons.autorenew_rounded,
          title: _query.trim().isNotEmpty
              ? 'No matching records.'
              : 'No rotation yet. A rotation is how weeks repeat: A and B weeks, or Week 1 and Week 2, from a start date.');
    }
    return EduFlowPagedModuleList(
      key: const ValueKey('bells-rotations'),
      resetKey: _query,
      totalItems: _shownRotations.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final rotation = _shownRotations[i] as Map<String, dynamic>;
        final weeks = rotation['weeks'] is List
            ? (rotation['weeks'] as List)
                .map((week) =>
                    RegExp(r'^week', caseSensitive: false).hasMatch('$week')
                        ? '$week'
                        : 'Week $week')
                .join(' · ')
            : '';
        final date = DateTime.tryParse('${rotation['starts_on']}');
        final starts = date == null
            ? null
            : MaterialLocalizations.of(context).formatMediumDate(date);
        final title = rotation['name']?.toString() ?? 'Rotation';
        final recordActions = <ModuleDirectoryAction>[
          if (canManage)
            ModuleDirectoryAction(Icons.edit_outlined, 'Edit rotation',
                () => _addRotation(rotation),
                runFromDetail: () => _addRotation(rotation)),
          if (canDelete)
            ModuleDirectoryAction(Icons.delete_outline, 'Delete rotation',
                () => _delete('/bells/rotations/${rotation['id']}', 'rotation'),
                runFromDetail: () =>
                    _delete('/bells/rotations/${rotation['id']}', 'rotation'),
                destructive: true)
        ];
        void open([Object? identity]) => showReadOnlyRecord(context,
            titleHeroTag: identity,
            heading: 'Rotation details',
            title: title,
            icon: Icons.autorenew_rounded,
            fields: {
              'Weeks': weeks,
              'Starts on': starts,
              'Status': rotation['is_default'] == true ? 'Default' : 'Custom',
            },
            actions: recordActions);
        return ModuleDirectoryRow(
          title: title,
          icon: Icons.autorenew_rounded,
          caption: weeks,
          menuTooltip: 'Rotation actions',
          onOpenWithIdentity: open,
          actions: recordActions,
        );
      },
    );
  }
}

class _ScheduleDialog extends StatefulWidget {
  const _ScheduleDialog({this.existing});
  final Map<String, dynamic>? existing;

  @override
  State<_ScheduleDialog> createState() => _ScheduleDialogState();
}

class _ScheduleDialogState extends State<_ScheduleDialog> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(
      text: widget.existing?['name']?.toString() ?? 'School day');
  late bool _isDefault = widget.existing?['is_default'] == true;
  late final List<_PeriodRow> _periods = widget.existing == null
      ? [_PeriodRow(seq: 1, label: 'Period 1', start: '08:00', end: '08:45')]
      : [
          for (final p in (widget.existing!['periods'] as List? ?? const []))
            if (p is Map)
              _PeriodRow(
                  seq: p['seq'] is int ? p['seq'] : 1,
                  label: p['label']?.toString() ?? '',
                  start: p['start']?.toString() ?? '',
                  end: p['end']?.toString() ?? '')
        ];
  int? _minutes(String? value) {
    if (value == null || !RegExp(r'^\d{2}:\d{2}$').hasMatch(value)) return null;
    final parts = value.split(':');
    final hours = int.parse(parts[0]), minutes = int.parse(parts[1]);
    return hours < 24 && minutes < 60 ? hours * 60 + minutes : null;
  }

  String? _validateEnd(_PeriodRow row, String? value) {
    final end = _minutes(value), start = _minutes(row.start.text);
    if (end == null) return 'Choose end time';
    if (start != null && end <= start) return 'End must be after start';
    for (final other in _periods) {
      if (other == row) continue;
      final otherStart = _minutes(other.start.text),
          otherEnd = _minutes(other.end.text);
      if (start != null &&
          otherStart != null &&
          otherEnd != null &&
          start < otherEnd &&
          end > otherStart) return 'Overlapping period';
    }
    return null;
  }

  @override
  void dispose() {
    _name.dispose();
    for (final p in _periods) {
      p.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(_PeriodRow row, bool start) async {
    final parts = (start ? row.start : row.end).text.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 8,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    final text =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    setState(() => start ? row.start.text = text : row.end.text = text);
  }

  String get _snapshot => '$_isDefault:${_name.text}:${_periods.map((r) => [
        r.seq,
        r.label.text,
        r.start.text,
        r.end.text
      ]).toList()}';
  late final String _initialSnapshot = _snapshot;

  @override
  Widget build(BuildContext context) {
    final valid = _name.text.trim().isNotEmpty &&
        _name.text.trim().length <= 80 &&
        _periods.isNotEmpty &&
        _periods.every((r) =>
            r.label.text.trim().isNotEmpty &&
            r.label.text.trim().length <= 40 &&
            _minutes(r.start.text) != null &&
            _validateEnd(r, r.end.text) == null);
    final dirty = _initialSnapshot != _snapshot;
    return EduFlowDirtyGuard(
        dirty: dirty,
        child: EduFlowFormSheet(
          title: widget.existing == null
              ? 'Add a bell schedule'
              : 'Edit bell schedule',
          icon: Icons.schedule_outlined,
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
                        label:
                            StudentFormLabel('Schedule name', required: true)),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Name it'
                        : v.trim().length > 80
                            ? 'Use 80 characters or fewer'
                            : null,
                  ),
                  EduFlowSpringSwitchTile(
                    value: _isDefault,
                    contentPadding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _isDefault = v),
                    title: const Text(
                      'Use as the school default',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Periods',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _periods.length >= 30
                            ? null
                            : () => setState(() {
                                  _periods.add(
                                    _PeriodRow(
                                      seq: List.generate(30, (i) => i + 1)
                                          .firstWhere((n) =>
                                              !_periods.any((p) => p.seq == n)),
                                      label: 'Period ${_periods.length + 1}',
                                      start: '',
                                      end: '',
                                    ),
                                  );
                                }),
                        icon: const EduFlowIcon(Icons.add, size: 18),
                        label: const Text('Add period'),
                      ),
                    ],
                  ),
                  ..._periods.asMap().entries.map((entry) {
                    final index = entry.key;
                    final row = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: LayoutBuilder(builder: (context, bounds) {
                        final number = Text('Slot ${row.seq}',
                            style: Theme.of(context).textTheme.labelMedium);
                        final label = TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: row.label,
                          decoration: const InputDecoration(
                              label: StudentFormLabel('Label', required: true),
                              isDense: true),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Label'
                              : v.trim().length > 40
                                  ? 'Use 40 characters or fewer'
                                  : null,
                        );
                        final start = TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: row.start,
                          readOnly: true,
                          onTap: () => _pick(row, true),
                          decoration: const InputDecoration(
                              label: StudentFormLabel('Start', required: true),
                              isDense: true),
                          validator: (v) =>
                              _minutes(v) == null ? 'Choose start time' : null,
                        );
                        final end = TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: row.end,
                          readOnly: true,
                          onTap: () => _pick(row, false),
                          decoration: const InputDecoration(
                              label: StudentFormLabel('End', required: true),
                              isDense: true),
                          validator: (v) => _validateEnd(row, v),
                        );
                        final remove = IconButton(
                          tooltip: 'Remove period',
                          onPressed: _periods.length == 1
                              ? null
                              : () => setState(() {
                                    _periods.removeAt(index).dispose();
                                  }),
                          icon:
                              const EduFlowIcon(Icons.close_rounded, size: 18),
                        );
                        // Keep all fields flexible; two lines on small or large-text
                        // layouts and one row only when every field can fit.
                        final scale = MediaQuery.textScalerOf(context).scale(1);
                        if (bounds.maxWidth >= 510 * scale) {
                          return Row(children: [
                            number,
                            const SizedBox(width: 8),
                            Expanded(flex: 2, child: label),
                            const SizedBox(width: 8),
                            Expanded(child: start),
                            const SizedBox(width: 8),
                            Expanded(child: end),
                            remove,
                          ]);
                        }
                        return Column(children: [
                          Row(children: [
                            number,
                            const SizedBox(width: 8),
                            Expanded(child: label),
                            remove
                          ]),
                          const SizedBox(height: 8),
                          Row(children: [
                            Expanded(child: start),
                            const SizedBox(width: 8),
                            Expanded(child: end)
                          ]),
                        ]);
                      }),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              icon: EduFlowIcon(widget.existing == null
                  ? Icons.add_rounded
                  : Icons.save_outlined),
              onPressed: !valid
                  ? null
                  : () {
                      if (!_key.currentState!.validate() || _periods.isEmpty)
                        return;
                      Navigator.pop(context, {
                        'name': _name.text.trim(),
                        'is_default': _isDefault,
                        'periods': _periods.asMap().entries.map((entry) {
                          final row = entry.value;
                          return {
                            'seq': row.seq,
                            'label': row.label.text.trim(),
                            'start': row.start.text.trim(),
                            'end': row.end.text.trim(),
                          };
                        }).toList(),
                      });
                    },
              label: Text(
                  widget.existing == null ? 'Add schedule' : 'Save changes'),
            ),
          ],
        ));
  }
}

class _PeriodRow {
  final int seq;
  final TextEditingController label;
  final TextEditingController start;
  final TextEditingController end;

  _PeriodRow({
    required this.seq,
    required String label,
    required String start,
    required String end,
  })  : label = TextEditingController(text: label),
        start = TextEditingController(text: start),
        end = TextEditingController(text: end);

  void dispose() {
    label.dispose();
    start.dispose();
    end.dispose();
  }
}

class _RotationDialog extends StatefulWidget {
  const _RotationDialog({this.existing});
  final Map<String, dynamic>? existing;

  @override
  State<_RotationDialog> createState() => _RotationDialogState();
}

class _RotationDialogState extends State<_RotationDialog> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(
      text: widget.existing?['name']?.toString() ?? 'A / B weeks');
  late final _weeks = TextEditingController(
      text: (widget.existing?['weeks'] as List?)?.join(', ') ?? 'A, B');
  late DateTime _startsOn =
      DateTime.tryParse(widget.existing?['starts_on']?.toString() ?? '') ??
          DateTime.now();
  late bool _isDefault =
      widget.existing == null || widget.existing?['is_default'] == true;

  @override
  void dispose() {
    _name.dispose();
    _weeks.dispose();
    super.dispose();
  }

  String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  List<String> get _weekLabels => _weeks.text
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  String get _snapshot =>
      '$_isDefault:${_name.text}:${_weeks.text}:${_date(_startsOn)}';
  late final String _initialSnapshot = _snapshot;

  @override
  Widget build(BuildContext context) {
    final labels = _weekLabels;
    final valid = _name.text.trim().isNotEmpty &&
        _name.text.trim().length <= 80 &&
        labels.isNotEmpty &&
        labels.toSet().length == labels.length;
    final dirty = _initialSnapshot != _snapshot;
    return EduFlowDirtyGuard(
        dirty: dirty,
        child: EduFlowFormSheet(
          title: widget.existing == null ? 'Add a rotation' : 'Edit rotation',
          icon: Icons.autorenew_rounded,
          body: Form(
            key: _key,
            onChanged: () => setState(() {}),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _name,
                  decoration: const InputDecoration(
                      label: StudentFormLabel('Name', required: true)),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Name it'
                      : v.trim().length > 80
                          ? 'Use 80 characters or fewer'
                          : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _weeks,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Week labels, in order',
                        required: true),
                    hintText: 'A, B or Week 1, Week 2',
                  ),
                  validator: (v) {
                    final labels = (v ?? '')
                        .split(',')
                        .map((s) => s.trim())
                        .where((s) => s.isNotEmpty)
                        .toList();
                    if (labels.isEmpty) return 'Give at least one week';
                    if (labels.toSet().length != labels.length) {
                      return 'Each week needs a different label';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                if (labels.isNotEmpty)
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final (i, label) in labels.indexed)
                      Chip(label: Text('${i + 1}. $label')),
                  ]),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showEduFlowDatePicker(
                      context: context,
                      initialDate: _startsOn,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) setState(() => _startsOn = picked);
                  },
                  icon: const EduFlowIcon(Icons.event_rounded, size: 16),
                  label: Text('Starts ${_date(_startsOn)}'),
                ),
                EduFlowSpringSwitchTile(
                  value: _isDefault,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (v) => setState(() => _isDefault = v),
                  title: const Text(
                    'Use as the school default',
                    style: TextStyle(fontSize: 13),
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
            FilledButton.icon(
              icon: EduFlowIcon(widget.existing == null
                  ? Icons.add_rounded
                  : Icons.save_outlined),
              onPressed: !valid
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      Navigator.pop(context, {
                        'name': _name.text.trim(),
                        'weeks': _weeks.text
                            .split(',')
                            .map((s) => s.trim())
                            .where((s) => s.isNotEmpty)
                            .toList(),
                        'starts_on': _date(_startsOn),
                        'is_default': _isDefault,
                      });
                    },
              label: Text(
                  widget.existing == null ? 'Add rotation' : 'Save changes'),
            ),
          ],
        ));
  }
}
