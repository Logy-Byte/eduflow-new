import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../state/hierarchy_provider.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/student_edit_form.dart';
import '../widgets/tier_architecture_widgets.dart';

class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  List<dynamic> _students = [];
  List<dynamic> _classes = [];
  AcademicWing _selectedWing = AcademicWing.general;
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
    int? classId = _classes.isNotEmpty
        ? HierarchyAdapter.asInt(_classes.first['id'])
        : null;
    String? dialogError;
    bool isSaving = false;
    bool hidePassword = true;

    showEduFlowModal(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return EduFlowFormSheet(
              title: 'Admit New Student',
              subtitle:
                  'Enroll student and assign class & initial credentials',
              icon: Icons.person_add_rounded,
              error: dialogError,
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Student Full Name *',
                      hintText: 'e.g. John Doe',
                      prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Student Email *',
                      hintText: 'student@example.com',
                      prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: passCtrl,
                    obscureText: hidePassword,
                    decoration: InputDecoration(
                      labelText: 'First password *',
                      helperText: 'At least 8 characters',
                      prefixIcon:
                          const Icon(Icons.lock_outline_rounded, size: 20),
                      suffixIcon: IconButton(
                        icon: Icon(
                          hidePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 20,
                        ),
                        onPressed: () => setDialogState(
                            () => hidePassword = !hidePassword),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int>(
                    value: classId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Class & Section *',
                      prefixIcon: Icon(Icons.school_outlined, size: 20),
                    ),
                    items: _classes.map((c) {
                      return DropdownMenuItem<int>(
                        value: HierarchyAdapter.asInt(c['id']),
                        child: Text('${c['name']} - ${c['section']}',
                            overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (val) => setDialogState(() => classId = val),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: rollCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Roll Number (e.g. 10A-15)',
                      hintText: '10A-15',
                      prefixIcon: Icon(Icons.badge_outlined, size: 20),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Contact Phone',
                      hintText: '+1 234 567 8900',
                      prefixIcon: Icon(Icons.phone_outlined, size: 20),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: parentCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Parent / Guardian Name',
                      hintText: 'Parent or Guardian Full Name',
                      prefixIcon:
                          Icon(Icons.family_restroom_outlined, size: 20),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (nameCtrl.text.trim().isEmpty ||
                              emailCtrl.text.trim().isEmpty ||
                              classId == null) {
                            setDialogState(() => dialogError =
                                'Please fill mandatory fields.');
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
                            await HierarchyProvider.maybeOf(context,
                                    listen: false)
                                ?.refreshAll(force: true);
                            EduFlowToast.showSuccess(
                              context,
                              'Student admitted successfully.',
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
      EduFlowToast.showSuccess(context, 'Student updated.');
      _loadData();
    } catch (e) {
      if (mounted) {
        EduFlowToast.showError(context, friendlyError(e));
      }
    }
  }

  void _openStudent360Sheet(Map<String, dynamic> s, bool canManage) {
    final auth = context.read<AuthProvider>();
    final orgName = auth.org?.name ?? 'EduFlow Institution';
    final orgSlug = auth.org?.slug ?? 'EDU';
    final admNo = HierarchyAdapter.asStr(
      s['admission_number'] ?? s['roll_number'],
      'ADM-${s['id']}',
    );
    final serial = HierarchyAdapter.generateCredentialSerial(
      orgSlug: orgSlug,
      admissionOrRoll: admNo,
      kind: 'IDC',
    );
    final classLabel =
        '${s['class_name'] ?? 'Assigned Batch'}${s['shift_name'] != null ? ' · ${s['shift_name']}' : ''}';

    showEduFlowModal(
      context: context,
      builder: (ctx) => EduFlowFormSheet(
        title: s['full_name'] ?? 'Student Profile',
        subtitle: 'Tier 6 · Student 360° Record & Digital Credential',
        icon: Icons.badge_rounded,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DigitalIdAndCertificateCard(
              mode: 'id_card',
              institutionName: orgName,
              studentName: s['full_name'] ?? 'Student',
              classLabel: classLabel,
              admissionNumber: admNo,
              serialNumber: serial,
              bloodGroup: s['blood_group']?.toString(),
              emergencyContact: s['phone']?.toString(),
            ),
            const SizedBox(height: 16),
            const Text(
              'Enrollment & Guardian Details',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            _kvRow('Email', '${s['email'] ?? '—'}'),
            _kvRow('Roll Number', '${s['roll_number'] ?? '—'}'),
            _kvRow('Parent / Guardian', '${s['parent_name'] ?? '—'}'),
            _kvRow('Parent Phone', '${s['parent_phone'] ?? s['phone'] ?? '—'}'),
            _kvRow('Status', '${s['status'] ?? 'active'}'.toUpperCase()),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          if (canManage) ...[
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _editStudent(s);
              },
              icon: const Icon(Icons.edit_outlined, size: 17),
              label: const Text('Edit Student'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kvRow(String k, String v) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k,
              style: TextStyle(
                  fontSize: 12.5, color: TierPalette.textSecondary(isDark))),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              v,
              style:
                  const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final instType = auth.org?.institutionType;

    final classWingMap = <int, AcademicWing>{};
    for (final c in _classes) {
      if (c is! Map) continue;
      final cid = HierarchyAdapter.asInt(c['id']);
      if (cid != null) {
        classWingMap[cid] = HierarchyAdapter.classifyClassWing(
          Map<String, dynamic>.from(c),
          institutionType: instType,
        );
      }
    }

    final filteredStudents = _students.where((raw) {
      if (raw is! Map) return false;
      if (_selectedWing == AcademicWing.general) return true;
      final cid = HierarchyAdapter.asInt(raw['class_id']);
      final w = (cid != null ? classWingMap[cid] : null) ??
          HierarchyAdapter.classifyClassWing(
            {'name': raw['class_name'] ?? ''},
            institutionType: instType,
          );
      return w == _selectedWing;
    }).toList();

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: _showAdmitDialog,
              icon: const Icon(Icons.add),
              label: const Text('Add student'),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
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
            Container(
              decoration: BoxDecoration(
                color: TierPalette.surfaceCard(isDark),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: TierPalette.hairlineBorder(isDark)),
                boxShadow: isDark
                    ? null
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'Search students...',
                  hintStyle: TextStyle(
                      fontSize: 14, color: TierPalette.textSecondary(isDark)),
                  prefixIcon: Icon(Icons.search_rounded,
                      size: 20, color: TierPalette.textSecondary(isDark)),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                onChanged: (val) {
                  _searchQuery = val;
                  _loadData();
                },
              ),
            ),
            const SizedBox(height: 10),

            if (_classes.isNotEmpty) ...[
              EduFlowFilterTabs<AcademicWing>(
                items: [
                  AcademicWing.general,
                  ...AcademicWing.operationalWings,
                ],
                selectedItem: _selectedWing,
                labelBuilder: (w) => w.shortLabel,
                onSelected: (w) => setState(() => _selectedWing = w),
              ),
              const SizedBox(height: 10),
            ],

            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  _classFilterPill(
                    label: 'All (${filteredStudents.length})',
                    isSelected: _selectedClassId == null,
                    isDark: isDark,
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
                        isDark: isDark,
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

            Expanded(
              child: filteredStudents.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.school_outlined,
                              size: 48,
                              color: TierPalette.textSecondary(isDark)),
                          const SizedBox(height: 12),
                          Text(
                            _error == null
                                ? 'No students found.'
                                : 'Student records unavailable.',
                            style: TextStyle(
                                color: TierPalette.textSecondary(isDark)),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      physics: const BouncingScrollPhysics(),
                      itemCount: filteredStudents.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final s = Map<String, dynamic>.from(
                            filteredStudents[i] as Map);
                        final name = s['full_name'] ?? 'Student';
                        final className =
                            s['class_name'] ?? 'Class not assigned';
                        final roll = s['roll_number']?.toString();
                        final status =
                            (s['status'] ?? '').toString().toLowerCase();
                        final isPending = status == 'pending';

                        const iconColors = [
                          Color(0xFF6B51FF),
                          Color(0xFF10B981),
                          Color(0xFFF59E0B),
                          Color(0xFF0284C7),
                          Color(0xFFEC4899),
                        ];
                        final accentColor = iconColors[i % iconColors.length];

                        return EduFlowCard(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          onTap: () => _openStudent360Sheet(s, canManage),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 20,
                                backgroundColor:
                                    TierPalette.softTint(accentColor, isDark),
                                child: Text(
                                  name.isNotEmpty ? name[0] : 'S',
                                  style: TextStyle(
                                    color: accentColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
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
                                        color: TierPalette.textPrimary(isDark),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      roll != null && roll.isNotEmpty
                                          ? '$className • Roll $roll'
                                          : className,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color:
                                            TierPalette.textSecondary(isDark),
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
    );
  }

  Widget _classFilterPill({
    required String label,
    required bool isSelected,
    required bool isDark,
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
            color: isSelected
                ? (isDark
                    ? Theme.of(context).colorScheme.primary
                    : const Color(0xFF2E236C))
                : TierPalette.pillSurface(isDark),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected
                  ? Colors.white
                  : TierPalette.textSecondary(isDark),
            ),
          ),
        ),
      ),
    );
  }
}
