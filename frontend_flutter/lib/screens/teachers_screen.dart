import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/constants.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../widgets/faculty_form.dart';
import '../widgets/faculty_edit_form.dart';
import '../core/friendly_error.dart';
import '../widgets/eduflow_ui_components.dart';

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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Faculty added')));
      await _loadTeachers();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  Future<void> _editFaculty(Map<String, dynamic> t) async {
    final values = await showFacultyEditForm(context, teacher: t);
    if (values == null) return;
    try {
      await ApiService().put('/teachers/${t['id']}', values);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Faculty updated.')));
      await _loadTeachers();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManage = context.watch<AuthProvider>().hasPermission('teachers.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      body: Stack(
        children: [
          _isLoading
              ? const Center(child: CircularProgressIndicator())
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 80),
                  child: _teachers.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.badge_outlined, size: 48, color: Colors.grey.shade400),
                              const SizedBox(height: 12),
                              Text(
                                canManage ? 'No faculty yet. Tap Add Faculty to create one.' : 'No faculty members listed.',
                                style: TextStyle(color: Colors.grey.shade500),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          physics: const BouncingScrollPhysics(),
                          itemCount: _teachers.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final t = _teachers[i];
                            final name = t['full_name'] ?? 'Faculty';
                            final designation = t['designation'] ?? 'Faculty Member';
                            final dept = t['department_name'] ?? 'General';
                            final code = t['employee_code'] ?? 'N/A';

                            return EduFlowCard(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 20,
                                    backgroundColor: const Color(0xFFE8F8F0),
                                    child: Text(
                                      name.isNotEmpty ? name[0] : 'T',
                                      style: const TextStyle(
                                        color: Color(0xFF10B981),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                            color: isDark ? Colors.white : const Color(0xFF1E1B4B),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '$designation • $dept',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF6B51FF),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'ID: $code',
                                          style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (canManage)
                                    IconButton(
                                      tooltip: 'Edit faculty',
                                      icon: const Icon(Icons.edit_outlined, size: 18),
                                      onPressed: () => _editFaculty(Map<String, dynamic>.from(t as Map)),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
          if (canManage)
            Positioned(
              left: 0,
              right: 0,
              bottom: 16,
              child: Center(
                child: EduFlowPillButton(
                  label: 'Add Faculty',
                  icon: Icons.add_rounded,
                  onPressed: _addFaculty,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
