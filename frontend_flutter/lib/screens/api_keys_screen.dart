import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/eduflow_icon.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_scroll_fab.dart';
import '../widgets/eduflow_module_scaffold.dart';

import 'package:flutter/material.dart';
import '../widgets/student_form_controls.dart';
import 'package:flutter/services.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

/// API keys and webhooks: what another system uses to talk to this school's data.
class ApiKeysScreen extends StatefulWidget {
  const ApiKeysScreen({super.key});

  @override
  State<ApiKeysScreen> createState() => _ApiKeysScreenState();
}

class _ApiKeysScreenState extends State<ApiKeysScreen> {
  static const _tabs = ['Keys', 'Webhooks'];
  static const _events = [
    'fees.payment_recorded',
    'fees.invoice_created',
    'student.created',
    'attendance.marked',
    'admission.application_received',
  ];

  String _tab = 'Keys';
  String _query = '';
  List<dynamic> get _shownKeys => _keys
      .where((r) =>
          _query.trim().isEmpty ||
          (r is Map &&
              [r['name'], r['prefix']].any((v) =>
                  v
                      ?.toString()
                      .toLowerCase()
                      .contains(_query.trim().toLowerCase()) ==
                  true)))
      .toList();
  List<dynamic> get _shownWebhooks => _webhooks
      .where((r) =>
          _query.trim().isEmpty ||
          (r is Map &&
              [r['url'], r['events']].any((v) =>
                  v
                      ?.toString()
                      .toLowerCase()
                      .contains(_query.trim().toLowerCase()) ==
                  true)))
      .toList();
  bool _isLoading = true;
  List<dynamic> _keys = [];
  List<dynamic> _webhooks = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/api-keys'),
        ApiService().get('/webhooks'),
      ]);
      if (!mounted) return;
      setState(() {
        _keys = results[0] is List ? results[0] as List : [];
        _webhooks = results[1] is List ? results[1] as List : [];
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

  Future<void> _createKey() async {
    final name = await showEduFlowModal<String>(
      context: context,
      builder: (ctx) => const _NameDialog(
        title: 'Create an API key',
        label: 'What is it for?',
        hint: 'e.g. Accounts import script',
        action: 'Create key',
      ),
    );
    if (name == null) return;
    try {
      final res = await ApiService().post('/api-keys', {'name': name});
      final key =
          res is Map<String, dynamic> ? res['api_key']?.toString() : null;
      if (!mounted) return;
      if (key != null) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            title: const Text('Copy this key now'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  key,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
                const SizedBox(height: 12),
                const Text(
                  'It is shown once. Only a hash is kept, so it cannot be read back. It acts as the person who created it.',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: key));
                  Navigator.pop(ctx);
                },
                child: const Text('Copy and close'),
              ),
            ],
          ),
        );
      }
      _toast('Key created');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<bool> _revokeKey(Map<String, dynamic> key) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Revoke this key?'),
        content: Text(
          'Revoke "${key['name']}"? Anything using it stops working at once. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );
    if (ok != true) return false;
    try {
      await ApiService().delete('/api-keys/${key['id']}');
      _toast('Key revoked');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<void> _addWebhook() async {
    final values = await showEduFlowModal<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _WebhookDialog(events: _events),
    );
    if (values == null) return;
    try {
      await ApiService().post('/webhooks', values);
      _toast('Webhook added');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _testWebhook(Map<String, dynamic> hook) async {
    try {
      final res = await ApiService().post('/webhooks/${hook['id']}/test', {});
      if (!mounted) return;
      final ok = res is Map<String, dynamic> ? res['ok'] : null;
      _toast(
        ok == true
            ? 'Test delivered'
            : 'The test did not get a good answer: ${res is Map ? res['detail'] ?? 'no detail' : ''}',
      );
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<bool> _deleteWebhook(Map<String, dynamic> hook) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Delete this webhook?'),
        content: Text('Delete the webhook to ${hook['url']}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return false;
    try {
      await ApiService().delete('/webhooks/${hook['id']}');
      _toast('Webhook deleted');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  static String _day(dynamic value) {
    if (value == null) return '';
    return value.toString().split('T').first;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'API keys and webhooks',
      subtitle: 'Manage integration access and event notifications',
      icon: Icons.vpn_key_rounded,
      onReload: _load,
      refreshEnabled: !_isLoading,
      floatingActionButton: EduFlowAdaptiveFab(
        onPressed: _tab == 'Keys' ? _createKey : _addWebhook,
        icon: const EduFlowIcon(Icons.add),
        label: Text(_tab == 'Keys' ? 'Create key' : 'Add webhook'),
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RoundedExpandableSearch(
              initiallyExpanded: true,
              hintText: 'Search keys or webhooks…',
              tooltip: 'Search keys or webhooks',
              onChanged: (q) => setState(() => _query = q),
            ),
            const SizedBox(height: 10),
            if (!_isLoading)
              Text(
                  'Records: ${(_tab == 'Keys' ? _shownKeys : _shownWebhooks).length}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            EduFlowFilterTabs<String>(
              items: _tabs,
              selectedItem: _tab,
              labelBuilder: (t) => t,
              onSelected: (t) => setState(() => _tab = t),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _isLoading
                  ? const Center(child: EduFlowLoadingIndicator())
                  : _tab == 'Keys'
                      ? _keysList(isDark)
                      : _webhooksList(isDark),
            ),
          ],
        ),
      ),
    );
  }

  Widget _keysList(bool isDark) {
    if (_shownKeys.isEmpty) {
      return ServiceDirectoryEmpty(
          icon: Icons.key_rounded,
          title: _query.trim().isNotEmpty
              ? 'No matching records.'
              : 'No API keys yet. A key lets another system read or write this school\'s data as the person who created it.');
    }
    return EduFlowPagedModuleList(
      totalItems: _shownKeys.length,
      resetKey: (_tab, _query),
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (context, i) {
        final key = _shownKeys[i] as Map<String, dynamic>;
        final revoked = key['revoked'] == true;
        final title = key['name']?.toString() ?? 'Key';
        // Keep the same masked metadata: no raw key material is exposed here.
        final recordActions = <ModuleDirectoryAction>[
          if (!revoked)
            ModuleDirectoryAction(
                Icons.block_rounded, 'Revoke', () => _revokeKey(key),
                destructive: true, runFromDetail: () => _revokeKey(key))
        ];
        void open([Object? identity]) => showReadOnlyRecord(context,
            titleHeroTag: identity,
            heading: 'API key details',
            title: title,
            icon: Icons.key_rounded,
            fields: {
              'Masked prefix': '${key['prefix'] ?? ''}…',
              'Created': _day(key['created_at']),
              'Last used': key['last_used_at'] != null
                  ? _day(key['last_used_at'])
                  : 'Never used',
              'Status': revoked ? 'Revoked' : 'Active',
              'Revoked on': revoked ? _day(key['revoked_at']) : null,
            },
            actions: recordActions);
        return ModuleDirectoryRow(
          title: title,
          icon: Icons.key_rounded,
          caption:
              '${key['prefix'] ?? ''}… · ${revoked ? 'Revoked' : 'Active'}',
          captionColor: !revoked
              ? (isDark ? Colors.green.shade300 : Colors.green.shade800)
              : null,
          menuTooltip: 'API key actions',
          onOpenWithIdentity: open,
          actions: recordActions,
        );
      },
    );
  }

  Widget _webhooksList(bool isDark) {
    if (_shownWebhooks.isEmpty) {
      return ServiceDirectoryEmpty(
          icon: Icons.webhook_rounded,
          title: _query.trim().isNotEmpty
              ? 'No matching records.'
              : 'No webhooks yet. A webhook tells another system when something happens here: a payment recorded, a student created, attendance marked.');
    }
    return EduFlowPagedModuleList(
      totalItems: _shownWebhooks.length,
      resetKey: (_tab, _query),
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (context, i) {
        final hook = _shownWebhooks[i] as Map<String, dynamic>;
        final events = hook['events'] is List
            ? (hook['events'] as List)
                .map((e) => _eventLabel(e.toString()))
                .join(', ')
            : '';
        final title = hook['url']?.toString() ?? '';
        final recordActions = <ModuleDirectoryAction>[
          ModuleDirectoryAction(Icons.play_arrow_rounded, 'Test webhook',
              () => _testWebhook(hook)),
          ModuleDirectoryAction(Icons.delete_outline, 'Delete webhook',
              () => _deleteWebhook(hook),
              destructive: true, runFromDetail: () => _deleteWebhook(hook)),
        ];
        void open([Object? identity]) => showReadOnlyRecord(context,
            titleHeroTag: identity,
            heading: 'Webhook details',
            title: title,
            icon: Icons.webhook_rounded,
            fields: {
              'Events': events.isEmpty ? 'No events selected' : events,
            },
            actions: recordActions);
        return ModuleDirectoryRow(
          title: title,
          icon: Icons.webhook_rounded,
          caption: hook['events'] is List
              ? '${(hook['events'] as List).length} event(s)'
              : 'No events selected',
          menuTooltip: 'Webhook actions',
          onOpenWithIdentity: open,
          actions: recordActions,
        );
      },
    );
  }
}

class _NameDialog extends StatefulWidget {
  final String title;
  final String label;
  final String hint;
  final String action;

  const _NameDialog({
    required this.title,
    required this.label,
    required this.hint,
    required this.action,
  });

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowFormSheet(
      title: widget.title,
      subtitle:
          'The key acts with your account access. Keep it private; it can be revoked later.',
      icon: Icons.key_outlined,
      body: Form(
        key: _key,
        child: TextFormField(
          autovalidateMode: AutovalidateMode.onUserInteraction,
          controller: _name,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            label: StudentFormLabel(widget.label, required: true),
            hintText: widget.hint,
          ),
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Give it a name' : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _name.text.trim().isEmpty
              ? null
              : () {
                  if (!_key.currentState!.validate()) return;
                  Navigator.pop(context, _name.text.trim());
                },
          child: Text(widget.action),
        ),
      ],
    );
  }
}

String _eventLabel(String event) => switch (event) {
      'fees.payment_recorded' => 'Fee payment recorded',
      'fees.invoice_created' => 'Fee invoice created',
      'student.created' => 'Student enrolled',
      'attendance.marked' => 'Attendance marked',
      'admission.application_received' => 'Admission application received',
      _ => event.replaceAll(RegExp(r'[._]'), ' '),
    };

class _WebhookDialog extends StatefulWidget {
  final List<String> events;
  const _WebhookDialog({required this.events});

  @override
  State<_WebhookDialog> createState() => _WebhookDialogState();
}

class _WebhookDialogState extends State<_WebhookDialog> {
  final _key = GlobalKey<FormState>();
  final _url = TextEditingController();
  final Set<String> _chosen = {};
  bool get _validUrl {
    final uri = Uri.tryParse(_url.text.trim());
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowFormSheet(
      title: 'Add a webhook',
      icon: Icons.key_outlined,
      body: Form(
        key: _key,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _url,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  label: StudentFormLabel('URL', required: true),
                  hintText: 'https://example.com/hooks/eduflow',
                ),
                validator: (v) {
                  if (!_validUrl) {
                    return 'Enter a full http(s) URL';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              const Text(
                'Which events to send',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              ...widget.events.map(
                (event) => CheckboxListTile(
                  value: _chosen.contains(event),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(_eventLabel(event),
                      style: const TextStyle(fontSize: 14)),
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      _chosen.add(event);
                    } else {
                      _chosen.remove(event);
                    }
                  }),
                ),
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
          onPressed: !_validUrl
              ? null
              : () {
                  if (!_key.currentState!.validate()) return;
                  Navigator.pop(context, {
                    'url': _url.text.trim(),
                    'events': _chosen.toList(),
                  });
                },
          child: const Text('Add webhook'),
        ),
      ],
    );
  }
}
