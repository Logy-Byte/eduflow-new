import '../core/responsive_layout.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/eduflow_search_select.dart';
import '../widgets/eduflow_icon.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_scroll_fab.dart';

import 'package:flutter/material.dart';
import '../widgets/student_form_controls.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

/// Push notifications: which phones are registered, whether the server can send,
/// and a way to prove the wiring without waiting for a real event.
class PushScreen extends StatefulWidget {
  const PushScreen({super.key, this.detailRoute = false});
  final bool detailRoute;

  @override
  State<PushScreen> createState() => _PushScreenState();
}

class _PushScreenState extends State<PushScreen> {
  static const _tabs = ['My devices', 'Send'];

  String _tab = 'My devices';
  String _query = '';
  List<dynamic> get _shownDevices => _devices
      .where((r) =>
          _query.trim().isEmpty ||
          (r is Map &&
              [r['platform'], r['token_tail']].any((v) =>
                  v
                      ?.toString()
                      .toLowerCase()
                      .contains(_query.trim().toLowerCase()) ==
                  true)))
      .toList();
  bool _isLoading = true;
  Map<String, dynamic> _status = {};
  List<dynamic> _devices = [];
  List<dynamic> _people = [];

  final _testTitle = TextEditingController(text: 'Test notification');
  final _testBody = TextEditingController(text: 'This is a test from EduFlow.');
  final _sendTitle = TextEditingController();
  final _sendBody = TextEditingController();
  final _testTitleKey = GlobalKey<FormFieldState<String>>();
  final _testBodyKey = GlobalKey<FormFieldState<String>>();
  final _sendTitleKey = GlobalKey<FormFieldState<String>>();
  final _sendBodyKey = GlobalKey<FormFieldState<String>>();
  final _sendPersonKey = GlobalKey<FormFieldState<int>>();
  int? _sendToId;
  bool _sending = false;
  bool get _configured => _status['configured'] == true;
  bool get _testValid =>
      _testTitle.text.trim().isNotEmpty && _testBody.text.trim().isNotEmpty;
  bool get _personValid =>
      _sendToId != null &&
      _sendTitle.text.trim().isNotEmpty &&
      _sendBody.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _testTitle.dispose();
    _testBody.dispose();
    _sendTitle.dispose();
    _sendBody.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/push/status'),
        ApiService().get('/push/devices'),
      ]);
      if (!mounted) return;
      setState(() {
        _status = results[0] is Map<String, dynamic>
            ? results[0] as Map<String, dynamic>
            : {};
        _devices = results[1] is List ? results[1] as List : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  Future<void> _loadPeople() async {
    if (_people.isNotEmpty) return;
    try {
      final res = await ApiService().get('/users');
      if (!mounted) return;
      setState(() => _people = res is List ? res : []);
    } catch (e) {
      if (!mounted) return;
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<void> _registerDevice() async {
    final device = await showEduFlowModal<Map<String, String>>(
      context: context,
      builder: (ctx) => const _RegisterDeviceDialog(),
    );
    if (device == null) return;
    try {
      await ApiService().post('/push/devices', device);
      _toast('Device registered');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _removeDevice(Map<String, dynamic> device) async {
    final tail = device['token_tail']?.toString() ?? 'this device';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Remove this device?'),
        content: Text(
          'Ending in $tail. It stops receiving notifications until it is registered again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final token = device['token']?.toString();
    if (token == null || token.isEmpty) {
      _toast('This device cannot be removed from here. Reload and try again.');
      return;
    }
    try {
      await ApiService().delete(
        '/push/devices?token=${Uri.encodeQueryComponent(token)}',
      );
      _toast('Device removed');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _sendTest() async {
    if (!_configured || !_testValid || _sending) return;
    _testTitleKey.currentState?.validate();
    _testBodyKey.currentState?.validate();
    final title = _testTitle.text.trim();
    final body = _testBody.text.trim();
    if (title.isEmpty || body.isEmpty) {
      _toast('Add a title and a message');
      return;
    }
    setState(() => _sending = true);
    try {
      final res = await ApiService().post('/push/test', {
        'title': title,
        'body': body,
      });
      final sent = res is Map ? res['sent'] : null;
      _toast('Sent to $sent device(s)');
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendToPerson() async {
    if (!_configured ||
        !_personValid ||
        _sending ||
        !(context.read<AuthProvider>().hasPermission('settings.manage') ||
            context.read<AuthProvider>().hasPermission('communications.send')))
      return;
    _sendPersonKey.currentState?.validate();
    _sendTitleKey.currentState?.validate();
    _sendBodyKey.currentState?.validate();
    if (_sendToId == null) {
      _toast('Choose who to notify');
      return;
    }
    final title = _sendTitle.text.trim();
    final body = _sendBody.text.trim();
    if (title.isEmpty || body.isEmpty) {
      _toast('Add a title and a message');
      return;
    }
    setState(() => _sending = true);
    try {
      final res = await ApiService().post('/push/send', {
        'title': title,
        'body': body,
        'user_id': _sendToId,
      });
      final sent = res is Map ? res['sent'] : null;
      _toast('Sent to $sent device(s)');
      _sendTitleKey.currentState?.reset();
      _sendBodyKey.currentState?.reset();
      _sendTitle.clear();
      _sendBody.clear();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  static String _day(dynamic value) {
    if (value == null) return '';
    return value.toString().split('T').first;
  }

  static String _platformName(dynamic platform) =>
      switch (platform?.toString().toLowerCase()) {
        'android' => 'Android',
        'ios' => 'iPhone / iPad',
        'web' => 'Web browser',
        _ => 'Device'
      };

  static IconData _platformIcon(dynamic platform) {
    switch (platform?.toString()) {
      case 'ios':
        return Icons.phone_iphone_rounded;
      case 'web':
        return Icons.language_rounded;
      default:
        return Icons.phone_android_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('settings.manage') ||
        auth.hasPermission('communications.send');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      detailRoute: widget.detailRoute,
      maxContentWidth: EduFlowResponsive.focusedMaxWidth,
      title: 'Push notifications',
      subtitle: 'Phones that get alerts, and a way to prove they arrive',
      icon: Icons.notifications_active_outlined,
      onReload: _load,
      refreshEnabled: !_isLoading && !_sending,
      floatingActionButton: _tab == 'My devices'
          ? EduFlowAdaptiveFab(
              onPressed: _registerDevice,
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Register a device'),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_tab == 'My devices') ...[
              RoundedExpandableSearch(
                initiallyExpanded: true,
                hintText: 'Search devices…',
                tooltip: 'Search devices',
                onChanged: (q) => setState(() => _query = q),
              ),
              const SizedBox(height: 10),
            ],
            EduFlowFilterTabs<String>(
              items: _tabs,
              selectedItem: _tab,
              labelBuilder: (t) => t,
              onSelected: (t) {
                setState(() => _tab = t);
                if (t == 'Send' && canManage) _loadPeople();
              },
            ),
            const SizedBox(height: 12),
            if (_tab == 'My devices' && !_isLoading) ...[
              Text('Records: ${_shownDevices.length}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 10),
            ],
            Expanded(
              child: _isLoading
                  ? const Center(child: EduFlowLoadingIndicator())
                  : _tab == 'My devices'
                      ? _devicesTab(isDark)
                      : _sendTab(isDark, canManage),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusBanner(bool isDark) {
    final configured = _status['configured'] == true;
    final count = _status['devices'];
    final message = _status['message']?.toString();
    final color = configured ? Colors.green : Colors.orange;
    return EduFlowModuleCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EduFlowIcon(
              configured
                  ? Icons.check_circle_rounded
                  : Icons.info_outline_rounded,
              color: color,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    configured
                        ? 'Push is on, sending through ${_status['provider'] ?? 'FCM'}'
                        : 'Push is off on this server',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    configured
                        ? '$count device(s) registered for this school.'
                        : (message ??
                            'Set the Firebase credentials in the backend environment to turn sending on. Registering devices already works.'),
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _devicesTab(bool isDark) {
    final devices = _shownDevices;
    return EduFlowAdaptiveDirectoryList(
      header: [
        _statusBanner(isDark),
        const SizedBox(height: 12),
        if (devices.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Text(
              _query.trim().isNotEmpty
                  ? 'No matching devices.'
                  : 'No device is registered to you yet. Register the phone that should get your alerts; the app hands out the device token when it starts.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          )
      ],
      itemCount: devices.length,
      itemBuilder: (context, index) {
        final device = devices[index] as Map<String, dynamic>;
        final title =
            '${_platformName(device['platform'])} · …${device['token_tail'] ?? ''}';
        final lastSeen = device['last_seen_at'] != null
            ? 'Last seen ${_day(device['last_seen_at'])}'
            : 'Not seen yet';
        final recordActions = <ModuleDirectoryAction>[
          ModuleDirectoryAction(
              Icons.delete_outline, 'Remove', () => _removeDevice(device),
              destructive: true)
        ];
        void open([Object? identity]) => showReadOnlyRecord(context,
            titleHeroTag: identity,
            heading: 'Device details',
            title: title,
            icon: _platformIcon(device['platform']),
            fields: {
              'Platform': _platformName(device['platform']),
              'Masked token': '…${device['token_tail'] ?? ''}',
              'Last seen': lastSeen,
            },
            actions: recordActions);
        return ModuleDirectoryRow(
          title: title,
          icon: _platformIcon(device['platform']),
          caption: lastSeen,
          menuTooltip: 'Device actions',
          onOpenWithIdentity: open,
          actions: recordActions,
        );
      },
    );
  }

  Widget _sendTab(bool isDark, bool canManage) {
    return EduFlowModuleListView(
      children: [
        _statusBanner(isDark),
        const SizedBox(height: 12),
        EduFlowModuleCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Send a test to my devices',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  'Goes only to the devices registered to you. Sending is unavailable while server push is off.',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: _testTitleKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter a title' : null,
                  controller: _testTitle,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                      label: StudentFormLabel('Title', required: true)),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: _testBodyKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter a message' : null,
                  controller: _testBody,
                  onChanged: (_) => setState(() {}),
                  maxLines: 2,
                  decoration: const InputDecoration(
                      label: StudentFormLabel('Message', required: true)),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _sending || !_configured || !_testValid
                        ? null
                        : _sendTest,
                    icon: const EduFlowIcon(Icons.send_rounded, size: 18),
                    label: const Text('Send test'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (canManage) ...[
          const SizedBox(height: 12),
          EduFlowModuleCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Notify one person',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Sends to that person\'s registered devices only.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 12),
                  EduFlowSearchSelect<int>(
                    key: _sendPersonKey,
                    validator: (v) => v == null ? 'Choose who to notify' : null,
                    searchTitle: 'Choose person',
                    initialValue: _sendToId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        label: StudentFormLabel('Person', required: true)),
                    items: _people.map((raw) {
                      final person = raw as Map<String, dynamic>;
                      final label = [
                        person['full_name']?.toString() ?? 'Person',
                        person['role_name']?.toString() ?? '',
                      ].where((s) => s.isNotEmpty).join(' · ');
                      return DropdownMenuItem<int>(
                        value: person['id'] as int,
                        child: Text(label, overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (v) => setState(() => _sendToId = v),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    key: _sendTitleKey,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Enter a title' : null,
                    controller: _sendTitle,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                        label: StudentFormLabel('Title', required: true)),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    key: _sendBodyKey,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Enter a message' : null,
                    controller: _sendBody,
                    onChanged: (_) => setState(() {}),
                    maxLines: 2,
                    decoration: const InputDecoration(
                        label: StudentFormLabel('Message', required: true)),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: _sending || !_configured || !_personValid
                          ? null
                          : _sendToPerson,
                      icon: const EduFlowIcon(Icons.send_rounded, size: 18),
                      label: const Text('Send notification'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _RegisterDeviceDialog extends StatefulWidget {
  const _RegisterDeviceDialog();

  @override
  State<_RegisterDeviceDialog> createState() => _RegisterDeviceDialogState();
}

class _RegisterDeviceDialogState extends State<_RegisterDeviceDialog> {
  final _formKey = GlobalKey<FormState>();
  final _token = TextEditingController();
  String _platform = 'android';

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowFormSheet(
      title: 'Register a device',
      icon: Icons.devices_outlined,
      body: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste the device token the app shows when it starts. The same token registered again just refreshes it.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextFormField(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              controller: _token,
              decoration: const InputDecoration(
                  label: StudentFormLabel('Device token', required: true)),
              validator: (v) => (v ?? '').trim().length < 8
                  ? 'That token is too short'
                  : null,
            ),
            const SizedBox(height: 12),
            EduFlowSearchSelect<String>(
              initialValue: _platform,
              decoration: const InputDecoration(labelText: 'Platform'),
              items: const [
                DropdownMenuItem(value: 'android', child: Text('Android')),
                DropdownMenuItem(value: 'ios', child: Text('iOS')),
                DropdownMenuItem(value: 'web', child: Text('Web')),
              ],
              onChanged: (v) => setState(() => _platform = v ?? 'android'),
            ),
          ],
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
              'token': _token.text.trim(),
              'platform': _platform,
            });
          },
          child: const Text('Register'),
        ),
      ],
    );
  }
}
