import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_toast.dart';

/// One screen for the whole notification policy: every event, who hears about
/// it, through which channels, and how severe it is.
class NotificationPolicyScreen extends StatefulWidget {
  const NotificationPolicyScreen({super.key});

  @override
  State<NotificationPolicyScreen> createState() => _NotificationPolicyScreenState();
}

class _NotificationPolicyScreenState extends State<NotificationPolicyScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _events = {};
  List<String> _channels = const [];
  List<String> _severities = const [];
  List<String> _roles = const ['parent', 'teacher', 'admin'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ApiService().get('/notification-policy');
      if (!mounted) return;
      final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
      setState(() {
        _events = (map['events'] as Map?)?.cast<String, dynamic>() ?? {};
        _channels = ((map['channels'] as List?) ?? const []).map((e) => e.toString()).toList();
        _severities = ((map['severities'] as List?) ?? const []).map((e) => e.toString()).toList();
        _roles = ((map['roles'] as List?) ?? const ['parent', 'teacher', 'admin'])
            .map((e) => e.toString())
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _save(String key, Map<String, dynamic> change) async {
    try {
      await ApiService().patch('/notification-policy', {
        'events': {key: change}
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      EduFlowToast.show(context, friendlyError(e));
    }
  }

  List<String> _list(dynamic value) =>
      ((value as List?) ?? const []).map((e) => e.toString()).toList();

  Widget _chips(String title, List<String> options, List<String> selected,
      void Function(String, bool) onToggle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          children: [
            for (final option in options)
              FilterChip(
                label: Text(option, style: const TextStyle(fontSize: 11.5)),
                selected: selected.contains(option),
                onSelected: (on) => onToggle(option, on),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notification policy')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ApiErrorNotice(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Text(
                      'Who hears about each event, and through which channel. Channels are tried in the order set here; one that cannot be used is skipped and the next is tried.',
                      style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 12),
                    for (final entry in _events.entries)
                      Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ExpansionTile(
                          title: Text((entry.value['label'] ?? entry.key).toString(),
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            '${_list(entry.value['roles']).join(', ')} · ${_list(entry.value['channels']).join(' → ')} · ${entry.value['severity']}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          children: [
                            SwitchListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Send this notification',
                                  style: TextStyle(fontSize: 13)),
                              value: entry.value['enabled'] != false,
                              onChanged: (v) => _save(entry.key, {'enabled': v}),
                            ),
                            _chips('Who hears about it', _roles, _list(entry.value['roles']),
                                (role, on) {
                              final next = _list(entry.value['roles']);
                              if (on) {
                                next.add(role);
                              } else {
                                next.remove(role);
                              }
                              _save(entry.key, {'roles': next});
                            }),
                            const SizedBox(height: 10),
                            _chips('Channels, in order', _channels, _list(entry.value['channels']),
                                (channel, on) {
                              final next = _list(entry.value['channels']);
                              if (on) {
                                next.add(channel);
                              } else {
                                next.remove(channel);
                              }
                              _save(entry.key, {'channels': next});
                            }),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                const Text('Severity',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                const SizedBox(width: 12),
                                DropdownButton<String>(
                                  value: _severities.contains(entry.value['severity'])
                                      ? entry.value['severity'] as String
                                      : _severities.first,
                                  items: [
                                    for (final s in _severities)
                                      DropdownMenuItem(value: s, child: Text(s)),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) _save(entry.key, {'severity': v});
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
    );
  }
}
