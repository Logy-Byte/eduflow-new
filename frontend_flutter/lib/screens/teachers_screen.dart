import 'package:flutter/material.dart';
import '../core/constants.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../widgets/faculty_form.dart';
import '../widgets/faculty_edit_form.dart';
import '../core/friendly_error.dart';

class TeachersScreen extends StatefulWidget {
  const TeachersScreen({super.key});

  @override
  State<TeachersScreen> createState() => _TeachersScreenState();
}

class _TeachersScreenState extends State<TeachersScreen> {
  List<dynamic> _teachers = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadTeachers();
  }

  Future<void> _loadTeachers() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/teachers');
      setState(() {
        _teachers = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _addFaculty() async {
    final values = await showFacultyForm(context);
    if (values == null) return;
    try {
      await ApiService().post('/teachers', values);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Faculty added')));
      await _loadTeachers();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  Future<void> _editFaculty(Map<String, dynamic> t) async {
    final values = await showFacultyEditForm(context, teacher: t);
    if (values == null) return;
    try {
      await ApiService().put('/teachers/${t['id']}', values);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Faculty updated.')));
      await _loadTeachers();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManage =
        context.watch<AuthProvider>().hasPermission('teachers.manage');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Faculty & Teaching Staff', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: _addFaculty,
              icon: const Icon(Icons.add),
              label: const Text('Add faculty'),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: _teachers.isEmpty
                  ? Center(child: Text(canManage ? 'No faculty yet. Tap Add faculty to create one.' : 'No faculty members listed.'))
                  : GridView.builder(
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 380,
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                        childAspectRatio: 1.8,
                      ),
                      itemCount: _teachers.length,
                      itemBuilder: (context, i) {
                        final t = _teachers[i];
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 24,
                                  backgroundColor: AppConstants.accentEmerald.withOpacity(0.15),
                                  child: Text(
                                    (t['full_name'] ?? 'T')[0],
                                    style: const TextStyle(
                                      color: AppConstants.accentEmerald,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 18,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            t['full_name'] ?? '',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            t['designation'] ?? 'Faculty Member',
                                            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'Dept: ${t['department_name'] ?? 'General'}',
                                            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        'Code: ${t['employee_code'] ?? 'N/A'} • ${t['email'] ?? ''}',
                                        style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                if (canManage)
                                  IconButton(
                                    tooltip: 'Edit faculty',
                                    icon: const Icon(Icons.edit_outlined, size: 20),
                                    onPressed: () => _editFaculty(Map<String, dynamic>.from(t as Map)),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
