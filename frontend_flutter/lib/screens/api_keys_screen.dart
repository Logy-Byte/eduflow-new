import '../widgets/eduflow_scroll_fab.dart';
import '../widgets/eduflow_module_scaffold.dart';

import 'package:flutter/material.dart';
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
    final name = await showDialog<String>(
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
      final key = res is Map<String, dynamic>
          ? res['api_key']?.toString()
          : null;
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

  Future<void> _revokeKey(Map<String, dynamic> key) async {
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
    if (ok != true) return;
    try {
      await ApiService().delete('/api-keys/${key['id']}');
      _toast('Key revoked');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _addWebhook() async {
    final values = await showDialog<Map<String, dynamic>>(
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

  Future<void> _deleteWebhook(Map<String, dynamic> hook) async {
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
    if (ok != true) return;
    try {
      await ApiService().delete('/webhooks/${hook['id']}');
      _toast('Webhook deleted');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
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
      floatingActionButton: EduFlowAdaptiveFab(
        onPressed: _tab == 'Keys' ? _createKey : _addWebhook,
        icon: const Icon(Icons.add),
        label: Text(_tab == 'Keys' ? 'Create key' : 'Add webhook'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EduFlowFilterTabs<String>(
              items: _tabs,
              selectedItem: _tab,
              labelBuilder: (t) => t,
              onSelected: (t) => setState(() => _tab = t),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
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
    if (_keys.isEmpty) {
      return Center(
        child: Text(
          'No API keys yet. A key lets another system read or write this school\'s data as the person who created it.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: _keys.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final key = _keys[i] as Map<String, dynamic>;
        final revoked = key['revoked'] == true;
        return EduFlowModuleCard(
          child: ListTile(
            leading: Icon(
              Icons.key_rounded,
              color: revoked ? Colors.grey : Colors.amber.shade800,
            ),
            title: Text(
              key['name']?.toString() ?? 'Key',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              [
                '${key['prefix'] ?? ''}…',
                'created ${_day(key['created_at'])}',
                if (key['last_used_at'] != null)
                  'last used ${_day(key['last_used_at'])}'
                else
                  'never used',
                if (revoked) 'revoked ${_day(key['revoked_at'])}',
              ].join(' · '),
            ),
            trailing: revoked
                ? Text(
                    'Revoked',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  )
                : TextButton(
                    onPressed: () => _revokeKey(key),
                    child: const Text('Revoke'),
                  ),
          ),
        );
      },
    );
  }

  Widget _webhooksList(bool isDark) {
    if (_webhooks.isEmpty) {
      return Center(
        child: Text(
          'No webhooks yet. A webhook tells another system when something happens here: a payment recorded, a student created, attendance marked.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: _webhooks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final hook = _webhooks[i] as Map<String, dynamic>;
        final events = hook['events'] is List
            ? (hook['events'] as List).join(', ')
            : '';
        return EduFlowModuleCard(
          child: ListTile(
            leading: const Icon(Icons.webhook_rounded),
            title: Text(
              hook['url']?.toString() ?? '',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(events.isEmpty ? 'No events selected' : events),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: () => _testWebhook(hook),
                  child: const Text('Test'),
                ),
                IconButton(
                  tooltip: 'Delete webhook',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _deleteWebhook(hook),
                ),
              ],
            ),
          ),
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
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: Form(
        key: _key,
        child: TextFormField(
          controller: _name,
          decoration: InputDecoration(
            labelText: widget.label,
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
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, _name.text.trim());
          },
          child: Text(widget.action),
        ),
      ],
    );
  }
}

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

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Add a webhook'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _key,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _url,
                  decoration: const InputDecoration(
                    labelText: 'URL',
                    hintText: 'https://example.com/hooks/eduflow',
                  ),
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (!text.startsWith('http://') &&
                        !text.startsWith('https://')) {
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
                    title: Text(event, style: const TextStyle(fontSize: 12)),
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
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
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
