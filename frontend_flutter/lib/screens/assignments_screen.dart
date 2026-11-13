import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../state/auth_provider.dart';

class AssignmentsScreen extends StatefulWidget {
  const AssignmentsScreen({super.key});

  @override
  State<AssignmentsScreen> createState() => _AssignmentsScreenState();
}

class _AssignmentsScreenState extends State<AssignmentsScreen> {
  List<dynamic> _assignments = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAssignments();
  }

  Future<void> _loadAssignments() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/assignments');
      setState(() {
        _assignments = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  void _showCreateAssignmentDialog() {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final marksCtrl = TextEditingController(text: '50');
    DateTime dueDate = DateTime.now().add(const Duration(days: 4));

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Publish Coursework Assignment', style: TextStyle(fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: titleCtrl,
                        decoration: const InputDecoration(labelText: 'Assignment Title *'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(labelText: 'Instructions / Problem Statement *'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: marksCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Maximum Marks (e.g. 50, 100)'),
                      ),
                      const SizedBox(height: 12),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Submission Due Date:'),
                        subtitle: Text(DateFormat('EEE, dd MMM yyyy').format(dueDate)),
                        trailing: IconButton(
                          icon: const Icon(Icons.calendar_month),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: dueDate,
                              firstDate: DateTime.now(),
                              lastDate: DateTime(2028),
                            );
                            if (picked != null) setDialogState(() => dueDate = picked);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppConstants.primaryIndigo),
                  onPressed: () async {
                    if (titleCtrl.text.isEmpty) return;
                    try {
                      // Fetch first class and subject as defaults
                      final classes = await ApiService().get('/classes');
                      final subjects = await ApiService().get('/subjects');
                      final cid = (classes is List && classes.isNotEmpty) ? classes.first['id'] : 1;
                      final sid = (subjects is List && subjects.isNotEmpty) ? subjects.first['id'] : 1;

                      await ApiService().post('/assignments', {
                        'class_id': cid,
                        'subject_id': sid,
                        'title': titleCtrl.text.trim(),
                        'description': descCtrl.text.trim(),
                        'due_date': dueDate.toIso8601String(),
                        'max_marks': double.tryParse(marksCtrl.text.trim()) ?? 50.0,
                      });
                      Navigator.pop(ctx);
                      _loadAssignments();
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
                    }
                  },
                  child: const Text('Publish Assignment'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canCreate = auth.hasPermission('assignments.create');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Coursework & LMS Assignments', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (canCreate)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppConstants.primaryIndigo),
                onPressed: _showCreateAssignmentDialog,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New Assignment'),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _assignments.isEmpty
              ? const Center(child: Text('No active assignments.'))
              : ListView.separated(
                  padding: const EdgeInsets.all(24),
                  itemCount: _assignments.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, i) {
                    final a = _assignments[i];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppConstants.primaryLight,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    a['subject_name'] ?? 'Coursework',
                                    style: const TextStyle(color: AppConstants.primaryIndigo, fontWeight: FontWeight.bold, fontSize: 11),
                                  ),
                                ),
                                Text(
                                  'Max Marks: ${a['max_marks']}',
                                  style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey.shade600, fontSize: 12),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              a['title'] ?? '',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            if (a['description'] != null && a['description'].toString().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                a['description'],
                                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Teacher: ${a['teacher_name'] ?? 'Faculty'} • Class: ${a['class_name'] ?? 'Class'}',
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.shade50,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '${a['submissions_count'] ?? 0} Submissions',
                                    style: TextStyle(color: Colors.blue.shade800, fontWeight: FontWeight.bold, fontSize: 11),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
