import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/student_form_controls.dart';
import '../widgets/eduflow_pull_refresh.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/service_directory_controls.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../widgets/appearance_card.dart';
import '../widgets/change_password_form.dart';
import '../widgets/board_form.dart';
import '../widgets/campus_forms.dart';
import '../widgets/crud_dialogs.dart';
import '../widgets/domain_dns_card.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/plans_view.dart';
import '../widgets/setup_forms.dart';
import '../widgets/eduflow_spring_switch.dart';
import '../widgets/eduflow_search_select.dart';
import 'missing_documents_screen.dart';
import 'public_application_screen.dart';
import 'notification_policy_screen.dart';
import 'mfa_screen.dart';
import 'push_screen.dart';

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
  String? _section;
  String _settingsQuery = '';
  final _settingsSearch = TextEditingController();
  final ValueNotifier<int> _detailRefresh = ValueNotifier(0);
  bool _editingInstitution = false;
  bool _editingNotifications = false;
  bool _editingPayments = false;
  String? _pendingInstitutionKey;
  final _institutionDraft = <String, String>{};
  String? _pendingNotificationKey;
  final _notificationDraft = <String, bool>{};
  bool _savingPayment = false;
  bool? _pendingPaymentEnabled;
  int _setupRequest = 0;

  @override
  void dispose() {
    _settingsSearch.dispose();
    _rzpKeyId.dispose();
    _rzpKeySecret.dispose();
    _detailRefresh.dispose();
    super.dispose();
  }

  void _refresh(VoidCallback change) {
    setState(change);
    if (_section != null) _detailRefresh.value++;
  }

  Future<void> _openSection(String section) async {
    if (_section != null) return;
    _section = section;
    _editingInstitution = false;
    _institutionDraft.clear();
    _notificationDraft.clear();
    _editingNotifications = false;
    _editingPayments = false;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (pageContext) => AnimatedBuilder(
        animation: _detailRefresh,
        builder: (pageContext, _) => _settingsPage(
          pageContext,
          section: section,
        ),
      ),
    ));
    if (!mounted) return;
    _section = null;
    _rzpKeySecret.clear();
  }

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    _refresh(() => _isLoading = true);
    try {
      final res = await ApiService().get('/users/roles');
      if (!mounted) return;
      _refresh(() {
        _roles = res is List ? res : [];
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      _refresh(() => _isLoading = false);
    }
    await _loadSetup();
  }

  Future<void> _loadSetup() async {
    final request = ++_setupRequest;
    try {
      // Independent reads should not wait for one another; a slow optional
      // endpoint must not add eight separate round trips to Settings.
      final [years, shifts, fees, workload, inst, matrix, payments, docs] =
          await Future.wait<dynamic>([
        ApiService().get('/academic-years'),
        ApiService().get('/shifts'),
        ApiService().get('/fees/summary').catchError((_) => null),
        ApiService().get('/timetable/workload').catchError((_) => const []),
        ApiService().get('/institution-settings').catchError((_) => null),
        ApiService().get('/notification-matrix').catchError((_) => null),
        ApiService().get('/payments/status').catchError((_) => null),
        ApiService()
            .get('/admissions/requirements')
            .catchError((_) => const []),
      ]);
      if (!mounted || request != _setupRequest) return;
      _refresh(() {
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
      if (!mounted || request != _setupRequest) return;
      _refresh(() => _setupError = friendlyError(e));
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
    final heading = Text(title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold));
    final add = TextButton.icon(
        onPressed: onAdd,
        icon: const EduFlowIcon(Icons.add, size: 18),
        label: Text(addLabel));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LayoutBuilder(builder: (context, constraints) {
        if (!canAdd) return heading;
        final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
        if (constraints.maxWidth < 250 * textScale) {
          return Wrap(
            spacing: 12,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [heading, add],
          );
        }
        return Row(children: [
          Expanded(child: heading),
          const SizedBox(width: 8),
          add
        ]);
      }),
    );
  }

  // The app's card theme deliberately uses zero margin for grouped surfaces.
  // Academic setup is a record list, not a joined group. Set its gap once,
  // explicitly, so individual rows cannot touch in either theme.
  Widget _setupRecord(String key, ListTile tile) => Card(
        key: ValueKey(key),
        margin: const EdgeInsets.only(bottom: 10),
        child: tile,
      );

  Widget _setupTitle(String name, {String? badge, bool strong = false}) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(name,
            style:
                strong ? const TextStyle(fontWeight: FontWeight.w600) : null),
        if (badge != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(badge,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary)),
          ),
      ],
    );
  }

  Widget _rowMenu(bool canEdit, VoidCallback onEdit, VoidCallback onDelete,
      String deleteLabel) {
    if (!canEdit) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
      itemBuilder: (_) => [
        const PopupMenuItem(
            value: 'edit',
            child:
                EduFlowActionLabel(icon: Icons.edit_outlined, label: 'Edit')),
        PopupMenuItem(
            value: 'delete',
            child: EduFlowActionLabel(
                icon: Icons.delete_outline, label: deleteLabel)),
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
        EduFlowCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              EduFlowIcon(Icons.error_outline,
                  color: Theme.of(context).colorScheme.error),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(_setupError!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
            ]),
            const SizedBox(height: 8),
            Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                    onPressed: _loadSetup,
                    icon: const EduFlowIcon(Icons.refresh_rounded, size: 18),
                    label: const Text('Try again'))),
          ]),
        ),
      if (_setupError == null && _years.isEmpty)
        Text('No academic years yet.',
            style: TextStyle(color: TierPalette.textSecondary(isDark))),
      for (final y in _years)
        _setupRecord(
          'academic-year-${y['id']}',
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            title: _setupTitle((y['name'] ?? '').toString(),
                strong: true,
                badge: y['is_current'] == true ? 'current' : null),
            subtitle: Text('${y['start_date']} to ${y['end_date']}'),
            trailing: _rowMenu(
                canYears,
                () => _saveYear(existing: Map<String, dynamic>.from(y)),
                () => _deleteYear(Map<String, dynamic>.from(y)),
                'Delete'),
          ),
        ),
      const SizedBox(height: 16),
      _sectionHeader('Shifts', canShifts, () => _saveShift(), 'Add shift'),
      if (_setupError == null && _shifts.isEmpty)
        Text('No active shifts yet.',
            style: TextStyle(color: TierPalette.textSecondary(isDark))),
      for (final sh in _shifts)
        _setupRecord(
          'academic-shift-${sh['id']}',
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            title: _setupTitle((sh['name'] ?? '').toString(), strong: true),
            subtitle: Text(
                '${shiftTypeLabel('${sh['shift_type']}')} · ${sh['start_time']} - ${sh['end_time']}'),
            trailing: _rowMenu(
                canShifts,
                () => _saveShift(existing: Map<String, dynamic>.from(sh)),
                () => _deactivateShift(Map<String, dynamic>.from(sh)),
                'Deactivate'),
          ),
        ),
      const SizedBox(height: 16),
      _sectionHeader(
          'Campuses', canCampuses, () => _addCampus(auth), 'Add campus'),
      if (auth.campuses.isEmpty)
        Text('No campuses yet.',
            style: TextStyle(color: TierPalette.textSecondary(isDark))),
      for (final c in auth.campuses)
        _setupRecord(
          'academic-campus-${c.id}',
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            leading: const EduFlowIcon(Icons.apartment_outlined),
            title: _setupTitle(c.name,
                strong: true, badge: c.isMain ? 'Main' : null),
            subtitle:
                (c.code ?? '').isNotEmpty ? Text('Code: ${c.code}') : null,
          ),
        ),
      const SizedBox(height: 16),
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

  Future<void> _commitSettingsDraft({required bool notifications}) async {
    if (!context.read<AuthProvider>().hasPermission('settings.manage') ||
        _pendingInstitutionKey != null ||
        _pendingNotificationKey != null) return;
    final payload = notifications
        ? <String, dynamic>{
            'toggles': Map<String, bool>.from(_notificationDraft)
          }
        : Map<String, dynamic>.from(_institutionDraft);
    if ((notifications ? _notificationDraft : _institutionDraft).isEmpty)
      return;
    _refresh(() {
      if (notifications) {
        _pendingNotificationKey = 'saving';
      } else {
        _pendingInstitutionKey = 'saving';
      }
    });
    try {
      final res = await ApiService().patch(
          notifications ? '/notification-matrix' : '/institution-settings',
          payload);
      if (!mounted) return;
      if (res is! Map)
        throw StateError('The server did not confirm the update.');
      _refresh(() {
        if (notifications) {
          _notificationMatrix = Map<String, dynamic>.from(res);
          _notificationDraft.clear();
          _editingNotifications = false;
        } else {
          _institutionSettings = Map<String, dynamic>.from(res);
          _institutionDraft.clear();
          _editingInstitution = false;
        }
      });
      _toast('Saved');
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted)
        _refresh(() {
          _pendingInstitutionKey = null;
          _pendingNotificationKey = null;
        });
    }
  }

  Widget _draftActions({required bool notifications}) {
    final editing = notifications ? _editingNotifications : _editingInstitution;
    final pending =
        _pendingInstitutionKey != null || _pendingNotificationKey != null;
    final changed = notifications
        ? _notificationDraft.isNotEmpty
        : _institutionDraft.isNotEmpty;
    return Align(
      alignment: Alignment.centerRight,
      child: Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!editing)
              FilledButton.icon(
                  onPressed: () => _refresh(() {
                        if (notifications) {
                          _notificationDraft.clear();
                          _editingNotifications = true;
                        } else {
                          _institutionDraft.clear();
                          _editingInstitution = true;
                        }
                      }),
                  icon: const EduFlowIcon(Icons.edit_outlined),
                  label: const Text('Edit'))
            else ...[
              TextButton(
                  onPressed: pending
                      ? null
                      : () => _refresh(() {
                            if (notifications) {
                              _notificationDraft.clear();
                              _editingNotifications = false;
                            } else {
                              _institutionDraft.clear();
                              _editingInstitution = false;
                            }
                          }),
                  child: const Text('Cancel')),
              FilledButton.icon(
                  onPressed: pending || !changed
                      ? null
                      : () =>
                          _commitSettingsDraft(notifications: notifications),
                  icon: const EduFlowIcon(Icons.save_outlined),
                  label: Text(pending ? 'Saving…' : 'Save')),
            ],
          ]),
    );
  }

  Future<void> _savePaymentSetting(Map<String, dynamic> body) async {
    if (_savingPayment) return;
    _refresh(() {
      _savingPayment = true;
      _pendingPaymentEnabled = body['payments_enabled'] as bool?;
    });
    try {
      final res = await ApiService().patch('/institution-settings', body);
      if (!mounted) return;
      _refresh(() {
        if (res is Map) {
          _institutionSettings = Map<String, dynamic>.from(res);
        }
      });
      final status =
          await ApiService().get('/payments/status').catchError((_) => null);
      if (!mounted) return;
      _refresh(() {
        if (status is Map) _paymentStatus = Map<String, dynamic>.from(status);
      });
      _toast('Saved');
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted)
        _refresh(() {
          _savingPayment = false;
          _pendingPaymentEnabled = null;
        });
    }
  }

  Widget _paymentsCard(bool isDark) {
    final status = _paymentStatus ?? const {};
    final enabled = _pendingPaymentEnabled ?? (status['enabled'] == true);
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
            Text(
              'Off until you turn it on. With it off, nothing is sent to Razorpay and the school records payments as it does today.',
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            if (!_editingPayments)
              _infoRow(
                  label: 'Accept online fee payment',
                  value: enabled ? 'Enabled' : 'Disabled')
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: EduFlowSpringSwitchTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: EduFlowIcon(Icons.payment_rounded,
                      size: 20, color: Theme.of(context).colorScheme.primary),
                  title: const Text('Accept online fee payment',
                      style: TextStyle(fontSize: 13.5)),
                  subtitle: _pendingPaymentEnabled != null
                      ? const Text('Saving…')
                      : null,
                  value: enabled,
                  onChanged: _savingPayment
                      ? null
                      : (v) async {
                          final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                      title: Text(v
                                          ? 'Enable online payments?'
                                          : 'Disable online payments?'),
                                      content: Text(v
                                          ? 'This enables Razorpay checkout for this institution. Confirm your configuration before enabling.'
                                          : 'This turns off online checkout for this institution.'),
                                      actions: [
                                        TextButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, false),
                                            child: const Text('Cancel')),
                                        FilledButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, true),
                                            child: const Text('Confirm'))
                                      ]));
                          if (ok == true &&
                              mounted &&
                              context
                                  .read<AuthProvider>()
                                  .hasPermission('settings.manage'))
                            await _savePaymentSetting({'payments_enabled': v});
                        },
                ),
              ),
            if (enabled && !keysSet)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'No Razorpay keys yet. Payments will fail at checkout until the key id and secret are saved here.',
                  style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onErrorContainer),
                ),
              ),
            if (!_editingPayments)
              _infoRow(
                  label: 'Razorpay keys',
                  value: keysSet ? 'Configured' : 'Not configured'),
            if (_editingPayments) ...[
              TextField(
                controller: _rzpKeyId,
                onChanged: (_) => _refresh(() {}),
                decoration: const InputDecoration(
                  label: StudentFormLabel('Razorpay key id', required: true),
                  prefixIcon: EduFlowIcon(Icons.tag_rounded, size: 20),
                  hintText: 'rzp_live_... or rzp_test_...',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _rzpKeySecret,
                onChanged: (_) => _refresh(() {}),
                obscureText: true,
                decoration: InputDecoration(
                  label: StudentFormLabel('Razorpay key secret',
                      required: !keysSet),
                  prefixIcon: const EduFlowIcon(Icons.lock_outline, size: 20),
                  hintText: keysSet
                      ? 'Saved - type a new one to replace it'
                      : 'Paste the secret',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    icon: const EduFlowIcon(Icons.save_outlined),
                    onPressed: _savingPayment ||
                            _rzpKeyId.text.trim().isEmpty ||
                            _rzpKeySecret.text.trim().isEmpty
                        ? null
                        : () {
                            final body = <String, dynamic>{};
                            if (_rzpKeyId.text.trim().isNotEmpty) {
                              body['razorpay_key_id'] = _rzpKeyId.text.trim();
                            }
                            if (_rzpKeySecret.text.trim().isNotEmpty) {
                              body['razorpay_key_secret'] =
                                  _rzpKeySecret.text.trim();
                              body['razorpay_webhook_secret'] =
                                  _rzpKeySecret.text.trim();
                            }
                            if (body.isEmpty) return;
                            _rzpKeySecret.clear();
                            _savePaymentSetting(body);
                          },
                    label: Text(_savingPayment ? 'Saving…' : 'Save keys'),
                  ),
                  Text(
                    keysSet ? 'Keys saved' : 'No keys saved',
                    style: TextStyle(
                      fontSize: 12,
                      color: keysSet
                          ? (isDark
                              ? const Color(0xFF6EE7B7)
                              : const Color(0xFF047857))
                          : Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Webhook URL for Razorpay: /api/payments/webhook',
              style: TextStyle(
                  fontSize: 11.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addRequirement() async {
    final values = await showEduFlowModal<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _RequirementForm(),
    );
    if (values == null ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('settings.manage')) return;
    try {
      await ApiService().post('/admissions/requirements', values);
      await _loadSetup();
      _toast('Checklist item added');
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  /// The link a school puts on its website or sends to a parent. It opens the
  /// public admission form, which works with no account.
  Widget _publicApplicationCard(bool isDark) {
    final slug = context.watch<AuthProvider>().slug;
    final base = AppConstants.isTenantScopedDomain
        ? 'https://${Uri.base.host}'
        : 'https://${Uri.base.host}/apply/$slug';
    final link = AppConstants.isTenantScopedDomain ? '$base?apply=$slug' : base;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Public admission form',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 6),
            SelectableText(link, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: link));
                    EduFlowToast.show(context, 'Link copied');
                  },
                  icon: const EduFlowIcon(Icons.copy_rounded, size: 18),
                  label: const Text('Copy link'),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => PublicApplicationScreen(slug: slug)),
                  ),
                  icon: const EduFlowIcon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Preview'),
                ),
              ],
            ),
            Text(
              'A parent fills this in with no account. The application lands in admissions with a number to quote, and the family is contacted on the phone number they give.',
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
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
            const Text('Required checklist',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const MissingDocumentsScreen()),
                  ),
                  child: const Text('Who is missing what',
                      style: TextStyle(fontSize: 12)),
                ),
                if (context
                    .watch<AuthProvider>()
                    .hasPermission('settings.manage'))
                  FilledButton.icon(
                    onPressed: _addRequirement,
                    icon: const EduFlowIcon(Icons.add, size: 18),
                    label: const Text('Add'),
                  ),
              ],
            ),
            Text(
              'Admission never waits for these. Every student gets a line per item and the list of who is still missing what is exportable.',
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            if (_documentRequirements.isEmpty)
              Text('No documents on the checklist yet.',
                  style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant))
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
            const Text('Delivery preferences',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 4),
            Text(
              'Every major action mails the people it concerns. Turn any of them off for this institution.',
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            if (missing.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Template missing in Mailflow: ${missing.join(', ')}. '
                  'Actions that need it will not send until it is mapped.',
                  style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onErrorContainer),
                ),
              ),
            ],
            const SizedBox(height: 8),
            for (final a in actions)
              if (!_editingNotifications)
                _infoRow(
                  label: (a['label'] ?? a['key'] ?? '').toString(),
                  value:
                      '${a['enabled'] == true ? 'Enabled' : 'Disabled'} · Template: ${a['template']}${a['template_configured'] == true ? '' : ' (missing)'}',
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: EduFlowSpringSwitchTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: EduFlowIcon(Icons.email_outlined,
                        size: 20, color: Theme.of(context).colorScheme.primary),
                    title: Text((a['label'] ?? a['key'] ?? '').toString(),
                        style: const TextStyle(fontSize: 13.5)),
                    subtitle: Text(
                      '${_notificationDraft.containsKey((a['key'] ?? '').toString()) ? 'Unsaved · ' : ''}Template: ${a['template']}${(a['template_configured'] == true) ? '' : ' (missing)'}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: (a['template_configured'] == true)
                            ? Theme.of(context).colorScheme.onSurfaceVariant
                            : Theme.of(context).colorScheme.error,
                      ),
                    ),
                    value: _notificationDraft[(a['key'] ?? '').toString()] ??
                        (a['enabled'] == true),
                    onChanged: _pendingNotificationKey != null
                        ? null
                        : (v) => _refresh(() {
                              final key = (a['key'] ?? '').toString();
                              if (v == (a['enabled'] == true)) {
                                _notificationDraft.remove(key);
                              } else {
                                _notificationDraft[key] = v;
                              }
                            }),
                  ),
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
      if (!_editingInstitution) {
        return _infoRow(label: label, value: labels[current] ?? current);
      }
      final shown = _institutionDraft[key] ?? current;
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DropdownButtonFormField<String>(
          key: ValueKey('institution-$key-$shown'),
          value: options.contains(shown) ? shown : options.first,
          isExpanded: true,
          itemHeight: null,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: EduFlowIcon(_infoGlyph(label), size: 20),
            helperText:
                _institutionDraft.containsKey(key) ? 'Unsaved change' : null,
          ),
          items: options
              .map((o) => DropdownMenuItem<String>(
                    value: o,
                    child: Text(labels[o] ?? o, softWrap: true),
                  ))
              .toList(),
          onChanged: _pendingInstitutionKey == null
              ? (v) {
                  if (v != null)
                    _refresh(() {
                      if (v == current) {
                        _institutionDraft.remove(key);
                      } else {
                        _institutionDraft[key] = v;
                      }
                    });
                }
              : null,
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
            Text(
              'These apply to this institution only. Each one is set to how the platform behaves today until you change it.',
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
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

  Widget _menuTile(String title, String summary, IconData icon,
      {VoidCallback? action}) {
    final scheme = Theme.of(context).colorScheme;
    if (_settingsQuery.trim().isNotEmpty &&
        !'$title $summary'
            .toLowerCase()
            .contains(_settingsQuery.trim().toLowerCase()))
      return const SizedBox.shrink();
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(11),
        ),
        child: EduFlowIcon(icon, size: 20, color: scheme.primary),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(summary, style: Theme.of(context).textTheme.bodySmall),
      trailing: const EduFlowIcon(Icons.chevron_right_rounded, size: 20),
      onTap: action ?? () => _openSection(title),
    );
  }

  Widget _menuGroup(String title, List<Widget> rows) {
    rows = rows.where((w) => w is! SizedBox).toList();
    if (rows.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 8),
          child: Text(title,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant, fontWeight: FontWeight.w700)),
        ),
        Material(
          color: scheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: TierPalette.hairlineBorder(dark)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var index = 0; index < rows.length; index++) ...[
              if (index > 0)
                Divider(
                    height: 1,
                    indent: 62,
                    color: TierPalette.hairlineBorder(dark)),
              rows[index],
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _editAction(bool editing, VoidCallback toggle,
          {bool saving = false}) =>
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: saving ? null : toggle,
          icon: EduFlowIcon(editing ? Icons.check : Icons.edit_outlined,
              size: 18),
          label: Text(saving
              ? 'Saving…'
              : editing
                  ? 'Done'
                  : 'Edit'),
        ),
      );

  Widget _editNote(String message) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: Text(message, style: Theme.of(context).textTheme.bodySmall),
      );

  void _openSettingsDestination(Widget screen) {
    // Keep the original sidebar/deep-route permission contract. Moving
    // discovery into Settings must not grant access to a previously denied role.
    final auth = context.read<AuthProvider>();
    if (!auth.isAuthenticated || !auth.hasPermission('settings.view')) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  List<Widget> _landing(AuthProvider auth) => [
        ServiceDirectorySearch(
            hint: 'Search settings',
            controller: _settingsSearch,
            onChanged: (v) => setState(() => _settingsQuery = v)),
        const SizedBox(height: 16),
        if (auth.isAuthenticated)
          _menuGroup('Account', [
            _menuTile('Change password', 'Manage your account login',
                Icons.lock_reset_rounded,
                action: () => showChangePassword(context)),
            if (auth.hasPermission('settings.view'))
              _menuTile(
                  'Two-factor sign-in',
                  'Secure your account with an authenticator app and recovery codes',
                  Icons.lock_person_outlined,
                  action: () => _openSettingsDestination(
                      const MfaScreen(detailRoute: true))),
          ]),
        _menuGroup('Institution', [
          _menuTile(
              'Institution Profile',
              'School details, affiliation and subscription',
              Icons.apartment_outlined),
          _menuTile(
              'Organization console',
              'Campuses, payroll and institutional models',
              Icons.account_tree_outlined),
          _menuTile('Academic setup', 'Academic years, shifts and campuses',
              Icons.calendar_month_outlined),
          if (_institutionSettings != null)
            _menuTile('Institution preferences',
                'Attendance, grading and fee cycle', Icons.settings_rounded),
          _menuTile('Domain & DNS', 'Domain configuration', Icons.dns_outlined),
        ]),
        _menuGroup('Notifications', [
          if (_notificationMatrix != null)
            _menuTile('Email notifications',
                'Mail templates and event preferences', Icons.email_outlined),
          _menuTile(
              'Notification policy',
              'Recipients, delivery channels and severity',
              Icons.policy_outlined,
              action: () => _openSettingsDestination(
                  const NotificationPolicyScreen(detailRoute: true))),
          if (auth.isAuthenticated && auth.hasPermission('settings.view'))
            _menuTile('Push notifications', 'Manage device alerts and delivery',
                Icons.notifications_active_outlined,
                action: () => _openSettingsDestination(
                    const PushScreen(detailRoute: true))),
        ]),
        _menuGroup('Admissions', [
          _menuTile(
              'Admission documents',
              'Document checklist and missing items',
              Icons.description_outlined),
        ]),
        _menuGroup('Billing & security', [
          _menuTile('Online payments', 'Razorpay configuration',
              Icons.payment_rounded),
          _menuTile('Role-Based Access Control (RBAC)',
              'View roles and permissions', Icons.security),
        ]),
        _menuGroup('Personalization', [
          _menuTile('Appearance', 'Dark mode and accent color',
              Icons.dark_mode_outlined),
        ]),
      ];

  List<Widget> _sectionContent(
      String section, AuthProvider auth, bool isDark, bool isMobile) {
    final org = auth.org;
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
                : 0.0));
    final currentType = (org?.institutionType ?? 'k12_school').toLowerCase();
    switch (section) {
      case 'Institution Profile':
        final cs = Theme.of(context).colorScheme;
        final typeName = switch (currentType) {
          'k12_school' => 'K–12 school',
          'college' => 'College',
          'university' => 'University',
          _ => categoryTitle,
        };
        return [
          // The school identity is separate from configurable facts and billing.
          Card(
            color: cs.primaryContainer.withValues(alpha: .42),
            child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                  color: cs.primaryContainer,
                                  borderRadius: BorderRadius.circular(14)),
                              child: EduFlowIcon(Icons.school_outlined,
                                  color: cs.primary, size: 26)),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(
                                    org?.name ?? 'Institution name unavailable',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(
                                            fontWeight: FontWeight.w700)),
                                const SizedBox(height: 5),
                                Text(typeName,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(color: cs.onSurfaceVariant)),
                              ])),
                        ]),
                    const SizedBox(height: 16),
                    Text('Institution web address',
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(color: cs.onSurfaceVariant)),
                    const SizedBox(height: 6),
                    SelectableText(org?.slug == null
                        ? 'Not set'
                        : '${org!.slug}.${AppConstants.baseDomain}'),
                  ],
                )),
          ),
          const SizedBox(height: 14),
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Academic configuration',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        _infoRow(
                          label: 'Affiliation Board',
                          value: (org?.boardAffiliation ?? '').isEmpty
                              ? 'Not set'
                              : org!.boardAffiliation!,
                          action: auth.hasPermission('settings.manage')
                              ? FilledButton.icon(
                                  onPressed: () => _editBoard(auth),
                                  icon: const EduFlowIcon(Icons.edit_outlined,
                                      size: 16),
                                  label: const Text('Edit board'),
                                )
                              : null,
                        ),
                        const Divider(height: 14),
                        _infoRow(
                            label: 'Currency & Timezone',
                            value:
                                '${org?.currency ?? 'Not set'} · ${org?.timezone ?? 'Not set'}'),
                      ]))),
          const SizedBox(height: 14),
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Subscription',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                                child: Text(org?.planName ?? 'Plan unavailable',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                            fontWeight: FontWeight.w700))),
                            if (org?.subscriptionStatus != null)
                              EduFlowStatusBadge(
                                  label:
                                      org!.subscriptionStatus!.toUpperCase()),
                          ]),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () async {
                          try {
                            final res = await ApiService().get('/plans');
                            if (!mounted) return;
                            await showPlansDialog(context,
                                plans: res is List ? res : const [],
                                currentPlanName: org?.planName);
                          } catch (e) {
                            if (mounted) _toast(friendlyError(e));
                          }
                        },
                        icon:
                            const EduFlowIcon(Icons.payment_rounded, size: 18),
                        label: const Text('View plans'),
                      ),
                    ],
                  ))),
        ];
      case 'Organization console':
        return [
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
                          color:
                              TierPalette.softTint(TierPalette.orgTeal, isDark),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: EduFlowIcon(categoryIcon,
                            color: Theme.of(context).colorScheme.primary,
                            size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Tier 2 · Organization Admins Console ($categoryTitle)',
                              style: const TextStyle(
                                  fontSize: 15.5, fontWeight: FontWeight.bold),
                            ),
                            Text(
                              categorySubtitle,
                              style: TextStyle(
                                  fontSize: 12,
                                  color: TierPalette.textSecondary(isDark)),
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
                        Theme.of(context).colorScheme.primary,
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
                    EduFlowSearchSelect<int>(
                      value: auth.activeCampusId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Active Campus / Branch Switcher',
                        prefixIcon: EduFlowIcon(Icons.apartment_rounded),
                      ),
                      items: auth.campuses
                          .map((c) => DropdownMenuItem<int>(
                                value: c.id,
                                child: Text(c.name),
                              ))
                          .toList(),
                      onChanged: (id) {
                        if (id != null) {
                          Navigator.of(context).pop();
                          auth.switchCampus(id);
                        }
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
                                          currentType == 'university')) ||
                                  (m.key == 'coaching_center' &&
                                      (currentType == 'coaching_center' ||
                                          currentType == 'institute')) ||
                                  m.key == currentType)
                              ? m.accent
                              : TierPalette.hairlineBorder(isDark),
                        ),
                      ),
                      child: Row(
                        children: [
                          EduFlowIcon(m.icon, size: 18, color: m.accent),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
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
                                    color: TierPalette.textSecondary(isDark),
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
          )
        ];
      case 'Academic setup':
        return _setupSections(auth, isDark);
      case 'Institution preferences':
        return [
          if (auth.hasPermission('settings.manage'))
            _draftActions(notifications: false),
          if (_editingInstitution)
            _editNote('Review your changes, then Save or Cancel.'),
          _institutionSettingsCard(isDark),
        ];
      case 'Domain & DNS':
        return [const DomainDnsCard()];
      case 'Email notifications':
        return [
          if (auth.hasPermission('settings.manage'))
            _draftActions(notifications: true),
          if (_editingNotifications)
            _editNote('Review your changes, then Save or Cancel.'),
          _notificationMatrixCard(isDark),
        ];
      case 'Admission documents':
        return [
          _publicApplicationCard(isDark),
          const SizedBox(height: 12),
          _documentChecklistCard(isDark)
        ];
      case 'Online payments':
        return [
          if (auth.hasPermission('settings.manage'))
            _editAction(
                _editingPayments,
                () => _refresh(() {
                      _editingPayments = !_editingPayments;
                      if (!_editingPayments) _rzpKeySecret.clear();
                    }),
                saving: _savingPayment),
          if (_editingPayments)
            _editNote(
                'Confirm changes to payment availability. Save credentials separately.'),
          _paymentsCard(isDark),
        ];
      case 'Role-Based Access Control (RBAC)':
        return [
          // RBAC Matrix
          const Text('Role permissions',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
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
                  shape: const Border(),
                  collapsedShape: const Border(),
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.12),
                    child: EduFlowIcon(
                        switch ((r['name'] ?? '').toString().toLowerCase()) {
                          'student' => Icons.school_outlined,
                          'teacher' || 'faculty' => Icons.co_present_outlined,
                          'parent' => Icons.family_restroom_outlined,
                          'staff' => Icons.badge_outlined,
                          _ => Icons.admin_panel_settings_outlined
                        },
                        color: Theme.of(context).colorScheme.primary,
                        size: 20),
                  ),
                  title: Text(r['name'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle:
                      Text('${r['description']} • ${perms.length} Permissions'),
                  children: [
                    Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final p in perms)
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(children: [
                                    const EduFlowIcon(
                                        Icons.check_circle_outline,
                                        size: 18),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: Text(p
                                            .toString()
                                            .replaceAll('.', ' · ')
                                            .replaceAll('_', ' '))),
                                  ])),
                          ],
                        )),
                  ],
                ),
              );
            },
          ),
        ];
      case 'Appearance':
        return [const AppearanceCard()];
      default:
        return _landing(auth);
    }
  }

  @override
  Widget build(BuildContext context) => _settingsPage(context);

  Widget _settingsPage(BuildContext pageContext, {String? section}) {
    final auth = pageContext.watch<AuthProvider>();
    final width = MediaQuery.sizeOf(pageContext).width;
    final isMobile = width < 600;
    final isDark = Theme.of(pageContext).brightness == Brightness.dark;
    return Scaffold(
      appBar: section == null &&
              pageContext.findAncestorWidgetOfExactType<AppShell>() != null
          ? null
          : AppBar(
              leading: EduFlowBackButton.maybe(pageContext),
              title: Text(section ?? 'Institution Settings',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700)),
            ),
      body: EduFlowPullRefresh(
        onRefresh: _loadSettings,
        child: _isLoading
            ? const Center(child: EduFlowLoadingIndicator())
            : Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: section == null ? 640 : 720),
                  child: SingleChildScrollView(
                    key: ValueKey(section ?? 'settings-home'),
                    padding: EdgeInsets.fromLTRB(
                        isMobile ? 12 : 24,
                        16,
                        isMobile ? 12 : 24,
                        AppShell.floatingBarPadding(pageContext, 24)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: section == null
                          ? _landing(auth)
                          : _sectionContent(section, auth, isDark, isMobile),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _orgMetricChip(String label, String value, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: TierPalette.subtleSurface(isDark),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: TierPalette.hairlineBorder(isDark)),
      ),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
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
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: TierPalette.textPrimary(isDark)),
            ),
          ),
        ],
      ),
    );
  }

  IconData _infoGlyph(String label) => switch (label) {
        'School Name' || 'Institution Type' => Icons.apartment_outlined,
        'Subdomain Slug' => Icons.dns_outlined,
        'Affiliation Board' || 'Grading' => Icons.school_outlined,
        'Active Subscription' ||
        'Fee cycle' ||
        'Razorpay keys' =>
          Icons.payment_rounded,
        'Currency & Timezone' ||
        'Academic year' =>
          Icons.calendar_month_outlined,
        'Attendance' => Icons.check_circle_outline,
        _ => Icons.description_outlined,
      };

  Widget _infoRow({
    required String label,
    required String value,
    Widget? badge,
    Widget? action,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glyph = _infoGlyph(label);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: EduFlowIcon(glyph,
                size: 20, color: Theme.of(context).colorScheme.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      color: TierPalette.textSecondary(isDark), fontSize: 13)),
              const SizedBox(height: 4),
              Text(value,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 14)),
              if (badge != null || action != null)
                Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (badge != null) badge,
                        if (action != null) action,
                      ],
                    )),
            ],
          )),
        ],
      ),
    );
  }
}

/// Own the controllers for the lifetime of the modal's rendered form. Repeated
/// open/close does not retain old input listeners, focus or editing state.
class _RequirementForm extends StatefulWidget {
  const _RequirementForm();
  @override
  State<_RequirementForm> createState() => _RequirementFormState();
}

class _RequirementFormState extends State<_RequirementForm> {
  final _name = TextEditingController();
  final _days = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    _days.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EduFlowFormSheet(
        title: 'Add a required document',
        icon: Icons.description_outlined,
        onClose: () => Navigator.pop(context),
        body: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  label: StudentFormLabel('Document name', required: true),
                  prefixIcon: EduFlowIcon(Icons.description_outlined, size: 20),
                ),
                autovalidateMode: AutovalidateMode.onUserInteraction,
                validator: (v) => (v ?? '').trim().length < 2
                    ? 'Enter a document name'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _days,
                onChanged: (_) => setState(() {}),
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Days allowed after admission (optional)',
                  prefixIcon:
                      EduFlowIcon(Icons.calendar_month_outlined, size: 20),
                ),
                autovalidateMode: AutovalidateMode.onUserInteraction,
                validator: (v) {
                  final value = (v ?? '').trim();
                  if (value.isEmpty) return null;
                  final days = int.tryParse(value);
                  return days == null || days < 0 ? 'Enter valid days' : null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton.icon(
              icon: const EduFlowIcon(Icons.add_rounded),
              onPressed: _name.text.trim().length < 2 ||
                      (_days.text.trim().isNotEmpty &&
                          (int.tryParse(_days.text.trim()) == null ||
                              int.parse(_days.text.trim()) < 0))
                  ? null
                  : () {
                      if (!_formKey.currentState!.validate()) return;
                      Navigator.pop(context, {
                        'name': _name.text.trim(),
                        'due_days': int.tryParse(_days.text.trim()),
                        'is_required': true,
                        'is_active': true,
                      });
                    },
              label: const Text('Add')),
        ],
      );
}
