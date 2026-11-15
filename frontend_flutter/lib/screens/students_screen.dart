import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../core/friendly_error.dart';
import '../widgets/student_edit_form.dart';

class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  List<dynamic> _students = [];
  List<dynamic> _classes = [];
  int? _selectedClassId;
  String _searchQuery = '';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final classRes = await ApiService().get('/classes');
      final studRes = await ApiService().get('/students', queryParams: {
        if (_selectedClassId != null) 'class_id': _selectedClassId,
        if (_searchQuery.isNotEmpty) 'search': _searchQuery,
      });

      setState(() {
        _classes = classRes is List ? classRes : [];
        _students = studRes is List ? studRes : [];
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  void _showAdmitDialog() {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final rollCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final parentCtrl = TextEditingController();
    int? classId = _classes.isNotEmpty ? _classes.first['id'] : null;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Admit New Student', style: TextStyle(fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: nameCtrl,
                        decoration: const InputDecoration(labelText: 'Student Full Name *'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: emailCtrl,
                        decoration: const InputDecoration(labelText: 'Student Email *'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: passCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'First password *',
                          helperText: 'At least 8 characters',
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        value: classId,
                        decoration: const InputDecoration(labelText: 'Class & Section *'),
                        items: _classes.map((c) {
                          return DropdownMenuItem<int>(
                            value: c['id'],
                            child: Text('${c['name']} - ${c['section']}'),
                          );
                        }).toList(),
                        onChanged: (val) => setDialogState(() => classId = val),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: rollCtrl,
                        decoration: const InputDecoration(labelText: 'Roll Number (e.g. 10A-15)'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: phoneCtrl,
                        decoration: const InputDecoration(labelText: 'Contact Phone'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: parentCtrl,
                        decoration: const InputDecoration(labelText: 'Parent / Guardian Name'),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary),
                  onPressed: () async {
                    if (nameCtrl.text.isEmpty || emailCtrl.text.isEmpty || classId == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please fill mandatory fields.')),
                      );
                      return;
                    }
                    if (passCtrl.text.length < 8) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Use a first password of at least 8 characters.')),
                      );
                      return;
                    }
                    try {
                      await ApiService().post('/students', {
                        'password': passCtrl.text,
                        'full_name': nameCtrl.text.trim(),
                        'email': emailCtrl.text.trim(),
                        'class_id': classId,
                        'roll_number': rollCtrl.text.trim(),
                        'phone': phoneCtrl.text.trim(),
                        'parent_name': parentCtrl.text.trim(),
                      });
                      Navigator.pop(ctx);
                      _loadData();
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
                    }
                  },
                  child: const Text('Admit Student'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _editStudent(Map<String, dynamic> s) async {
    final data = await showStudentEditForm(context, student: s, classes: _classes);
    if (data == null) return;
    try {
      await ApiService().put('/students/${s['id']}', data);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Student updated.')));
      _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Directory & Admissions', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (canManage)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary),
                onPressed: _showAdmitDialog,
                icon: const Icon(Icons.person_add_alt, size: 18),
                label: const Text('Admit Student'),
              ),
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            // Filter Bar
            Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Search by student name or roll number...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    onChanged: (val) {
                      _searchQuery = val;
                      _loadData();
                    },
                  ),
                ),
                const SizedBox(width: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int?>(
                      value: _selectedClassId,
                      hint: const Text('All Classes'),
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('All Classes')),
                        ..._classes.map((c) {
                          return DropdownMenuItem<int?>(
                            value: c['id'],
                            child: Text('${c['name']} - ${c['section']}'),
                          );
                        }),
                      ],
                      onChanged: (val) {
                        setState(() => _selectedClassId = val);
                        _loadData();
                      },
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Students Table / List
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _students.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.school_outlined, size: 48, color: Colors.grey.shade400),
                              const SizedBox(height: 12),
                              Text('No students found.', style: TextStyle(color: Colors.grey.shade500)),
                            ],
                          ),
                        )
                      : ListView.separated(
                          itemCount: _students.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, i) {
                            final s = _students[i];
                            return Card(
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                                  child: Text(
                                    (s['full_name'] ?? 'S')[0],
                                    style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold),
                                  ),
                                ),
                                title: Text(s['full_name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                  'Class: ${s['class_name'] ?? 'N/A'} • Roll: ${s['roll_number'] ?? 'N/A'} • Parent: ${s['parent_name'] ?? 'N/A'}',
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade50,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Colors.green.shade200),
                                      ),
                                      child: Text(
                                        (s['status'] ?? 'Active').toUpperCase(),
                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green.shade800),
                                      ),
                                    ),
                                    if (canManage)
                                      IconButton(
                                        tooltip: 'Edit student',
                                        icon: const Icon(Icons.edit_outlined, size: 20),
                                        onPressed: () => _editStudent(Map<String, dynamic>.from(s as Map)),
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
