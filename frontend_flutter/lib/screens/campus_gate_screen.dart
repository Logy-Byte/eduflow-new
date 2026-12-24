import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/eduflow_icon.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_edit_guard.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';

import 'package:flutter/material.dart';
import '../widgets/student_form_controls.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

bool _visitorHasCheckout(Map<dynamic, dynamic> visitor) {
  final value = visitor['check_out'] ?? visitor['check_out_at'];
  return value != null && '$value'.trim().isNotEmpty;
}

bool campusVisitorInside(Map<dynamic, dynamic> visitor) {
  final status = visitor['status']?.toString().trim().toLowerCase();
  return const {'in', 'checked_in', 'inside'}.contains(status) &&
      !_visitorHasCheckout(visitor);
}

String campusVisitorStatus(Map<dynamic, dynamic> visitor) {
  if (campusVisitorInside(visitor)) return 'Inside now';
  final status = visitor['status']?.toString().trim().toLowerCase();
  if (const {'out', 'checked_out', 'signed_out'}.contains(status) ||
      _visitorHasCheckout(visitor)) return 'Signed out';
  return 'Status not recorded';
}

/// The gate register: who is on campus now, and who has left.
class CampusGateScreen extends StatefulWidget {
  const CampusGateScreen({super.key});

  @override
  State<CampusGateScreen> createState() => _CampusGateScreenState();
}

class _CampusGateScreenState extends State<CampusGateScreen> {
  static const _tabs = ['Inside now', 'Everyone today'];

  String _tab = 'Everyone today';
  String _query = '';
  List<dynamic> get _shownVisitors => _visitors
      .where((r) =>
          _query.trim().isEmpty ||
          (r is Map &&
              [
                r['visitor_name'],
                r['purpose'],
                r['host_name'],
                r['badge_number']
              ].any((v) =>
                  v
                      ?.toString()
                      .toLowerCase()
                      .contains(_query.trim().toLowerCase()) ==
                  true)))
      .where(
          (r) => r is Map && (_tab != 'Inside now' || campusVisitorInside(r)))
      .toList();
  bool _isLoading = true;
  List<dynamic> _visitors = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    final tab = _tab;
    try {
      final res = await ApiService().get(
        '/campus/visitors',
        queryParams: {if (tab == 'Inside now') 'status': 'in'},
      );
      if (!mounted || tab != _tab) return;
      setState(() {
        _visitors = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || tab != _tab) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<void> _checkIn() async {
    final values = await showEduFlowForm<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => const _VisitorDialog(),
    );
    if (values == null) return;
    try {
      await ApiService().post('/campus/visitors', values);
      _toast('Visitor signed in');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<bool> _checkOut(Map<String, dynamic> visitor) async {
    if (!campusVisitorInside(visitor)) return false;
    try {
      await ApiService().post(
        '/campus/visitors/${visitor['id']}/check-out',
        {},
      );
      _toast('Signed out');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  static String _time(dynamic value) {
    if (value == null) return '';
    final text = value.toString();
    final parts = text.split('T');
    if (parts.length < 2) return text;
    final time = parts[1].split('.');
    return '${parts[0]} ${time[0].substring(0, time[0].length >= 5 ? 5 : time[0].length)}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Campus gate',
      subtitle: 'Visitor check-in and campus movement',
      icon: Icons.door_front_door_outlined,
      onReload: _load,
      refreshEnabled: !_isLoading,
      floatingActionButton: EduFlowAdaptiveFab(
        onPressed: _checkIn,
        icon: const EduFlowIcon(Icons.login_rounded),
        label: const Text('Sign in a visitor'),
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RoundedExpandableSearch(
              initiallyExpanded: true,
              hintText: 'Search visitors…',
              tooltip: 'Search visitors',
              onChanged: (q) => setState(() => _query = q),
            ),
            const SizedBox(height: 10),
            if (!_isLoading)
              Text('Records: ${(_shownVisitors).length}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            EduFlowFilterMenu<String>(
              items: _tabs,
              prefix: 'Status',
              selectedItem: _tab,
              labelBuilder: (t) => t,
              onSelected: (t) {
                setState(() => _tab = t);
                _load();
              },
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _isLoading
                  ? const Center(child: EduFlowLoadingIndicator())
                  : _shownVisitors.isEmpty
                      ? ServiceDirectoryEmpty(
                          icon: Icons.person_pin_circle_rounded,
                          title: _query.trim().isNotEmpty
                              ? 'No matching records.'
                              : _tab == 'Inside now'
                                  ? 'Nobody is signed in at the gate.'
                                  : 'No visitor has been signed in today.',
                        )
                      : EduFlowPagedModuleList(
                          resetKey: '$_tab:$_query',
                          totalItems: _shownVisitors.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final visitor =
                                _shownVisitors[i] as Map<String, dynamic>;
                            final inside = campusVisitorInside(visitor);
                            final title = visitor['visitor_name']?.toString() ??
                                'Visitor';
                            final recordActions = <ModuleDirectoryAction>[
                              if (inside)
                                ModuleDirectoryAction(Icons.logout_rounded,
                                    'Sign out', () => _checkOut(visitor),
                                    runFromDetail: () => _checkOut(visitor))
                            ];
                            void open([Object? identity]) =>
                                showReadOnlyRecord(context,
                                    titleHeroTag: identity,
                                    heading: 'Visitor details',
                                    title: title,
                                    icon: Icons.person_pin_circle_rounded,
                                    fields: {
                                      'Purpose': visitor['purpose'],
                                      'Host': visitor['host_name'],
                                      'Badge': visitor['badge_number'],
                                      'Check-in': _time(visitor['check_in'] ??
                                          visitor['check_in_at']),
                                      'Check-out': _time(visitor['check_out'] ??
                                          visitor['check_out_at']),
                                      'Status': campusVisitorStatus(visitor),
                                    },
                                    actions: recordActions);
                            return ModuleDirectoryRow(
                              title: title,
                              icon: Icons.person_pin_circle_rounded,
                              caption: campusVisitorStatus(visitor),
                              captionColor: inside
                                  ? (isDark
                                      ? Colors.green.shade300
                                      : Colors.green.shade800)
                                  : null,
                              menuTooltip: 'Visitor actions',
                              onOpenWithIdentity: open,
                              actions: recordActions,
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

class _VisitorDialog extends StatefulWidget {
  const _VisitorDialog();

  @override
  State<_VisitorDialog> createState() => _VisitorDialogState();
}

class _VisitorDialogState extends State<_VisitorDialog> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _purpose = TextEditingController();
  final _host = TextEditingController();
  final _badge = TextEditingController();

  @override
  void dispose() {
    for (final c in [_name, _phone, _purpose, _host, _badge]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowDirtyGuard(
        dirty: [_name, _phone, _purpose, _host, _badge]
            .any((c) => c.text.isNotEmpty),
        child: EduFlowFormSheet(
          title: 'Sign in a visitor',
          icon: Icons.badge_outlined,
          body: Form(
            key: _key,
            onChanged: () => setState(() {}),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: _name,
                    decoration: const InputDecoration(
                      label: StudentFormLabel('Visitor name', required: true),
                      hintText: 'e.g. Ravi Kumar',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Name them' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Phone (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _purpose,
                    decoration: const InputDecoration(
                      labelText: 'Why they are here',
                      hintText: 'e.g. Parent meeting, delivery',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _host,
                    decoration: const InputDecoration(
                      labelText: 'Who they are seeing (optional)',
                      hintText: 'e.g. Principal, Accounts',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _badge,
                    decoration: const InputDecoration(
                      labelText: 'Badge number (optional)',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              icon: const EduFlowIcon(Icons.login_rounded),
              onPressed: _name.text.trim().isEmpty
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      String? opt(TextEditingController c) =>
                          c.text.trim().isEmpty ? null : c.text.trim();
                      Navigator.pop(context, {
                        'visitor_name': _name.text.trim(),
                        if (opt(_phone) != null) 'phone': opt(_phone),
                        if (opt(_purpose) != null) 'purpose': opt(_purpose),
                        if (opt(_host) != null) 'host_name': opt(_host),
                        if (opt(_badge) != null) 'badge_number': opt(_badge),
                      });
                    },
              label: const Text('Sign in'),
            ),
          ],
        ));
  }
}
