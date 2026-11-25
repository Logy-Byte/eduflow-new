import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/auth_provider.dart';
import '../core/friendly_error.dart';
import '../widgets/timetable_slot_form.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../widgets/eduflow_ui_components.dart';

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

  final List<String> _daysShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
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
        content: Text('Remove ${slot['subject_name'] ?? 'this session'} from the timetable?'),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      body: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 80),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Day Selector Horizontal Pills (Mon, Tue, Wed, Thu, Fri, Sat)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: List.generate(_daysShort.length, (idx) {
                      final isSelected = _selectedDay == idx;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              setState(() => _selectedDay = idx);
                              _loadSlots();
                            },
                            borderRadius: BorderRadius.circular(20),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                              decoration: BoxDecoration(
                                color: isSelected ? const Color(0xFF2E236C) : const Color(0xFFF1F3F9),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                _daysShort[idx],
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                                  color: isSelected ? Colors.white : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 14),

                // Class Filter Dropdown (compact pill)
                if (_classes.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark ? AppConstants.darkSurface : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: isDark ? AppConstants.darkBorder : const Color(0xFFEAE8F5)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<int?>(
                        value: _selectedClassId,
                        isExpanded: true,
                        hint: const Text('Select Class / Batch'),
                        items: _classes.map((c) {
                          return DropdownMenuItem<int?>(
                            value: c['id'],
                            child: Text('${c['name']} - ${c['section']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          );
                        }).toList(),
                        onChanged: (id) {
                          setState(() => _selectedClassId = id);
                          _loadSlots();
                        },
                      ),
                    ),
                  ),
                const SizedBox(height: 16),

                // Timeline List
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
                                  Text(
                                    'No sessions scheduled for ${_days[_selectedDay]}.',
                                    style: TextStyle(color: Colors.grey.shade500),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              physics: const BouncingScrollPhysics(),
                              itemCount: _slots.length,
                              itemBuilder: (context, i) {
                                final slot = _slots[i];
                                final isLast = i == _slots.length - 1;
                                final startTime = slot['start_time'] ?? '09:00 AM';
                                final endTime = slot['end_time'] ?? '10:00 AM';
                                final subjectName = slot['subject_name'] ?? 'Mathematics';
                                final room = slot['room_number'] != null ? 'Room ${slot['room_number']}' : 'Room 101';
                                final teacher = slot['teacher_name'] != null ? 'by ${slot['teacher_name']}' : 'by Faculty';

                                return IntrinsicHeight(
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      // Time Column
                                      SizedBox(
                                        width: 72,
                                        child: Padding(
                                          padding: const EdgeInsets.only(top: 8),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                startTime,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 11,
                                                  color: Color(0xFF64748B),
                                                ),
                                              ),
                                              Text(
                                                '- $endTime',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: Colors.grey.shade400,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),

                                      // Vertical Timeline Line & Dot Node
                                      Column(
                                        children: [
                                          Container(
                                            width: 12,
                                            height: 12,
                                            margin: const EdgeInsets.only(top: 10),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF5038ED),
                                              shape: BoxShape.circle,
                                              border: Border.all(color: Colors.white, width: 2),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: const Color(0xFF5038ED).withValues(alpha: 0.35),
                                                  blurRadius: 6,
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (!isLast)
                                            Expanded(
                                              child: Container(
                                                width: 2,
                                                color: const Color(0xFFE2E8F0),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(width: 14),

                                      // Timetable Session Card
                                      Expanded(
                                        child: Padding(
                                          padding: const EdgeInsets.only(bottom: 12),
                                          child: EduFlowCard(
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        subjectName,
                                                        style: TextStyle(
                                                          fontWeight: FontWeight.bold,
                                                          fontSize: 14,
                                                          color: isDark ? Colors.white : const Color(0xFF1E1B4B),
                                                        ),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        room,
                                                        style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                                                      ),
                                                      const SizedBox(height: 1),
                                                      Text(
                                                        teacher,
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          color: Color(0xFF6B51FF),
                                                          fontWeight: FontWeight.w500,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (canManage)
                                                  IconButton(
                                                    icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.red),
                                                    onPressed: () => _removeSlot(slot),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                ),
              ],
            ),
          ),

          // Floating "+ Add Session" Pill Button (if canManage)
          if (canManage)
            Positioned(
              left: 0,
              right: 0,
              bottom: 16,
              child: Center(
                child: EduFlowPillButton(
                  label: 'Add Session',
                  icon: Icons.add_rounded,
                  onPressed: _addSlot,
                ),
              ),
            ),
        ],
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
  bool _loading = true;
  List<dynamic> _teachers = [];
  List<dynamic> _conflicts = [];

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final res = await ApiService().get('/timetable/workload');
      if (res is Map && mounted) {
        setState(() {
          _teachers = res['teachers'] is List ? res['teachers'] : [];
          _conflicts = res['conflicts'] is List ? res['conflicts'] : [];
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Faculty Workload & Conflicts', style: TextStyle(fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: 480,
        height: 380,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                children: [
                  if (_conflicts.isNotEmpty) ...[
                    const Text('Schedule Conflicts Detected', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                    const SizedBox(height: 8),
                    ..._conflicts.map((c) => ListTile(
                          dense: true,
                          leading: const Icon(Icons.warning, color: Colors.red),
                          title: Text('${c['teacher_name']} is double-booked'),
                          subtitle: Text('Day: ${c['day']}, Period: ${c['period']}'),
                        )),
                    const Divider(),
                  ],
                  const Text('Weekly Hours by Teacher', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  ..._teachers.map((t) => ListTile(
                        dense: true,
                        leading: const CircleAvatar(child: Icon(Icons.person, size: 16)),
                        title: Text(t['name'] ?? ''),
                        trailing: Text('${t['weekly_periods'] ?? 0} periods/wk', style: const TextStyle(fontWeight: FontWeight.bold)),
                      )),
                ],
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}
