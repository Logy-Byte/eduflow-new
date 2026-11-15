import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../state/auth_provider.dart';
import '../widgets/crud_dialogs.dart';
import '../widgets/appearance_card.dart';
import '../widgets/setup_forms.dart';
import '../widgets/board_form.dart';
import '../widgets/campus_forms.dart';
import '../widgets/plans_view.dart';
import '../widgets/role_forms.dart';
import '../core/friendly_error.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  List<dynamic> _roles = [];
  List<dynamic> _years = [];
  List<dynamic> _shifts = [];
  String? _setupError;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/users/roles');
      if (!mounted) return;
      setState(() {
        _roles = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
    await _loadSetup();
  }

  Future<void> _loadSetup() async {
    try {
      final years = await ApiService().get('/academic-years');
      final shifts = await ApiService().get('/shifts');
      if (!mounted) return;
      setState(() {
        _years = years is List ? years : [];
        _shifts = shifts is List ? shifts : [];
        _setupError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _setupError = friendlyError(e));
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _saveYear({Map<String, dynamic>? existing}) async {
    final values = await showAcademicYearForm(context, initial: existing);
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/academic-years', values);
      } else {
        await ApiService().put('/academic-years/${existing['id']}', values);
      }
      _toast(existing == null ? 'Academic year added' : 'Academic year saved');
      await _loadSetup();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _deleteYear(Map<String, dynamic> y) async {
    final ok = await confirmDelete(
      context,
      title: 'Delete academic year?',
      message: 'Delete ${y['name']}? This cannot be undone.',
    );
    if (!ok) return;
    try {
      await ApiService().delete('/academic-years/${y['id']}');
      _toast('Academic year deleted');
      await _loadSetup();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _saveShift({Map<String, dynamic>? existing}) async {
    final values = await showShiftForm(context, initial: existing);
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/shifts', values);
      } else {
        await ApiService().put('/shifts/${existing['id']}', values);
      }
      _toast(existing == null ? 'Shift added' : 'Shift saved');
      await _loadSetup();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _deactivateShift(Map<String, dynamic> sh) async {
    final ok = await confirmDelete(
      context,
      title: 'Deactivate shift?',
      message: '${sh['name']} will be hidden from the shift list. Existing records keep their link to it.',
      confirmLabel: 'Deactivate',
    );
    if (!ok) return;
    try {
      await ApiService().delete('/shifts/${sh['id']}');
      _toast('Shift deactivated');
      await _loadSetup();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Widget _sectionHeader(String title, bool canAdd, VoidCallback onAdd, String addLabel) {
    return Row(
      children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        if (canAdd) TextButton.icon(onPressed: onAdd, icon: const Icon(Icons.add, size: 18), label: Text(addLabel)),
      ],
    );
  }

  Widget _rowMenu(bool canEdit, VoidCallback onEdit, VoidCallback onDelete, String deleteLabel) {
    if (!canEdit) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'edit', child: Text('Edit')),
        PopupMenuItem(value: 'delete', child: Text(deleteLabel)),
      ],
    );
  }

  List<Widget> _setupSections(AuthProvider auth) {
    final canYears = auth.hasPermission('settings.manage');
    final canShifts = auth.hasPermission('classes.manage');
    final canCampuses = auth.hasPermission('campuses.manage');
    return [
      _sectionHeader('Academic years', canYears, () => _saveYear(), 'Add year'),
      if (_setupError != null)
        Row(children: [
          Expanded(child: Text(_setupError!, style: const TextStyle(color: Colors.red))),
          TextButton(onPressed: _loadSetup, child: const Text('Try again')),
        ]),
      if (_setupError == null && _years.isEmpty)
        Text('No academic years yet.', style: TextStyle(color: Colors.grey.shade600)),
      for (final y in _years)
        Card(
          child: ListTile(
            title: Text('${y['name']}${y['is_current'] == true ? '  (current)' : ''}'),
            subtitle: Text('${y['start_date']} to ${y['end_date']}'),
            trailing: _rowMenu(canYears, () => _saveYear(existing: Map<String, dynamic>.from(y)),
                () => _deleteYear(Map<String, dynamic>.from(y)), 'Delete'),
          ),
        ),
      const SizedBox(height: 24),
      _sectionHeader('Shifts', canShifts, () => _saveShift(), 'Add shift'),
      if (_setupError == null && _shifts.isEmpty)
        Text('No active shifts yet.', style: TextStyle(color: Colors.grey.shade600)),
      for (final sh in _shifts)
        Card(
          child: ListTile(
            title: Text('${sh['name']}'),
            subtitle: Text('${shiftTypeLabel('${sh['shift_type']}')}  ${sh['start_time']} - ${sh['end_time']}'),
            trailing: _rowMenu(canShifts, () => _saveShift(existing: Map<String, dynamic>.from(sh)),
                () => _deactivateShift(Map<String, dynamic>.from(sh)), 'Deactivate'),
          ),
        ),
      const SizedBox(height: 24),
      _sectionHeader('Campuses', canCampuses, () => _addCampus(auth), 'Add campus'),
      if (auth.campuses.isEmpty)
        Text('No campuses yet.', style: TextStyle(color: Colors.grey.shade600)),
      for (final c in auth.campuses)
        Card(
          child: ListTile(
            leading: const Icon(Icons.apartment_outlined),
            title: Text(c.name),
            subtitle: Text([
              if (c.isMain) 'Main campus',
              if ((c.code ?? '').isNotEmpty) 'Code ${c.code}',
            ].join(' - ')),
          ),
        ),
      const SizedBox(height: 24),
    ];
  }

  Future<void> _addCampus(AuthProvider auth) async {
    final values = await showCampusForm(context);
    if (values == null) return;
    try {
      await ApiService().post('/campuses', values);
      await auth.refreshCampuses();
      _toast('Campus added.');
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _editBoard(AuthProvider auth) async {
    final board = await showBoardForm(context, current: auth.org?.boardAffiliation);
    if (board == null) return;
    try {
      await auth.updateBoard(board);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Board saved.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final org = auth.org;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Institution Settings & Access Governance', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AppearanceCard(),
                  const SizedBox(height: 16),
                  // School Profile Card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Institution Profile', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 12),
                          _infoRow('School Name', org?.name ?? '-'),
                          _infoRow('Subdomain Slug', '${org?.slug}.${AppConstants.baseDomain}'),
                          Row(
                            children: [
                              Expanded(child: _infoRow('Affiliation Board', (org?.boardAffiliation ?? '').isEmpty ? 'Not set' : org!.boardAffiliation!)),
                              if (auth.hasPermission('settings.manage'))
                                TextButton(onPressed: () => _editBoard(auth), child: const Text('Edit')),
                            ],
                          ),
                          _infoRow('Institution Type', (org?.institutionType ?? 'k12_school').toUpperCase()),
                          Row(
                            children: [
                              Expanded(child: _infoRow('Active Subscription', '${org?.planName} (${org?.subscriptionStatus.toUpperCase()})')),
                              TextButton(
                                onPressed: () async {
                                  try {
                                    final res = await ApiService().get('/plans');
                                    if (!mounted) return;
                                    await showPlansDialog(context,
                                        plans: res is List ? res : const [], currentPlanName: org?.planName);
                                  } catch (e) {
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(SnackBar(content: Text(friendlyError(e))));
                                  }
                                },
                                child: const Text('View plans'),
                              ),
                            ],
                          ),
                          _infoRow('Currency & Timezone', '${org?.currency} (${org?.timezone})'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  ..._setupSections(auth),

                  // RBAC Matrix
                  Row(
                    children: [
                      const Expanded(child: Text('Role-Based Access Control (RBAC)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                      if (auth.hasPermission('settings.manage'))
                        TextButton.icon(
                          onPressed: () => _editRole(null),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('New role'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Built-in and custom roles governing API access and menu permissions.',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                  ),
                  const SizedBox(height: 12),

                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _roles.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final r = _roles[i];
                      final perms = (r['permissions'] as List<dynamic>?) ?? [];

                      return Card(
                        child: ExpansionTile(
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                            child: Icon(Icons.security, color: Theme.of(context).colorScheme.primary, size: 20),
                          ),
                          title: Text(r['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('${r['description']} • ${perms.length} Permissions'),
                          trailing: (auth.hasPermission('settings.manage') && r['key'] != 'owner')
                              ? IconButton(
                                  tooltip: 'Edit role',
                                  icon: const Icon(Icons.edit_outlined, size: 20),
                                  onPressed: () => _editRole(Map<String, dynamic>.from(r as Map)),
                                )
                              : null,
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: perms.map((p) {
                                  return Chip(
                                    label: Text(p.toString(), style: const TextStyle(fontSize: 10)),
                                    backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
    );
  }

  Future<void> _editRole(Map<String, dynamic>? role) async {
    try {
      final cat = await ApiService().get('/users/permissions/catalog');
      final groups = (cat is Map ? cat['groups'] : null) as List<dynamic>? ?? const [];
      if (!mounted) return;
      final payload = await showRoleDialog(context, groups: groups, role: role);
      if (payload == null) return;
      if (role == null) {
        await ApiService().post('/users/roles', payload);
      } else {
        await ApiService().put('/users/roles/${role['id']}', payload);
      }
      await _loadSettings();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(role == null ? 'Role created.' : 'Role updated.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }
}
