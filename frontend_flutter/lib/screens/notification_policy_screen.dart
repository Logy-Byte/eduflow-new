import '../widgets/eduflow_spring_switch.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:provider/provider.dart';
import '../state/auth_provider.dart';
import '../widgets/rounded_expandable_search.dart';
import 'package:flutter/material.dart';
import '../widgets/eduflow_ui_components.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_toast.dart';

/// One screen for the whole notification policy: every event, who hears about
/// it, through which channels, and how severe it is.
class NotificationPolicyScreen extends StatefulWidget {
  const NotificationPolicyScreen({super.key});

  @override
  State<NotificationPolicyScreen> createState() =>
      _NotificationPolicyScreenState();
}

class _NotificationPolicyScreenState extends State<NotificationPolicyScreen> {
  bool _loading = true;
  bool _editing = false;
  String _query = '';
  final _searchController = TextEditingController();
  String? _error;
  String? _pendingEvent;
  Map<String, dynamic> _events = {};
  List<String> _channels = const [];
  List<String> _severities = const [];
  List<String> _roles = const ['parent', 'teacher', 'admin'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await ApiService().get('/notification-policy');
      if (!mounted) return;
      final map =
          res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
      setState(() {
        _events = (map['events'] as Map?)?.cast<String, dynamic>() ?? {};
        _channels = ((map['channels'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList();
        _severities = ((map['severities'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList();
        _roles =
            ((map['roles'] as List?) ?? const ['parent', 'teacher', 'admin'])
                .map((e) => e.toString())
                .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (quiet) rethrow;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _save(String key, Map<String, dynamic> change) async {
    if (_pendingEvent != null) return;
    final previous = Map<String, dynamic>.from(_events[key] as Map);
    // Show this pending selection immediately, retain the list and scroll,
    // and prevent duplicate writes while the server confirms it.
    setState(() {
      _pendingEvent = key;
      _events = {
        ..._events,
        key: {...previous, ...change}
      };
    });
    var saved = false;
    try {
      await ApiService().patch('/notification-policy', {
        'events': {key: change}
      });
      saved = true;
      if (mounted) await _load(quiet: true);
    } catch (e) {
      if (!mounted) return;
      if (!saved) {
        setState(() => _events = {..._events, key: previous});
        EduFlowToast.show(context, friendlyError(e));
      } else {
        // PATCH succeeded but the read-back did not. Do not undo a confirmed
        // write based on a separate refresh failure.
        EduFlowToast.show(context, 'Saved, but could not refresh the policy.');
      }
    } finally {
      if (mounted) setState(() => _pendingEvent = null);
    }
  }

  List<String> _list(dynamic value) =>
      ((value as List?) ?? const []).map((e) => e.toString()).toList();

  Widget _chips(String title, List<String> options, List<String> selected,
      void Function(String, bool)? onToggle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          children: [
            for (final option in options)
              FilterChip(
                label: Text(option, style: const TextStyle(fontSize: 11.5)),
                selected: selected.contains(option),
                onSelected:
                    onToggle == null ? null : (on) => onToggle(option, on),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final canEdit =
        context.watch<AuthProvider>().hasPermission('settings.manage');
    final editable = canEdit && _editing;
    final controlsEnabled = editable && _pendingEvent == null;
    final q = _query.trim().toLowerCase();
    final shown = _events.entries
        .where((entry) =>
            q.isEmpty ||
            entry.key.toLowerCase().contains(q) ||
            '${entry.value['label'] ?? ''}'.toLowerCase().contains(q))
        .toList();
    return Scaffold(
      appBar: AppBar(
          leading: EduFlowBackButton.maybe(context),
          title: const Text('Notification policy'),
          actions: [
            if (canEdit)
              IconButton(
                  tooltip:
                      editable ? 'Done editing' : 'Edit notification policy',
                  icon: EduFlowIcon(
                      editable ? Icons.check_rounded : Icons.edit_outlined),
                  onPressed: _pendingEvent != null
                      ? null
                      : () => setState(() => _editing = !_editing)),
          ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ApiErrorNotice(message: _error!, onRetry: _load)
              : CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      sliver: SliverToBoxAdapter(
                          child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          EduFlowCard(
                            padding: const EdgeInsets.all(12),
                            child: Row(children: [
                              Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary
                                          .withValues(alpha: .10),
                                      borderRadius: BorderRadius.circular(10)),
                                  child: EduFlowIcon(
                                      Icons.notifications_active_outlined,
                                      size: 20,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary)),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text('Delivery rules',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                                fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 3),
                                    Text(
                                        '${_events.length} event policies · Choose roles, channel order and severity.',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant))
                                  ]))
                            ]),
                          ),
                          const SizedBox(height: 6),
                          Text(
                              'Channels are tried in the configured order; unavailable channels are skipped.',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant)),
                          const SizedBox(height: 12),
                          RoundedExpandableSearch(
                              key: const ValueKey('policy-search'),
                              controller: _searchController,
                              initiallyExpanded: true,
                              hintText: 'Search delivery rules',
                              tooltip: 'Search delivery rules',
                              onChanged: (q) => setState(() => _query = q)),
                          const SizedBox(height: 10),
                          if (shown.isEmpty && q.isNotEmpty)
                            const Text('No matching policies.'),
                        ],
                      )),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      sliver: SliverList.builder(
                        itemCount: shown.length,
                        itemBuilder: (context, index) {
                          final entry = shown[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: ExpansionTile(
                              key: PageStorageKey(
                                  'delivery-policy-${entry.key}'),
                              title: Text(
                                  (entry.value['label'] ?? entry.key)
                                      .toString(),
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600)),
                              subtitle: Text(
                                '${_list(entry.value['roles']).join(', ')} · ${_list(entry.value['channels']).join(' → ')} · ${entry.value['severity']}',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              childrenPadding:
                                  const EdgeInsets.fromLTRB(16, 0, 16, 12),
                              children: [
                                if (_pendingEvent == entry.key)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Semantics(
                                      liveRegion: true,
                                      child: Text('Saving changes…',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall),
                                    ),
                                  ),
                                EduFlowSpringSwitchTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Send this notification',
                                      style: TextStyle(fontSize: 13)),
                                  value: entry.value['enabled'] != false,
                                  onChanged: !controlsEnabled
                                      ? null
                                      : (v) => _save(entry.key, {'enabled': v}),
                                ),
                                _chips(
                                    'Who hears about it',
                                    _roles,
                                    _list(entry.value['roles']),
                                    !controlsEnabled
                                        ? null
                                        : (role, on) {
                                            final next =
                                                _list(entry.value['roles']);
                                            if (on) {
                                              next.add(role);
                                            } else {
                                              next.remove(role);
                                            }
                                            _save(entry.key, {'roles': next});
                                          }),
                                const SizedBox(height: 10),
                                _chips(
                                    'Channels, in order',
                                    _channels,
                                    _list(entry.value['channels']),
                                    !controlsEnabled
                                        ? null
                                        : (channel, on) {
                                            final next =
                                                _list(entry.value['channels']);
                                            if (on) {
                                              next.add(channel);
                                            } else {
                                              next.remove(channel);
                                            }
                                            _save(
                                                entry.key, {'channels': next});
                                          }),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 12,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    const Text('Severity',
                                        style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600)),
                                    DropdownButton<String>(
                                      value: _severities
                                              .contains(entry.value['severity'])
                                          ? entry.value['severity'] as String
                                          : _severities.firstOrNull,
                                      items: [
                                        for (final s in _severities)
                                          DropdownMenuItem(
                                              value: s, child: Text(s)),
                                      ],
                                      onChanged: !controlsEnabled ||
                                              _severities.isEmpty
                                          ? null
                                          : (v) {
                                              if (v != null)
                                                _save(
                                                    entry.key, {'severity': v});
                                            },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
    );
  }
}
