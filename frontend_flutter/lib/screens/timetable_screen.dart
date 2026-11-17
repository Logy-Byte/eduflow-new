import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/auth_provider.dart';
import '../core/friendly_error.dart';
import '../widgets/timetable_slot_form.dart';
import '../core/api_service.dart';
import '../core/constants.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  List<dynamic> _classes = [];
  List<dynamic> _shifts = [];
  List<dynamic> _slots = [];
  int? _selectedClassId;
  int? _selectedShiftId;
  int _selectedDay = 0; // 0=Mon, 1=Tue, 2=Wed, 3=Thu, 4=Fri, 5=Sat
  bool _isLoading = true;

  final List<String> _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    setState(() => _isLoading = true);
    try {
      final resC = await ApiService().get('/classes');
      final resShifts = await ApiService().get('/shifts');
      _shifts = resShifts is List ? resShifts : [];

      if (resC is List && resC.isNotEmpty) {
        _classes = resC;
        _selectedClassId = resC.first['id'];
        await _loadSlots();
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadSlots() async {
    setState(() => _isLoading = true);
    try {
      final Map<String, dynamic> params = {
        'day_of_week': _selectedDay,
      };
      if (_selectedClassId != null) params['class_id'] = _selectedClassId;
      if (_selectedShiftId != null) params['shift_id'] = _selectedShiftId;

      final resS = await ApiService().get('/timetable', queryParams: params);
      setState(() {
        _slots = resS is List ? resS : [];
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  void _showWorkloadDialog() async {
    showDialog(
      context: context,
      builder: (ctx) => const _WorkloadDialog(),
    );
  }

  Future<void> _addSlot() async {
    if (_selectedClassId == null) return;
    try {
      final subjects = await ApiService().get('/subjects');
      final teachers = await ApiService().get('/teachers');
      if (!mounted) return;
      final forClass = (subjects is List ? subjects : [])
          .where((s) => s['class_id'] == null || s['class_id'] == _selectedClassId)
          .toList();
      final data = await showTimetableSlotForm(
        context,
        subjects: forClass,
        teachers: teachers is List ? teachers : [],
      );
      if (data == null) return;
      await ApiService().post('/timetable', {
        ...data,
        'class_id': _selectedClassId,
        'day_of_week': _selectedDay,
        if (_selectedShiftId != null) 'shift_id': _selectedShiftId,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Session added.')));
      _loadSlots();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  Future<void> _removeSlot(Map slot) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove session'),
        content: Text('Remove ${slot['subject_name'] ?? 'this session'} (period ${slot['period_number']}) from the timetable?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().delete('/timetable/${slot['id']}');
      if (!mounted) return;
      _loadSlots();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManage = context.watch<AuthProvider>().hasPermission('timetable.manage');
    final isMobile = MediaQuery.of(context).size.width < 600;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Timetable', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (canManage && _selectedClassId != null)
            isMobile
                ? IconButton(
                    icon: Icon(Icons.add, color: Theme.of(context).colorScheme.primary),
                    tooltip: 'Add session',
                    onPressed: _addSlot,
                  )
                : TextButton.icon(
                    icon: Icon(Icons.add, color: Theme.of(context).colorScheme.primary),
                    label: Text('Add session', style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
                    onPressed: _addSlot,
                  ),
          isMobile
              ? IconButton(
                  icon: Icon(Icons.analytics_outlined, color: Theme.of(context).colorScheme.primary),
                  tooltip: 'Faculty Workload & Conflicts',
                  onPressed: _showWorkloadDialog,
                )
              : TextButton.icon(
                  icon: Icon(Icons.analytics_outlined, color: Theme.of(context).colorScheme.primary),
                  label: Text('Faculty Workload & Conflicts', style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
                  onPressed: _showWorkloadDialog,
                ),
          const SizedBox(width: 8),
        ],
      ),
      body: Padding(
        padding: EdgeInsets.all(isMobile ? 16 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Shifts Bar
            if (_shifts.isNotEmpty) ...[
              Row(
                children: [
                  const Text('Shift / Timing:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(width: 12),
                  ChoiceChip(
                    label: const Text('All Shifts'),
                    selected: _selectedShiftId == null,
                    selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                    onSelected: (_) {
                      setState(() => _selectedShiftId = null);
                      _loadSlots();
                    },
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _shifts.map((s) {
                          final isSel = _selectedShiftId == s['id'];
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text('${s['name']} (${s['start_time']} - ${s['end_time']})'),
                              selected: isSel,
                              selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                              onSelected: (_) {
                                setState(() => _selectedShiftId = s['id']);
                                _loadSlots();
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],

            // Controls: Class selector & Day tabs
            if (isMobile) ...[
              DropdownButtonHideUnderline(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: DropdownButton<int?>(
                    isExpanded: true,
                    value: _selectedClassId,
                    hint: const Text('Select Class / Batch'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('All Classes & Batches', style: TextStyle(fontWeight: FontWeight.bold))),
                      ..._classes.map((c) {
                        final shiftTag = c['shift_name'] != null ? ' [${c['shift_name']}]' : '';
                        return DropdownMenuItem<int?>(
                          value: c['id'],
                          child: Text('${c['name']} - ${c['section']}$shiftTag', style: const TextStyle(fontWeight: FontWeight.bold)),
                        );
                      }),
                    ],
                    onChanged: (id) {
                      setState(() => _selectedClassId = id);
                      _loadSlots();
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(_days.length, (idx) {
                    final isSel = _selectedDay == idx;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(_days[idx]),
                        selected: isSel,
                        selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                        onSelected: (_) {
                          setState(() => _selectedDay = idx);
                          _loadSlots();
                        },
                      ),
                    );
                  }),
                ),
              ),
            ] else ...[
              Row(
                children: [
                  DropdownButton<int?>(
                    value: _selectedClassId,
                    hint: const Text('Select Class / Batch'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('All Classes & Batches', style: TextStyle(fontWeight: FontWeight.bold))),
                      ..._classes.map((c) {
                        final shiftTag = c['shift_name'] != null ? ' [${c['shift_name']}]' : '';
                        return DropdownMenuItem<int?>(
                          value: c['id'],
                          child: Text('${c['name']} - ${c['section']}$shiftTag', style: const TextStyle(fontWeight: FontWeight.bold)),
                        );
                      }),
                    ],
                    onChanged: (id) {
                      setState(() => _selectedClassId = id);
                      _loadSlots();
                    },
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: List.generate(_days.length, (idx) {
                          final isSel = _selectedDay == idx;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(_days[idx]),
                              selected: isSel,
                              selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                              onSelected: (_) {
                                setState(() => _selectedDay = idx);
                                _loadSlots();
                              },
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),

            // Slots list / grid
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _slots.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.event_busy_outlined, size: 48, color: Colors.grey.shade400),
                              const SizedBox(height: 12),
                              Text('No sessions scheduled for ${_days[_selectedDay]}.', style: TextStyle(color: Colors.grey.shade500)),
                            ],
                          ),
                        )
                      : ListView.separated(
                          itemCount: _slots.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (context, i) {
                            final slot = _slots[i];
                            return Card(
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(color: Colors.grey.shade200),
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                leading: Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'P${slot['period_number']}',
                                    style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary, fontSize: 15),
                                  ),
                                ),
                                title: Row(
                                  children: [
                                    Text(slot['subject_name'] ?? 'Subject', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                    if (slot['shift_name'] != null) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.amber.shade50,
                                          border: Border.all(color: Colors.amber.shade200),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          slot['shift_name'],
                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Lecturer: ${slot['teacher_name'] ?? 'Unassigned'} • Room: ${slot['room_number'] ?? 'Standard Hall'}',
                                    style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                                  ),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${slot['start_time']} - ${slot['end_time']}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppConstants.darkSlate),
                                  ),
                                ),
                                    if (canManage)
                                      IconButton(
                                        tooltip: 'Remove session',
                                        icon: const Icon(Icons.delete_outline, size: 20),
                                        onPressed: () => _removeSlot(slot as Map),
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

class _WorkloadDialog extends StatefulWidget {
  const _WorkloadDialog();

  @override
  State<_WorkloadDialog> createState() => _WorkloadDialogState();
}

class _WorkloadDialogState extends State<_WorkloadDialog> {
  List<dynamic> _workload = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() async {
    try {
      final res = await ApiService().get('/timetable/workload');
      setState(() {
        _workload = res is List ? res : [];
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.speed, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Faculty Workload & Conflicts',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 750,
          maxHeight: MediaQuery.of(context).size.height * 0.7,
        ),
        child: _loading
            ? const SizedBox(
                height: 140,
                child: Center(child: CircularProgressIndicator()),
              )
            : _workload.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.assignment_turned_in_outlined, size: 48, color: Colors.grey.shade400),
                        const SizedBox(height: 12),
                        Text(
                          'No faculty workload assigned yet.',
                          style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                : Scrollbar(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.vertical,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          headingRowColor: WidgetStateProperty.all(Colors.grey.shade100),
                          columns: const [
                            DataColumn(label: Text('Lecturer / Faculty', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Type', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Weekly Lectures', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Hours / Limit', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Utilization', style: TextStyle(fontWeight: FontWeight.bold))),
                          ],
                          rows: _workload.map((w) {
                            final isOver = w['is_overloaded'] == true;
                            final util = w['utilization_pct'] ?? 0.0;
                            return DataRow(
                              cells: [
                                DataCell(Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(w['full_name'] ?? 'Faculty', style: const TextStyle(fontWeight: FontWeight.bold)),
                                    Text(w['department'] ?? 'General', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                                  ],
                                )),
                                DataCell(Text(
                                  w['employment_type'] == 'visiting_lecturer' ? 'Visiting / Hourly' : 'Permanent',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: w['employment_type'] == 'visiting_lecturer' ? Colors.orange.shade800 : Colors.indigo.shade800,
                                  ),
                                )),
                                DataCell(Text('${w['lectures_per_week']} sessions', style: const TextStyle(fontWeight: FontWeight.bold))),
                                DataCell(Text('${w['weekly_hours_scheduled']} / ${w['max_weekly_hours']} hrs')),
                                DataCell(Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: isOver ? Colors.red.shade100 : Colors.green.shade100,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '$util%',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                          color: isOver ? Colors.red.shade800 : Colors.green.shade800,
                                        ),
                                      ),
                                    ),
                                    if (isOver) ...[
                                      const SizedBox(width: 4),
                                      const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 16),
                                    ],
                                  ],
                                )),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}
