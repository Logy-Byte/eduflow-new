import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../widgets/student_edit_form.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_ui_components.dart';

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
  String? _error;
  bool _requiresSignIn = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _requiresSignIn = false;
    });
    try {
      final classRes = await ApiService().get('/classes');
      final studRes = await ApiService().get('/students', queryParams: {
        if (_selectedClassId != null) 'class_id': _selectedClassId,
        if (_searchQuery.isNotEmpty) 'search': _searchQuery,
      });

      if (!mounted) return;
      setState(() {
        _classes = classRes is List ? classRes : [];
        _students = studRes is List ? studRes : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _requiresSignIn = e is ApiException && e.statusCode == 401;
        _isLoading = false;
      });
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
    String? dialogError;
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: const Text('Admit New Student',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (dialogError != null) ...[
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.error_outline,
                                  size: 20,
                                  color: Theme.of(context).colorScheme.error),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  dialogError!,
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onErrorContainer,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      TextField(
                        controller: nameCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Student Full Name *'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: emailCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Student Email *'),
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
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Class & Section *'),
                        items: _classes.map((c) {
                          return DropdownMenuItem<int>(
                            value: c['id'],
                            child: Text('${c['name']} - ${c['section']}',
                                overflow: TextOverflow.ellipsis),
                          );
                        }).toList(),
                        onChanged: (val) => setDialogState(() => classId = val),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: rollCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Roll Number (e.g. 10A-15)'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: phoneCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Contact Phone'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: parentCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Parent / Guardian Name'),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF5038ED),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (nameCtrl.text.trim().isEmpty ||
                              emailCtrl.text.trim().isEmpty ||
                              classId == null) {
                            setDialogState(() =>
                                dialogError = 'Please fill mandatory fields.');
                            return;
                          }
                          if (passCtrl.text.length < 8) {
                            setDialogState(() => dialogError =
                                'Use a first password of at least 8 characters.');
                            return;
                          }
                          setDialogState(() {
                            isSaving = true;
                            dialogError = null;
                          });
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
                            if (!mounted) return;
                            Navigator.pop(ctx);
                            _loadData();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content:
                                      Text('Student admitted successfully.')),
                            );
                          } catch (e) {
                            setDialogState(() {
                              isSaving = false;
                              dialogError = friendlyError(e);
                            });
                          }
                        },
                  child: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Admit Student'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _editStudent(Map<String, dynamic> s) async {
    final data =
        await showStudentEditForm(context, student: s, classes: _classes);
    if (data == null) return;
    try {
      await ApiService().put('/students/${s['id']}', data);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Student updated.')));
      _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      body: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_isLoading) ...[
                  const LinearProgressIndicator(minHeight: 2),
                  const SizedBox(height: 12),
                ],
                if (_error != null) ...[
                  ApiErrorNotice(
                    message: _error!,
                    onRetry: _loadData,
                    requiresSignIn: _requiresSignIn,
                  ),
                  const SizedBox(height: 12),
                ],
                // Search Field (Figma Rounded Pill Box)
                Container(
                  decoration: BoxDecoration(
                    color: isDark ? AppConstants.darkSurface : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Search students...',
                      hintStyle:
                          TextStyle(fontSize: 14, color: Colors.grey.shade400),
                      prefixIcon: Icon(Icons.search_rounded,
                          size: 20, color: Colors.grey.shade400),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                    ),
                    onChanged: (val) {
                      _searchQuery = val;
                      _loadData();
                    },
                  ),
                ),
                const SizedBox(height: 14),

                // Horizontal Class Filter Tabs (All, Class 1, Class 2...)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      _classFilterPill(
                        label: 'All (${_students.length})',
                        isSelected: _selectedClassId == null,
                        onTap: () {
                          setState(() => _selectedClassId = null);
                          _loadData();
                        },
                      ),
                      ..._classes.map((c) {
                        final isSelected = _selectedClassId == c['id'];
                        final className = '${c['name']}';
                        return Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: _classFilterPill(
                            label: className,
                            isSelected: isSelected,
                            onTap: () {
                              setState(() => _selectedClassId = c['id']);
                              _loadData();
                            },
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Student Cards List
                Expanded(
                  child: _students.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.school_outlined,
                                  size: 48, color: Colors.grey.shade400),
                              const SizedBox(height: 12),
                              Text(
                                _error == null
                                    ? 'No students found.'
                                    : 'Student records unavailable.',
                                style: TextStyle(color: Colors.grey.shade500),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          physics: const BouncingScrollPhysics(),
                          itemCount: _students.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final s = _students[i];
                            final name = s['full_name'] ?? 'Student';
                            final className =
                                s['class_name'] ?? 'Class not assigned';
                            final section = s['section'] ?? '—';
                            final status =
                                (s['status'] ?? '').toString().toLowerCase();
                            final isPending = status == 'pending';

                            // Color avatar background based on index
                            final avatarColors = [
                              const Color(0xFFF0EDFF),
                              const Color(0xFFE8F8F0),
                              const Color(0xFFFFF7ED),
                              const Color(0xFFE0F2FE),
                              const Color(0xFFFDF2F8),
                            ];
                            final iconColors = [
                              const Color(0xFF6B51FF),
                              const Color(0xFF10B981),
                              const Color(0xFFF59E0B),
                              const Color(0xFF0284C7),
                              const Color(0xFFEC4899),
                            ];
                            final colorIndex = i % avatarColors.length;

                            return EduFlowCard(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              onTap: canManage
                                  ? () => _editStudent(
                                      Map<String, dynamic>.from(s as Map))
                                  : null,
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 20,
                                    backgroundColor: avatarColors[colorIndex],
                                    child: Text(
                                      name.isNotEmpty ? name[0] : 'S',
                                      style: TextStyle(
                                        color: iconColors[colorIndex],
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                            color: isDark
                                                ? Colors.white
                                                : const Color(0xFF1E1B4B),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '$className - $section',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey.shade500,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isPending)
                                    EduFlowStatusBadge.pending(
                                        label: 'Pending', showArrow: true)
                                  else if (status == 'active')
                                    EduFlowStatusBadge.active(
                                        label: 'Active', showArrow: true),
                                  if (status.isNotEmpty &&
                                      status != 'pending' &&
                                      status != 'active')
                                    EduFlowStatusBadge(
                                        label: status.toUpperCase()),
                                  if (status.isEmpty)
                                    const EduFlowStatusBadge(label: 'UNKNOWN'),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),

          // Floating "+ Add Student" Pill Button at Bottom Center
          if (canManage)
            Positioned(
              left: 0,
              right: 0,
              bottom: 16,
              child: Center(
                child: EduFlowPillButton(
                  label: 'Add Student',
                  icon: Icons.add_rounded,
                  onPressed: _showAdmitDialog,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _classFilterPill({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color:
                isSelected ? const Color(0xFF2E236C) : const Color(0xFFF1F3F9),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected ? Colors.white : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }
}
