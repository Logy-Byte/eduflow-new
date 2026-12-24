import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/eduflow_toast.dart';

/// Guardians: the adults responsible for a student, and the siblings they share.
class GuardiansScreen extends StatefulWidget {
  const GuardiansScreen({super.key});

  @override
  State<GuardiansScreen> createState() => _GuardiansScreenState();
}

class _GuardiansScreenState extends State<GuardiansScreen> {
  static const _relations = ['father', 'mother', 'guardian', 'other'];

  bool _isLoading = true;
  bool _busy = false;
  int _guardianRequest = 0;
  bool _guardianLoading = false;
  String? _guardianError;
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _guardians = [];
  Map<String, dynamic>? _student;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/students');
      if (!mounted) return;
      setState(() {
        _students = (res is List ? res : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  List<Map<String, dynamic>> get _filtered {
    final term = _search.text.trim().toLowerCase();
    if (term.isEmpty) return _students;
    return _students.where((s) {
      final name = s['full_name']?.toString().toLowerCase() ?? '';
      final roll = s['roll_number']?.toString().toLowerCase() ?? '';
      final cls = s['class_name']?.toString().toLowerCase() ?? '';
      return name.contains(term) || roll.contains(term) || cls.contains(term);
    }).toList();
  }

  Future<void> _pickStudent(Map<String, dynamic> student) async {
    if (!mounted) return;
    final request = ++_guardianRequest;
    setState(() {
      _student = student;
      _guardians = [];
      _guardianLoading = true;
      _guardianError = null;
    });
    try {
      final res =
          await ApiService().get('/guardians/students/${student['id']}');
      if (!mounted || request != _guardianRequest) return;
      setState(() {
        _guardianLoading = false;
        _guardians = (res is Map && res['guardians'] is List)
            ? (res['guardians'] as List)
                .map((e) => e as Map<String, dynamic>)
                .toList()
            : <Map<String, dynamic>>[];
      });
    } catch (e) {
      if (!mounted || request != _guardianRequest) return;
      setState(() {
        _guardianLoading = false;
        _guardianError = friendlyError(e);
      });
    }
  }

  Future<void> _addGuardian() async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _GuardianDialog(relations: _relations),
    );
    if (values == null) return;
    setState(() => _busy = true);
    try {
      await ApiService().post('/guardians/students/${_student!['id']}', values);
      _toast('Guardian added');
      await _pickStudent(_student!);
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _linkExisting() async {
    List<Map<String, dynamic>> candidates = [];
    try {
      final res = await ApiService().get('/guardians');
      candidates = (res is List ? res : [])
          .map((e) => e as Map<String, dynamic>)
          .toList();
    } catch (e) {
      _toast(friendlyError(e));
      return;
    }
    if (!mounted) return;
    final chosen = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Link an existing guardian'),
        content: SizedBox(
          width: 460,
          height: 360,
          child: candidates.isEmpty
              ? const Center(
                  child: Text('No guardians on file yet.',
                      style: TextStyle(fontSize: 13)))
              : ListView.builder(
                  itemCount: candidates.length,
                  itemBuilder: (context, i) {
                    final guardian = candidates[i];
                    final children = guardian['siblings'] is List
                        ? guardian['siblings'] as List
                        : const [];
                    return ListTile(
                      dense: true,
                      title: Text(guardian['full_name']?.toString() ?? '',
                          style: const TextStyle(fontSize: 13)),
                      subtitle: Text(
                          [
                            guardian['relation']?.toString() ?? '',
                            guardian['phone']?.toString() ?? '',
                            if (children.isNotEmpty)
                              'covers ${children.length} child(ren)',
                          ].join(' · '),
                          style: const TextStyle(fontSize: 11)),
                      onTap: () => Navigator.pop(ctx, guardian),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (chosen == null) return;
    setState(() => _busy = true);
    try {
      await ApiService()
          .post('/guardians/${chosen['id']}/students/${_student!['id']}', {});
      _toast('Guardian linked');
      await _pickStudent(_student!);
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlink(Map<String, dynamic> guardian) async {
    try {
      final res = await ApiService()
          .delete('/guardians/students/${_student!['id']}/${guardian['id']}');
      final stillHas = res is Map && res['guardian_still_has_students'] == true;
      _toast(stillHas
          ? 'Unlinked. That guardian still covers another child.'
          : 'Unlinked');
      await _pickStudent(_student!);
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Guardians',
      subtitle: 'Parents and guardians, and the siblings who share them',
      icon: Icons.family_restroom_rounded,
      onReload: _load,
      floatingActionButton: _student == null || !canManage
          ? null
          : EduFlowAdaptiveFab(
              onPressed: _busy || _guardianLoading || _guardianError != null
                  ? null
                  : _addGuardian,
              icon: const Icon(Icons.add),
              label: const Text('Add a guardian'),
            ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(builder: (context, bounds) {
              final wide = bounds.maxWidth >= 700;
              return Padding(
                padding: EdgeInsets.all(wide ? 20 : 12),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                            SizedBox(
                                width: 300, child: _studentDirectory(isDark)),
                            const SizedBox(width: 16),
                            Expanded(child: _detail(isDark, canManage)),
                          ])
                    : _student == null
                        ? _studentDirectory(isDark)
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                    icon:
                                        const Icon(Icons.chevron_left_rounded),
                                    label: const Text('All students'),
                                    onPressed: _busy
                                        ? null
                                        : () {
                                            _guardianRequest++;
                                            setState(() {
                                              _student = null;
                                              _guardians = [];
                                              _guardianLoading = false;
                                              _guardianError = null;
                                            });
                                          },
                                  ),
                                ),
                                Expanded(child: _detail(isDark, canManage)),
                              ]),
              );
            }),
    );
  }

  Widget _studentDirectory(bool isDark) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RoundedExpandableSearch(
            controller: _search,
            hintText: 'Find a student',
            initiallyExpanded: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _filtered.isEmpty
                ? const Center(child: Text('No students match that search.'))
                : ListView.builder(
                    itemCount: _filtered.length,
                    itemBuilder: (context, i) {
                      final student = _filtered[i];
                      return ListTile(
                        selected: student['id'] == _student?['id'],
                        title: Text(student['full_name']?.toString() ??
                            'Unknown student'),
                        subtitle: Text([
                          if (student['class_name'] != null)
                            student['class_name'].toString(),
                          if (student['roll_number'] != null)
                            'Roll ${student['roll_number']}',
                        ].join(' · ')),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _busy ? null : () => _pickStudent(student),
                      );
                    },
                  ),
          ),
        ],
      );

  Widget _detail(bool isDark, bool canManage) {
    if (_student == null) {
      return Center(
        child: Text(
          'Pick a student to see the adults responsible for them. A guardian is one record shared by every child they cover, so a corrected phone number is corrected for all of them.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
        ),
      );
    }
    if (_guardianLoading)
      return const Center(child: CircularProgressIndicator());
    if (_guardianError != null)
      return Center(
          child: TextButton(
        onPressed: () => _pickStudent(_student!),
        child: Text('Could not load guardians. Try again.\n$_guardianError'),
      ));
    return EduFlowModuleListView(
      children: [
        Text(_student!['full_name']?.toString() ?? '',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        Text(_student!['class_name']?.toString() ?? '',
            style: TextStyle(
                fontSize: 12, color: isDark ? Colors.white70 : Colors.black54)),
        const SizedBox(height: 12),
        if (canManage)
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _linkExisting,
                icon: const Icon(Icons.link_rounded, size: 18),
                label: const Text('Link an existing guardian'),
              ),
            ],
          ),
        const SizedBox(height: 12),
        if (_guardians.isEmpty)
          Text(
            'No guardian on file for this student yet. Add the father, the mother and any guardian, each with their own phone and email.',
            style: TextStyle(
                fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
          )
        else
          ..._guardians.map((guardian) {
            final siblings = guardian['siblings'] is List
                ? guardian['siblings'] as List
                : const [];
            return Card(
              child: ListTile(
                leading: Icon(guardian['is_primary'] == true
                    ? Icons.star_rounded
                    : Icons.person_outline_rounded),
                title: Text(
                  '${guardian['full_name'] ?? ''} · ${guardian['relation'] ?? ''}'
                  '${guardian['is_primary'] == true ? ' · primary contact' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text([
                  guardian['phone']?.toString() ?? '',
                  if (guardian['email'] != null) guardian['email'].toString(),
                  if (guardian['occupation'] != null)
                    guardian['occupation'].toString(),
                  if (siblings.isNotEmpty)
                    'also covers ${siblings.map((s) => (s as Map)['name']).join(', ')}',
                ].where((s) => s.isNotEmpty).join(' · ')),
                trailing: canManage
                    ? IconButton(
                        tooltip: 'Unlink from this student',
                        icon: const Icon(Icons.link_off_rounded),
                        onPressed: _busy ? null : () => _unlink(guardian),
                      )
                    : null,
              ),
            );
          }),
        const SizedBox(height: 40),
      ],
    );
  }
}

class _GuardianDialog extends StatefulWidget {
  const _GuardianDialog({required this.relations});

  final List<String> relations;

  @override
  State<_GuardianDialog> createState() => _GuardianDialogState();
}

class _GuardianDialogState extends State<_GuardianDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _occupation = TextEditingController();
  String _relation = 'father';
  bool _primary = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _occupation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add a guardian'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Full name'),
                validator: (v) =>
                    (v ?? '').trim().length < 2 ? 'Enter the name' : null,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _relation,
                decoration: const InputDecoration(labelText: 'Relation'),
                items: widget.relations
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: (v) => setState(() => _relation = v ?? 'father'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone'),
                validator: (v) {
                  final digits = (v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                  return digits.length < 6 ? 'Enter a phone number' : null;
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration:
                    const InputDecoration(labelText: 'Email (optional)'),
                validator: (v) {
                  final text = (v ?? '').trim();
                  if (text.isEmpty) return null;
                  return text.contains('@') ? null : 'Enter a valid email';
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _occupation,
                decoration:
                    const InputDecoration(labelText: 'Occupation (optional)'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _primary,
                onChanged: (v) => setState(() => _primary = v),
                title: const Text('Primary contact for this student',
                    style: TextStyle(fontSize: 13)),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'full_name': _name.text.trim(),
              'relation': _relation,
              'phone': _phone.text.trim(),
              'is_primary': _primary,
              if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
              if (_occupation.text.trim().isNotEmpty)
                'occupation': _occupation.text.trim(),
            });
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
