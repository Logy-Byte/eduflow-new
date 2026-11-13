import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/constants.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  List<dynamic> _classes = [];
  List<dynamic> _slots = [];
  int? _selectedClassId;
  int _selectedDay = 0; // 0=Mon, 1=Tue, 2=Wed, 3=Thu, 4=Fri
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
    if (_selectedClassId == null) return;
    try {
      final resS = await ApiService().get('/timetable', queryParams: {
        'class_id': _selectedClassId,
        'day_of_week': _selectedDay,
      });
      setState(() {
        _slots = resS is List ? resS : [];
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Academic Timetable & Schedule', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            // Controls: Class selector & Day tabs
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
                            selectedColor: AppConstants.primaryLight,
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
                              Text('No periods scheduled for ${_days[_selectedDay]}.', style: TextStyle(color: Colors.grey.shade500)),
                            ],
                          ),
                        )
                      : ListView.separated(
                          itemCount: _slots.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (context, i) {
                            final slot = _slots[i];
                            return Card(
                              child: ListTile(
                                leading: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: AppConstants.primaryLight,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'P${slot['period_number']}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppConstants.primaryIndigo),
                                  ),
                                ),
                                title: Text(slot['subject_name'] ?? 'Subject', style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                  'Teacher: ${slot['teacher_name'] ?? 'Staff'} • Room: ${slot['room_number'] ?? 'Standard'}',
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                ),
                                trailing: Text(
                                  '${slot['start_time']} - ${slot['end_time']}',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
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
