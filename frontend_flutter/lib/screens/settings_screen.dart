import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../widgets/appearance_card.dart';
import '../widgets/board_form.dart';
import '../widgets/campus_forms.dart';
import '../widgets/crud_dialogs.dart';
import '../widgets/domain_dns_card.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/plans_view.dart';
import '../widgets/setup_forms.dart';
import 'missing_documents_screen.dart';
import 'notification_policy_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  List<dynamic> _roles = [];
  List<dynamic> _years = [];
  List<dynamic> _shifts = [];
  Map<String, dynamic>? _feeSummary;
  Map<String, dynamic>? _institutionSettings;
  Map<String, dynamic>? _notificationMatrix;
  Map<String, dynamic>? _paymentStatus;
  List<dynamic> _documentRequirements = [];
  final TextEditingController _rzpKeyId = TextEditingController();
  final TextEditingController _rzpKeySecret = TextEditingController();
  List<dynamic> _workload = [];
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
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
    await _loadSetup();
  }

  Future<void> _loadSetup() async {
    try {
      final years = await ApiService().get('/academic-years');
      final shifts = await ApiService().get('/shifts');
      final fees =
          await ApiService().get('/fees/summary').catchError((_) => null);
      final workload = await ApiService()
          .get('/timetable/workload')
          .catchError((_) => const []);
      final inst = await ApiService()
          .get('/institution-settings')
          .catchError((_) => null);
      final matrix = await ApiService()
          .get('/notification-matrix')
          .catchError((_) => null);
      final payments = await ApiService()
          .get('/payments/status')
          .catchError((_) => null);
      final docs = await ApiService()
          .get('/admissions/requirements')
          .catchError((_) => const []);
      if (!mounted) return;
      setState(() {
        _years = years is List ? years : [];
        _shifts = shifts is List ? shifts : [];
        _feeSummary = fees is Map ? Map<String, dynamic>.from(fees) : null;
        _workload = workload is List ? workload : [];
        _institutionSettings =
            inst is Map ? Map<String, dynamic>.from(inst) : null;
        _notificationMatrix =
            matrix is Map ? Map<String, dynamic>.from(matrix) : null;
        _paymentStatus =
            payments is Map ? Map<String, dynamic>.from(payments) : null;
        _documentRequirements = docs is List ? docs : [];
        final settings = _institutionSettings;
        if (settings != null && (settings['razorpay_key_id'] ?? '') != '') {
          _rzpKeyId.text = settings['razorpay_key_id'].toString();
        }
        _setupError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _setupError = friendlyError(e));
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    EduFlowToast.show(context, msg);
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
      message:
          '${sh['name']} will be hidden from the shift list. Existing records keep their link to it.',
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

  Widget _sectionHeader(
      String title, bool canAdd, VoidCallback onAdd, String addLabel) {
    return Row(
      children: [
        Expanded(
            child: Text(title,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold))),
        if (canAdd)
          TextButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add, size: 18),
              label: Text(addLabel)),
      ],
    );
  }

  Widget _rowMenu(
      bool canEdit, VoidCallback onEdit, VoidCallback onDelete, String deleteLabel) {
    if (!canEdit) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'edit', child: Text('Edit')),
        PopupMenuItem(value: 'delete', child: Text(deleteLabel)),
      ],
    );
  }

  List<Widget> _setupSections(AuthProvider auth, bool isDark) {
    final canYears = auth.hasPermission('settings.manage');
    final canShifts = auth.hasPermission('classes.manage');
    final canCampuses = auth.hasPermission('campuses.manage');
    return [
      _sectionHeader('Academic years', canYears, () => _saveYear(), 'Add year'),
      if (_setupError != null)
        Row(children: [
          Expanded(
              child:
                  Text(_setupError!, style: const TextStyle(color: Colors.red))),
          TextButton(onPressed: _loadSetup, child: const Text('Try again')),
        ]),
      if (_setupError == null && _years.isEmpty)
        Text('No academic years yet.',
            style: TextStyle(color: TierPalette.textSecondary(isDark))),
      for (final y in _years)
        Card(
          child: ListTile(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    y['name'] ?? '',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (y['is_current'] == true) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'current',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            subtitle: Text('${y['start_date']} to ${y['end_date']}'),
            trailing: _rowMenu(
                canYears,
                () => _saveYear(existing: Map<String, dynamic>.from(y)),
                () => _deleteYear(Map<String, dynamic>.from(y)),
                'Delete'),
          ),
        ),
      const SizedBox(height: 24),
      _sectionHeader('Shifts', canShifts, () => _saveShift(), 'Add shift'),
      if (_setupError == null && _shifts.isEmpty)
        Text('No active shifts yet.',
            style: TextStyle(color: TierPalette.textSecondary(isDark))),
      for (final sh in _shifts)
        Card(
          child: ListTile(
            title: Text('${sh['name']}'),
            subtitle: Text(
                '${shiftTypeLabel('${sh['shift_type']}')}  ${sh['start_time']} - ${sh['end_time']}'),
            trailing: _rowMenu(
                canShifts,
                () => _saveShift(existing: Map<String, dynamic>.from(sh)),
                () => _deactivateShift(Map<String, dynamic>.from(sh)),
                'Deactivate'),
          ),
        ),
      const SizedBox(height: 24),
      _sectionHeader(
          'Campuses', canCampuses, () => _addCampus(auth), 'Add campus'),
      if (auth.campuses.isEmpty)
        Text('No campuses yet.',
            style: TextStyle(color: TierPalette.textSecondary(isDark))),
      for (final c in auth.campuses)
        Card(
          child: ListTile(
            leading: const Icon(Icons.apartment_outlined),
            title: Row(
              children: [
                Flexible(
                  child: Text(
                    c.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (c.isMain) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Main',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            subtitle:
                (c.code ?? '').isNotEmpty ? Text('Code: ${c.code}') : null,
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
    final board =
        await showBoardForm(context, current: auth.org?.boardAffiliation);
    if (board == null) return;
    try {
      await auth.updateBoard(board);
      if (mounted) {
        _toast('Board saved.');
      }
    } catch (e) {
      if (mounted) {
        _toast(friendlyError(e));
      }
    }
  }

  Future<void> _saveInstitutionSetting(String key, String? value) async {
    if (value == null) return;
    try {
      final res = await ApiService().patch('/institution-settings', {key: value});
      if (!mounted) return;
      setState(() {
        if (res is Map) {
          _institutionSettings = Map<String, dynamic>.from(res);
        }
      });
      _toast('Saved');
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _toggleAction(String key, bool value) async {
    try {
      final res = await ApiService()
          .patch('/notification-matrix', {'toggles': {key: value}});
      if (!mounted) return;
      setState(() {
        if (res is Map) {
          _notificationMatrix = Map<String, dynamic>.from(res);
        }
      });
      _toast(value ? 'Mail turned on' : 'Mail turned off');
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _savePaymentSetting(Map<String, dynamic> body) async {
    try {
      final res = await ApiService().patch('/institution-settings', body);
      if (!mounted) return;
      setState(() {
        if (res is Map) {
          _institutionSettings = Map<String, dynamic>.from(res);
        }
      });
      final status = await ApiService().get('/payments/status').catchError((_) => null);
      if (!mounted) return;
      setState(() {
        if (status is Map) _paymentStatus = Map<String, dynamic>.from(status);
      });
      _toast('Saved');
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Widget _paymentsCard(bool isDark) {
    final status = _paymentStatus ?? const {};
    final enabled = status['enabled'] == true;
    final keysSet = status['keys_configured'] == true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Online fee payment (Razorpay)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 4),
            const Text(
              'Off until you turn it on. With it off, nothing is sent to Razorpay and the school records payments as it does today.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('Accept online fee payment', style: TextStyle(fontSize: 13.5)),
              value: enabled,
              onChanged: (v) => _savePaymentSetting({'payments_enabled': v}),
            ),
            if (enabled && !keysSet)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'No Razorpay keys yet. Payments will fail at checkout until the key id and secret are saved here.',
                  style: TextStyle(fontSize: 12, color: Color(0xFFB91C1C)),
                ),
              ),
            TextField(
              controller: _rzpKeyId,
              decoration: const InputDecoration(
                labelText: 'Razorpay key id',
                hintText: 'rzp_live_... or rzp_test_...',
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _rzpKeySecret,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Razorpay key secret',
                hintText: keysSet ? 'Saved - type a new one to replace it' : 'Paste the secret',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                FilledButton(
                  onPressed: () {
                    final body = <String, dynamic>{};
                    if (_rzpKeyId.text.trim().isNotEmpty) {
                      body['razorpay_key_id'] = _rzpKeyId.text.trim();
                    }
                    if (_rzpKeySecret.text.trim().isNotEmpty) {
                      body['razorpay_key_secret'] = _rzpKeySecret.text.trim();
                      body['razorpay_webhook_secret'] = _rzpKeySecret.text.trim();
                    }
                    if (body.isEmpty) return;
                    _rzpKeySecret.clear();
                    _savePaymentSetting(body);
                  },
                  child: const Text('Save keys'),
                ),
                const SizedBox(width: 12),
                Text(
                  keysSet ? 'Keys saved' : 'No keys saved',
                  style: TextStyle(
                    fontSize: 12,
                    color: keysSet ? const Color(0xFF047857) : const Color(0xFFB91C1C),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Webhook URL for Razorpay: /api/payments/webhook',
              style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addRequirement() async {
    final nameCtl = TextEditingController();
    final daysCtl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Add a required document'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtl,
              decoration: const InputDecoration(labelText: 'Document name'),
            ),
            TextField(
              controller: daysCtl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Days allowed after admission (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add')),
        ],
      ),
    );
    if (ok != true || nameCtl.text.trim().length < 2) return;
    try {
      await ApiService().post('/admissions/requirements', {
        'name': nameCtl.text.trim(),
        'due_days': int.tryParse(daysCtl.text.trim()),
        'is_required': true,
        'is_active': true,
      });
      await _loadSetup();
      _toast('Checklist item added');
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Widget _policyLinkCard(bool isDark) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.policy_outlined),
        title: const Text('Notification policy',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        subtitle: const Text(
          'Who hears about each event - parent, teacher, admin - through which channels, at what severity.',
          style: TextStyle(fontSize: 12),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const NotificationPolicyScreen()),
        ),
      ),
    );
  }

  Widget _documentChecklistCard(bool isDark) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Admission documents',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const MissingDocumentsScreen()),
                  ),
                  child: const Text('Who is missing what', style: TextStyle(fontSize: 12)),
                ),
                TextButton.icon(
                  onPressed: _addRequirement,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
            const Text(
              'Admission never waits for these. Every student gets a line per item and the list of who is still missing what is exportable.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 8),
            if (_documentRequirements.isEmpty)
              const Text('No documents on the checklist yet.',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)))
            else
              for (final r in _documentRequirements)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text((r['name'] ?? '').toString(),
                      style: const TextStyle(fontSize: 13.5)),
                  subtitle: Text(
                    (r['due_days'] == null)
                        ? 'No due date'
                        : 'Due ${r['due_days']} days after admission',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _notificationMatrixCard(bool isDark) {
    final m = _notificationMatrix;
    if (m == null) return const SizedBox.shrink();
    final actions = (m['actions'] as List?) ?? const [];
    final missing = ((m['missing_templates'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Email notifications',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 4),
            const Text(
              'Every major action mails the people it concerns. Turn any of them off for this institution.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            if (missing.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Template missing in Mailflow: ${missing.join(', ')}. '
                  'Actions that need it will not send until it is mapped.',
                  style: const TextStyle(fontSize: 12, color: Color(0xFFB91C1C)),
                ),
              ),
            ],
            const SizedBox(height: 8),
            for (final a in actions)
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text((a['label'] ?? a['key'] ?? '').toString(),
                    style: const TextStyle(fontSize: 13.5)),
                subtitle: Text(
                  'Template: ${a['template']}${(a['template_configured'] == true) ? '' : ' (missing)'}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: (a['template_configured'] == true)
                        ? const Color(0xFF64748B)
                        : const Color(0xFFB91C1C),
                  ),
                ),
                value: a['enabled'] == true,
                onChanged: (v) => _toggleAction((a['key'] ?? '').toString(), v),
              ),
          ],
        ),
      ),
    );
  }

  Widget _institutionSettingsCard(bool isDark) {
    final s = _institutionSettings;
    if (s == null) return const SizedBox.shrink();
    final allowed = (s['allowed'] as Map?) ?? const {};
    Widget dropdown(String key, String label, Map<String, String> labels) {
      final raw = allowed[key];
      final options = raw is List
          ? raw.map((e) => e.toString()).toList()
          : labels.keys.toList();
      if (options.isEmpty) return const SizedBox.shrink();
      final current = (s[key] ?? options.first).toString();
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: const TextStyle(fontSize: 13.5)),
            ),
            DropdownButton<String>(
              value: options.contains(current) ? current : options.first,
              underline: const SizedBox.shrink(),
              items: options
                  .map((o) => DropdownMenuItem<String>(
                        value: o,
                        child: Text(labels[o] ?? o,
                            style: const TextStyle(fontSize: 13)),
                      ))
                  .toList(),
              onChanged: (v) => _saveInstitutionSetting(key, v),
            ),
          ],
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('How this institution runs',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 4),
            const Text(
              'These apply to this institution only. Each one is set to how the platform behaves today until you change it.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 14),
            dropdown('attendance_mode', 'Attendance', {
              'daily': 'One mark per day',
              'period': 'Mark each period',
            }),
            dropdown('grading_scheme', 'Grading', {
              'percentage': 'Marks and percentage',
              'letter': 'Letter grades',
              'gpa': 'Grade points',
            }),
            dropdown('fee_cycle', 'Fee cycle', {
              'monthly': 'Monthly',
              'quarterly': 'Quarterly',
              'term': 'Per term',
              'annual': 'Annual',
            }),
            dropdown('academic_year_structure', 'Academic year', {
              'two_term': 'Two terms',
              'three_term': 'Three terms',
              'annual': 'One annual session',
            }),
            dropdown('marks_visibility', 'Marks visible to parents', {
              'after_publish': 'After results are published',
              'always': 'As soon as they are entered',
              'hidden': 'Never',
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final org = auth.org;
    final isMobile = MediaQuery.of(context).size.width < 600;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final categoryTitle =
        TierPalette.institutionCategoryTitle(org?.institutionType);
    final categorySubtitle =
        TierPalette.institutionCategorySubtitle(org?.institutionType);
    final categoryIcon =
        TierPalette.institutionCategoryIcon(org?.institutionType);

    final totalScheduledHrs = _workload.fold<double>(
      0.0,
      (sum, w) =>
          sum +
          (w is Map
              ? HierarchyAdapter.asDouble(w['weekly_hours_scheduled'])
              : 0.0),
    );
    final currentType = (org?.institutionType ?? 'k12_school').toLowerCase();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Institution Settings',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: EdgeInsets.all(isMobile ? 16 : 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _institutionSettingsCard(isDark),
                  const SizedBox(height: 16),
                  _notificationMatrixCard(isDark),
                  const SizedBox(height: 16),
                  _documentChecklistCard(isDark),
                  const SizedBox(height: 16),
                  _paymentsCard(isDark),
                  const SizedBox(height: 16),
                  _policyLinkCard(isDark),
                  const SizedBox(height: 16),
                  // Tier 2 Organization Admins Console & All 3 Institution Models
                  Card(
                    child: Padding(
                      padding: EdgeInsets.all(isMobile ? 16 : 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: TierPalette.softTint(
                                      TierPalette.orgTeal, isDark),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(categoryIcon,
                                    color: TierPalette.orgTeal, size: 22),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Tier 2 · Organization Admins Console ($categoryTitle)',
                                      style: const TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.bold),
                                    ),
                                    Text(
                                      categorySubtitle,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: TierPalette.textSecondary(
                                              isDark)),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              _orgMetricChip(
                                'Branches / Campuses',
                                '${auth.campuses.length}',
                                TierPalette.orgTeal,
                                isDark,
                              ),
                              _orgMetricChip(
                                'HR & Payroll Rollup',
                                '${_workload.length} staff (${totalScheduledHrs.toStringAsFixed(0)}h/wk)',
                                AppConstants.primaryIndigo,
                                isDark,
                              ),
                              if (_feeSummary != null)
                                _orgMetricChip(
                                  'Cross-Branch Billing',
                                  '${_feeSummary!['currency'] ?? 'INR'} ${_feeSummary!['total_collected'] ?? 0} (${_feeSummary!['collection_rate_percent'] ?? 0}%)',
                                  const Color(0xFF10B981),
                                  isDark,
                                ),
                            ],
                          ),
                          if (auth.campuses.length > 1) ...[
                            const SizedBox(height: 14),
                            DropdownButtonFormField<int>(
                              value: auth.activeCampusId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Active Campus / Branch Switcher',
                                prefixIcon: Icon(Icons.apartment_rounded),
                              ),
                              items: auth.campuses
                                  .map((c) => DropdownMenuItem<int>(
                                        value: c.id,
                                        child: Text(c.name),
                                      ))
                                  .toList(),
                              onChanged: (id) {
                                if (id != null) auth.switchCampus(id);
                              },
                            ),
                          ],
                          const SizedBox(height: 14),
                          Text(
                            'Supported Institutional Models',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: TierPalette.textSecondary(isDark),
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final m in TierPalette.institutionModels) ...[
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: TierPalette.subtleSurface(isDark),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: ((m.key == 'college' &&
                                              (currentType == 'college' ||
                                                  currentType ==
                                                      'university')) ||
                                          (m.key == 'coaching_center' &&
                                              (currentType ==
                                                      'coaching_center' ||
                                                  currentType ==
                                                      'institute')) ||
                                          m.key == currentType)
                                      ? m.accent
                                      : TierPalette.hairlineBorder(isDark),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(m.icon, size: 18, color: m.accent),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${m.title} · ${m.networkLabel}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12.5),
                                        ),
                                        Text(
                                          m.description,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: TierPalette.textSecondary(
                                                isDark),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const AppearanceCard(),
                  const SizedBox(height: 16),
                  // School Profile Card
                  Card(
                    child: Padding(
                      padding: EdgeInsets.all(isMobile ? 16 : 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Institution Profile',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 12),
                          _infoRow(
                            label: 'School Name',
                            value: org?.name ?? '-',
                          ),
                          const Divider(height: 14),
                          _infoRow(
                            label: 'Subdomain Slug',
                            value:
                                '${org?.slug ?? ''}.${AppConstants.baseDomain}',
                          ),
                          const Divider(height: 14),
                          _infoRow(
                            label: 'Affiliation Board',
                            value: (org?.boardAffiliation ?? '').isEmpty
                                ? 'Not set'
                                : org!.boardAffiliation!,
                            action: auth.hasPermission('settings.manage')
                                ? TextButton(
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 2),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () => _editBoard(auth),
                                    child: const Text('Edit',
                                        style: TextStyle(fontSize: 12)),
                                  )
                                : null,
                          ),
                          const Divider(height: 14),
                          _infoRow(
                            label: 'Institution Type',
                            value: (org?.institutionType ?? 'k12_school')
                                .toUpperCase(),
                          ),
                          const Divider(height: 14),
                          _infoRow(
                            label: 'Active Subscription',
                            value: org?.planName ?? 'Starter',
                            badge: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .primary
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                (org?.subscriptionStatus ?? 'trial')
                                    .toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ),
                            action: TextButton(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () async {
                                try {
                                  final res = await ApiService().get('/plans');
                                  if (!mounted) return;
                                  await showPlansDialog(context,
                                      plans: res is List ? res : const [],
                                      currentPlanName: org?.planName);
                                } catch (e) {
                                  if (!mounted) return;
                                  _toast(friendlyError(e));
                                }
                              },
                              child: const Text('View plans',
                                  style: TextStyle(fontSize: 12)),
                            ),
                          ),
                          const Divider(height: 14),
                          _infoRow(
                            label: 'Currency & Timezone',
                            value:
                                '${org?.currency ?? 'INR'} (${org?.timezone ?? 'Asia/Kolkata'})',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const DomainDnsCard(),
                  const SizedBox(height: 24),

                  ..._setupSections(auth, isDark),

                  // RBAC Matrix
                  const Text('Role-Based Access Control (RBAC)',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    'Roles and the permissions each one has. View only.',
                    style: TextStyle(
                        fontSize: 12, color: TierPalette.textSecondary(isDark)),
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
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.12),
                            child: Icon(Icons.security,
                                color: Theme.of(context).colorScheme.primary,
                                size: 20),
                          ),
                          title: Text(r['name'] ?? '',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(
                              '${r['description']} • ${perms.length} Permissions'),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: perms.map((p) {
                                  return Chip(
                                    label: Text(p.toString(),
                                        style: const TextStyle(fontSize: 10)),
                                    backgroundColor: Theme.of(context)
                                        .colorScheme
                                        .primary
                                        .withValues(alpha: 0.12),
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

  Widget _orgMetricChip(String label, String value, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: TierPalette.softTint(color, isDark),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: TextStyle(
                fontSize: 11.5, color: TierPalette.textSecondary(isDark)),
          ),
          Text(
            value,
            style: TierPalette.tabular(
              TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w800, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow({
    required String label,
    required String value,
    Widget? badge,
    Widget? action,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                    color: TierPalette.textSecondary(isDark), fontSize: 13),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth > 160
                              ? constraints.maxWidth - 120
                              : constraints.maxWidth * 0.6,
                        ),
                        child: Text(
                          value,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 13),
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (badge != null) badge,
                      if (action != null) action,
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
