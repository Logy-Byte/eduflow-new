import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  List<dynamic> _classes = [];
  int? _selectedClassId;
  DateTime _selectedDate = DateTime.now();
  List<dynamic> _students = [];
  Map<int, String> _attendanceMap = {}; // student_id -> 'present', 'absent', 'late'
  bool _isLoading = true;
  bool _isSaving = false;

  // Only people who mark attendance get the editable sheet. Everyone else only reads what was recorded.
  bool get _canMark => context.read<AuthProvider>().hasPermission('attendance.mark');

  @override
  void initState() {
    super.initState();
    _loadClasses();
  }

  Future<void> _loadClasses() async {
    setState(() => _isLoading = true);
    try {
      final resC = await ApiService().get('/classes');
      if (resC is List && resC.isNotEmpty) {
        _classes = resC;
        _selectedClassId = resC.first['id'];
        if (!_canMark) {
          // Students and read-only viewers open on their own class.
          final own = await ApiService().get('/students');
          if (own is List && own.isNotEmpty) {
            final ownClass = own.first['class_id'];
            if (_classes.any((c) => c['id'] == ownClass)) _selectedClassId = ownClass;
          }
        }
        await _loadAttendanceSheet();
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadAttendanceSheet() async {
    if (_selectedClassId == null) return;
    setState(() => _isLoading = true);
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
      final studRes = await ApiService().get('/students', queryParams: {'class_id': _selectedClassId});
      final attRes = await ApiService().get('/attendance/class', queryParams: {
        'class_id': _selectedClassId,
        'att_date': dateStr,
      });

      final studs = studRes is List ? studRes : [];
      final records = attRes is List ? attRes : [];

      final map = <int, String>{};
      if (_canMark) {
        for (var s in studs) {
          map[s['id']] = 'present'; // default present while marking
        }
      }
      for (var r in records) {
        map[r['student_id']] = r['status'] ?? 'present';
      }

      setState(() {
        _students = studs;
        _attendanceMap = map;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _saveAttendance() async {
    if (_selectedClassId == null) return;
    setState(() => _isSaving = true);
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
      final items = _attendanceMap.entries.map((e) {
        return {
          'student_id': e.key,
          'status': e.value,
        };
      }).toList();

      await ApiService().post('/attendance/batch', {
        'class_id': _selectedClassId,
        'date': dateStr,
        'attendances': items,
      });

      setState(() => _isSaving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Attendance recorded successfully!'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      setState(() => _isSaving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateDisplay = DateFormat('EEE, dd MMM yyyy').format(_selectedDate);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance Hub', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (context.watch<AuthProvider>().hasPermission('attendance.mark'))
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary),
              onPressed: _isSaving ? null : _saveAttendance,
              icon: _isSaving
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.save_outlined, size: 18),
              label: const Text('Save Attendance'),
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            // Selectors: Class & Date
            Row(
              children: [
                DropdownButton<int?>(
                  value: _selectedClassId,
                  items: _classes.map((c) {
                    return DropdownMenuItem<int?>(
                      value: c['id'],
                      child: Text('${c['name']} - ${c['section']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    );
                  }).toList(),
                  onChanged: (id) {
                    setState(() => _selectedClassId = id);
                    _loadAttendanceSheet();
                  },
                ),
                const SizedBox(width: 24),
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(dateDisplay),
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _selectedDate,
                      firstDate: DateTime(2025),
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) {
                      setState(() => _selectedDate = picked);
                      _loadAttendanceSheet();
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Students attendance checklist
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _students.isEmpty
                      ? const Center(child: Text('No students in this class.'))
                      : ListView.separated(
                          itemCount: _students.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, i) {
                            final s = _students[i];
                            final sid = s['id'] as int;
                            final currentStatus = _attendanceMap[sid] ?? (_canMark ? 'present' : 'not_marked');

                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                                      child: Text(
                                        (s['full_name'] ?? 'S')[0],
                                        style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(s['full_name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                                          Text('Roll: ${s['roll_number'] ?? 'N/A'}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                                        ],
                                      ),
                                    ),
                                    if (_canMark) ...[
                                      // Status toggle chips
                                      _statusChip(sid, 'present', 'Present', Colors.green, currentStatus == 'present'),
                                      const SizedBox(width: 6),
                                      _statusChip(sid, 'absent', 'Absent', Colors.red, currentStatus == 'absent'),
                                      const SizedBox(width: 6),
                                      _statusChip(sid, 'late', 'Late', Colors.amber, currentStatus == 'late'),
                                    ] else
                                      Text(
                                        _statusLabel(currentStatus),
                                        style: const TextStyle(fontWeight: FontWeight.bold),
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

  String _statusLabel(String status) {
    switch (status) {
      case 'present':
        return 'Present';
      case 'absent':
        return 'Absent';
      case 'late':
        return 'Late';
      case 'excused':
        return 'Excused';
      default:
        return 'Not marked';
    }
  }

  Widget _statusChip(int sid, String status, String label, MaterialColor color, bool isSelected) {
    return FilterChip(
      selected: isSelected,
      label: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : color.shade800)),
      backgroundColor: color.shade50,
      selectedColor: color.shade600,
      checkmarkColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      onSelected: (_) {
        setState(() {
          _attendanceMap[sid] = status;
        });
      },
    );
  }
}
