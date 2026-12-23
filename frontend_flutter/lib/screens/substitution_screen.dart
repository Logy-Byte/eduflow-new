import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';

/// Teacher substitution: cover arranged when a teacher is away, and the class told.
class SubstitutionScreen extends StatefulWidget {
  const SubstitutionScreen({super.key});

  @override
  State<SubstitutionScreen> createState() => _SubstitutionScreenState();
}

class _SubstitutionScreenState extends State<SubstitutionScreen> {
  bool _isLoading = true;
  bool _busy = false;
  DateTime _date = DateTime.now();
  int? _absentId;
  bool _notify = true;
  final _reason = TextEditingController();

  List<Map<String, dynamic>> _staff = [];
  List<Map<String, dynamic>> _periods = [];
  List<Map<String, dynamic>> _arranged = [];
  final Map<int, int?> _coverChoice = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String get _isoDate => _date.toIso8601String().split('T').first;

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/users'),
        ApiService().get('/substitutions', queryParams: {'cover_date': _isoDate}),
      ]);
      if (!mounted) return;
      setState(() {
        _staff = (results[0] is List ? results[0] as List : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _arranged = (results[1] is List ? results[1] as List : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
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

  Future<void> _findPeriods() async {
    if (_absentId == null) {
      _toast('Choose the teacher who is away');
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await ApiService().get(
          '/substitutions/absent/$_absentId?cover_date=$_isoDate');
      if (!mounted) return;
      final periods = res is Map && res['periods'] is List
          ? (res['periods'] as List).map((e) => e as Map<String, dynamic>).toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _periods = periods;
        _coverChoice.clear();
      });
      if (periods.isEmpty) {
        _toast('That teacher has no periods on this day');
      }
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final covers = _coverChoice.entries
        .where((entry) => entry.value != null)
        .map((entry) => {
              'timetable_slot_id': entry.key,
              'substitute_teacher_id': entry.value,
            })
        .toList();
    if (covers.isEmpty) {
      _toast('Name who covers at least one period');
      return;
    }
    setState(() => _busy = true);
    try {
      await ApiService().post('/substitutions', {
        'absent_teacher_id': _absentId,
        'cover_date': _isoDate,
        'reason': _reason.text.trim().isEmpty ? null : _reason.text.trim(),
        'notify': _notify,
        'covers': covers,
      });
      if (!mounted) return;
      _toast('Cover saved${_notify ? ' and the class told' : ''}');
      setState(() {
        _periods = [];
        _coverChoice.clear();
        _reason.clear();
      });
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(Map<String, dynamic> row) async {
    try {
      await ApiService().delete('/substitutions/${row['id']}');
      _toast('Cover removed');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canArrange = auth.hasPermission('timetable.manage') ||
        auth.hasPermission('settings.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Teacher substitution',
      subtitle: 'Cover when a teacher is away, and the class told',
      icon: Icons.swap_horiz_rounded,
      onReload: _load,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: ListView(
                children: [
                  EduFlowModuleCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Arrange cover',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: _date,
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime(2100),
                                  );
                                  if (picked != null) {
                                    setState(() {
                                      _date = picked;
                                      _periods = [];
                                    });
                                    await _load();
                                  }
                                },
                                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                                label: Text(_isoDate),
                              ),
                              SizedBox(
                                width: 260,
                                child: DropdownButtonFormField<int>(
                                  initialValue: _absentId,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                      labelText: 'Teacher who is away'),
                                  items: _staff.map((person) {
                                    return DropdownMenuItem<int>(
                                      value: person['id'] as int,
                                      child: Text(
                                          person['full_name']?.toString() ?? 'Staff',
                                          overflow: TextOverflow.ellipsis),
                                    );
                                  }).toList(),
                                  onChanged: canArrange
                                      ? (v) => setState(() => _absentId = v)
                                      : null,
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: _busy ? null : _findPeriods,
                                icon: const Icon(Icons.search_rounded, size: 18),
                                label: const Text('Find periods'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _reason,
                            decoration: const InputDecoration(
                                labelText: 'Reason (optional)',
                                hintText: 'e.g. fever, training, official duty'),
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            value: _notify,
                            onChanged: (v) => setState(() => _notify = v),
                            title: const Text('Tell the affected classes',
                                style: TextStyle(fontSize: 13)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_periods.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    EduFlowModuleCard(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Periods to cover',
                                style: TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 8),
                            ..._periods.map((period) {
                              final slotId = period['timetable_slot_id'] as int;
                              final free = period['free_teachers'] is List
                                  ? period['free_teachers'] as List
                                  : const [];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        'Period ${period['period_number']} · ${period['start_time']}-${period['end_time']}'
                                        '${period['class_name'] != null ? ' · ${period['class_name']}' : ''}'
                                        '${period['subject_name'] != null ? ' · ${period['subject_name']}' : ''}',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      flex: 2,
                                      child: period['already_covered'] == true
                                          ? Text('Already covered',
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  color: isDark
                                                      ? Colors.white54
                                                      : Colors.black45))
                                          : DropdownButtonFormField<int>(
                                              initialValue: _coverChoice[slotId],
                                              isExpanded: true,
                                              decoration: const InputDecoration(
                                                  labelText: 'Covered by'),
                                              items: free.map((raw) {
                                                final teacher =
                                                    raw as Map<String, dynamic>;
                                                return DropdownMenuItem<int>(
                                                  value: teacher['id'] as int,
                                                  child: Text(
                                                      teacher['full_name']
                                                              ?.toString() ??
                                                          'Staff',
                                                      overflow:
                                                          TextOverflow.ellipsis),
                                                );
                                              }).toList(),
                                              onChanged: (v) => setState(
                                                  () => _coverChoice[slotId] = v),
                                            ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                            const SizedBox(height: 6),
                            FilledButton.icon(
                              onPressed: _busy ? null : _save,
                              icon: const Icon(Icons.check_rounded, size: 18),
                              label: const Text('Save cover'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  EduFlowModuleCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Cover on $_isoDate',
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          if (_arranged.isEmpty)
                            Text('No cover arranged for this day yet.',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black54))
                          else
                            ..._arranged.map((row) {
                              return ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.person_pin_circle_outlined,
                                    size: 20),
                                title: Text(
                                  '${row['absent_teacher_name'] ?? 'Teacher'} away · '
                                  '${row['substitute_teacher_name'] ?? ''} covers',
                                  style: const TextStyle(fontSize: 13),
                                ),
                                subtitle: Text(
                                  'Period ${row['period_number'] ?? ''} '
                                  '${row['start_time'] ?? ''}-${row['end_time'] ?? ''}'
                                  '${row['class_name'] != null ? ' · ${row['class_name']}' : ''}'
                                  '${row['notified'] == true ? ' · class told' : ''}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                trailing: canArrange
                                    ? IconButton(
                                        tooltip: 'Remove cover',
                                        icon: const Icon(Icons.delete_outline),
                                        onPressed: () => _remove(row),
                                      )
                                    : null,
                              );
                            }),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }
}
