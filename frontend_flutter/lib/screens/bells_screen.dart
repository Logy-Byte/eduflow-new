import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';

import 'package:flutter/material.dart';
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
  bool _isLoading = true;
  List<dynamic> _schedules = [];
  List<dynamic> _rotations = [];
  Map<String, dynamic>? _today;
  int? _expanded;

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

  Future<void> _addSchedule() async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => const _ScheduleDialog(),
    );
    if (values == null) return;
    try {
      await ApiService().post('/bells/schedules', values);
      _toast('Bell schedule added');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _addRotation() async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => const _RotationDialog(),
    );
    if (values == null) return;
    try {
      await ApiService().post('/bells/rotations', values);
      _toast('Rotation added');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _delete(String path, String what) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('Delete this $what?'),
        content: Text('This cannot be undone.'),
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
      await ApiService().delete(path);
      _toast('$what deleted');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage =
        auth.hasPermission('settings.manage') ||
        auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Bells and rotation',
      subtitle: 'Daily bell schedules and school-week rotations',
      icon: Icons.notifications_active_rounded,
      onReload: _load,
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: _tab == 'Schedules' ? _addSchedule : _addRotation,
              icon: const Icon(Icons.add),
              label: Text(
                _tab == 'Schedules' ? 'Add schedule' : 'Add rotation',
              ),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
                  '${_today!['rotation_week'] == null ? '' : ' · ${_today!['rotation_week']} week'}'
                  ' · ${_today!['periods'] is List ? (_today!['periods'] as List).length : 0} period(s)',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ),
            const SizedBox(height: 4),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _tab == 'Schedules'
                  ? _schedulesList(canManage, isDark)
                  : _rotationsList(canManage, isDark),
            ),
          ],
        ),
      ),
    );
  }

  Widget _schedulesList(bool canManage, bool isDark) {
    if (_schedules.isEmpty) {
      return Center(
        child: Text(
          'No bell schedule yet. A schedule is the school day: each period, its label and its start and end time.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: _schedules.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final schedule = _schedules[i] as Map<String, dynamic>;
        final id = schedule['id'] as int;
        final open = _expanded == id;
        final periods = schedule['periods'] is List
            ? schedule['periods'] as List
            : <dynamic>[];
        return EduFlowModuleCard(
          child: Column(
            children: [
              ListTile(
                onTap: () => setState(() => _expanded = open ? null : id),
                leading: const Icon(Icons.notifications_active_outlined),
                title: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      schedule['name']?.toString() ?? 'Schedule',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if (schedule['is_default'] == true) ...[
                      const SizedBox(width: 8),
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
                          'Default',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                subtitle: Text('${periods.length} period(s)'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      open
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                    ),
                    if (canManage)
                      IconButton(
                        tooltip: 'Delete schedule',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _delete(
                          '/bells/schedules/${schedule['id']}',
                          'schedule',
                        ),
                      ),
                  ],
                ),
              ),
              if (open)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: Column(
                    children: periods.map((entry) {
                      final period = entry as Map<String, dynamic>;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 28,
                              child: Text(
                                '${period['seq'] ?? ''}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                period['label']?.toString() ?? 'Period',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            Text(
                              '${period['start'] ?? ''} – ${period['end'] ?? ''}',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _rotationsList(bool canManage, bool isDark) {
    if (_rotations.isEmpty) {
      return Center(
        child: Text(
          'No rotation yet. A rotation is how weeks repeat: A and B weeks, or Week 1 and Week 2, from a start date.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: _rotations.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final rotation = _rotations[i] as Map<String, dynamic>;
        final weeks = rotation['weeks'] is List
            ? (rotation['weeks'] as List).join(' · ')
            : '';
        final starts = rotation['starts_on']?.toString().split('T').first;
        return EduFlowModuleCard(
          child: ListTile(
            leading: const Icon(Icons.autorenew_rounded),
            title: Text(
              rotation['name']?.toString() ?? 'Rotation',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text('$weeks${starts == null ? '' : ' · from $starts'}'),
            trailing: canManage
                ? IconButton(
                    tooltip: 'Delete rotation',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _delete(
                      '/bells/rotations/${rotation['id']}',
                      'rotation',
                    ),
                  )
                : null,
          ),
        );
      },
    );
  }
}

class _ScheduleDialog extends StatefulWidget {
  const _ScheduleDialog();

  @override
  State<_ScheduleDialog> createState() => _ScheduleDialogState();
}

class _ScheduleDialogState extends State<_ScheduleDialog> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController(text: 'School day');
  bool _isDefault = false;
  final List<_PeriodRow> _periods = [
    _PeriodRow(seq: 1, label: 'Period 1', start: '08:00', end: '08:45'),
  ];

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

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Add a bell schedule'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _key,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Schedule name'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Name it' : null,
                ),
                CheckboxListTile(
                  value: _isDefault,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (v) => setState(() => _isDefault = v ?? false),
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
                      onPressed: () => setState(() {
                        _periods.add(
                          _PeriodRow(
                            seq: _periods.length + 1,
                            label: 'Period ${_periods.length + 1}',
                            start: '',
                            end: '',
                          ),
                        );
                      }),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add period'),
                    ),
                  ],
                ),
                ..._periods.asMap().entries.map((entry) {
                  final index = entry.key;
                  final row = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 34,
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        SizedBox(
                          width: 140,
                          child: TextFormField(
                            controller: row.label,
                            decoration: const InputDecoration(
                              labelText: 'Label',
                              isDense: true,
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Label'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 90,
                          child: TextFormField(
                            controller: row.start,
                            readOnly: true,
                            onTap: () => _pick(row, true),
                            decoration: const InputDecoration(
                              labelText: 'Start',
                              isDense: true,
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Start'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 90,
                          child: TextFormField(
                            controller: row.end,
                            readOnly: true,
                            onTap: () => _pick(row, false),
                            decoration: const InputDecoration(
                              labelText: 'End',
                              isDense: true,
                            ),
                            validator: (v) =>
                                (v == null || v.trim().isEmpty) ? 'End' : null,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove period',
                          onPressed: _periods.length == 1
                              ? null
                              : () => setState(() {
                                  _periods.removeAt(index).dispose();
                                }),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ],
                    ),
                  );
                }),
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
              'is_default': _isDefault,
              'periods': _periods.asMap().entries.map((entry) {
                final row = entry.value;
                return {
                  'seq': entry.key + 1,
                  'label': row.label.text.trim(),
                  'start': row.start.text.trim(),
                  'end': row.end.text.trim(),
                };
              }).toList(),
            });
          },
          child: const Text('Add schedule'),
        ),
      ],
    );
  }
}

class _PeriodRow {
  final TextEditingController label;
  final TextEditingController start;
  final TextEditingController end;

  _PeriodRow({
    required int seq,
    required String label,
    required String start,
    required String end,
  }) : label = TextEditingController(text: label),
       start = TextEditingController(text: start),
       end = TextEditingController(text: end);

  void dispose() {
    label.dispose();
    start.dispose();
    end.dispose();
  }
}

class _RotationDialog extends StatefulWidget {
  const _RotationDialog();

  @override
  State<_RotationDialog> createState() => _RotationDialogState();
}

class _RotationDialogState extends State<_RotationDialog> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController(text: 'A / B weeks');
  final _weeks = TextEditingController(text: 'A, B');
  DateTime _startsOn = DateTime.now();
  bool _isDefault = true;

  @override
  void dispose() {
    _name.dispose();
    _weeks.dispose();
    super.dispose();
  }

  String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Add a rotation'),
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
                decoration: const InputDecoration(labelText: 'Name'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Name it' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _weeks,
                decoration: const InputDecoration(
                  labelText: 'Week labels, in order',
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
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _startsOn,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) setState(() => _startsOn = picked);
                },
                icon: const Icon(Icons.event_rounded, size: 16),
                label: Text('Starts ${_date(_startsOn)}'),
              ),
              CheckboxListTile(
                value: _isDefault,
                contentPadding: EdgeInsets.zero,
                onChanged: (v) => setState(() => _isDefault = v ?? false),
                title: const Text(
                  'Use as the school default',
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
        FilledButton(
          onPressed: () {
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
          child: const Text('Add rotation'),
        ),
      ],
    );
  }
}
