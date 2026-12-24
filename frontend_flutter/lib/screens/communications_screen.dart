import '../core/responsive_layout.dart';

import 'package:intl/intl.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../widgets/app_shell.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_edit_guard.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_pull_refresh.dart';
import '../widgets/eduflow_scroll_fab.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/student_form_controls.dart';

class CommunicationsScreen extends StatefulWidget {
  const CommunicationsScreen({super.key});

  @override
  State<CommunicationsScreen> createState() => _CommunicationsScreenState();
}

class _CommunicationsScreenState extends State<CommunicationsScreen> {
  // Read-only directories are the entry point. Composition is a separate
  // route, not an editable form displayed on every visit.
  int _tab = 1; // Delivery logs, campaigns, opt-outs.
  bool _loading = true;
  Future<void>? _pendingLoad;
  bool _changingRecord = false;
  String _logFilterChannel = 'all';
  String _query = '';
  final _searchCtrl = TextEditingController();
  final _pages = [0, 0, 0, 0];
  final _pageSizes = [10, 10, 10, 10];
  final _errors = <int, String>{};
  Map<String, dynamic> _categoriesMap = {};
  List<dynamic> _presets = [],
      _classes = [],
      _logs = [],
      _campaigns = [],
      _dueCampaigns = [],
      _optOuts = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  static String _shortWhen(dynamic iso) {
    if (iso == null) return '';
    final text = iso.toString().replaceFirst('T', ' ').split('.').first;
    return text.length > 16 ? text.substring(0, 16) : text;
  }

  static bool _isDue(Map c) {
    final at = c['send_at'];
    if (at == null) return false;
    final when = DateTime.tryParse(at.toString());
    if (when == null) return false;
    return when.isBefore(DateTime.now());
  }

  String _scheduleLine(Map c) {
    final at = c['send_at'];
    if (at == null) return 'Not scheduled';
    final repeat = '${c['repeat'] ?? 'none'}';
    final runs = (c['run_count'] as num?)?.toInt() ?? 0;
    final parts = [
      _isDue(c) ? 'DUE NOW' : 'Next run ${_shortWhen(at)}',
      if (repeat != 'none') repeat,
      if (c['last_run_at'] != null) 'last ${_shortWhen(c['last_run_at'])}',
      if (runs > 0) '$runs run(s)',
    ];
    return parts.join(' · ');
  }

  /// Queues a campaign for a date and time, optionally repeating.
  Future<void> _scheduleCampaign(Map c) async {
    if (!mounted || !_canSend() || _changingRecord || c['id'] == null) return;
    final now = DateTime.now();
    final existing = c['send_at'] == null
        ? null
        : DateTime.tryParse(c['send_at'].toString());
    final day = await showDatePicker(
      context: context,
      initialDate:
          existing != null &&
              existing.isAfter(now) &&
              existing.isBefore(now.add(const Duration(days: 730)))
          ? existing
          : now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
      helpText: 'Send this campaign on',
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        existing ?? DateTime(now.year, now.month, now.day, 9),
      ),
      helpText: 'At what time',
    );
    if (time == null || !mounted) return;
    final at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (!at.isAfter(DateTime.now())) {
      EduFlowToast.showError(context, 'Pick a time in the future.');
      return;
    }
    var repeat = '${c['repeat'] ?? 'none'}';
    if (!['none', 'daily', 'weekly', 'monthly'].contains(repeat)) {
      repeat = 'none';
    }
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Repeat'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in const ['none', 'daily', 'weekly', 'monthly'])
              ListTile(
                dense: true,
                selected: option == repeat,
                title: Text(option == 'none' ? 'Once' : option),
                trailing: option == repeat
                    ? const Icon(Icons.check_rounded, size: 18)
                    : null,
                onTap: () => Navigator.pop(ctx, option),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (chosen == null || !mounted || !_canSend() || _changingRecord) return;
    setState(() => _changingRecord = true);
    try {
      await ApiService().put('/communications/campaigns/${c['id']}/schedule', {
        'send_at': at.toIso8601String(),
        'repeat': chosen,
      });
      if (!mounted) return;
      EduFlowToast.showSuccess(
        context,
        'Scheduled for ${_shortWhen(at.toIso8601String())}${chosen == 'none' ? '' : ' · $chosen'}',
      );
      _loadData();
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _changingRecord = false);
    }
  }

  Future<void> _sendDueNow() async {
    if (!mounted || !_canSend() || _changingRecord) return;
    final count = _dueCampaigns.length;
    if (count == 0) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Send $count due campaign(s) now?'),
        content: const Text(
          'Each one goes out on its own channel to its audience, and a repeating campaign moves to its next date. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send now'),
          ),
        ],
      ),
    );
    if (go != true || !mounted || !_canSend() || _changingRecord) return;
    setState(() => _changingRecord = true);
    try {
      final res = await ApiService().post(
        '/communications/campaigns/dispatch-due',
        {},
      );
      if (!mounted) return;
      final sent = res is Map ? res['dispatched'] : null;
      EduFlowToast.showSuccess(context, 'Dispatched ${sent ?? 0} campaign(s).');
      _loadData();
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _changingRecord = false);
    }
  }

  Future<void> _unscheduleCampaign(Map row) async {
    if (!mounted || !_canSend() || _changingRecord || row['id'] == null) return;
    setState(() => _changingRecord = true);
    try {
      await ApiService().put(
        '/communications/campaigns/${row['id']}/schedule',
        {'send_at': null},
      );
      if (mounted) {
        EduFlowToast.showSuccess(context, 'Schedule cleared.');
        await _loadData();
      }
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _changingRecord = false);
    }
  }

  Future<void> _loadData() =>
      _pendingLoad ??= _fetchData().whenComplete(() => _pendingLoad = null);

  Future<void> _fetchData() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final endpoints = [
      '/communications/categories',
      '/classes',
      '/communications/logs',
      '/communications/campaigns',
      '/communications/opt-out',
      '/communications/campaigns/due',
    ];
    final errors = <int, String>{};
    final results = await Future.wait<dynamic>([
      for (var i = 0; i < endpoints.length; i++)
        ApiService().get(endpoints[i]).catchError((Object error) {
          errors[i] = friendlyError(error);
          return null;
        }),
    ]);
    if (!mounted) return;
    setState(() {
      final catRes = results[0];
      if (catRes is Map && catRes['categories'] is Map) {
        _categoriesMap = Map<String, dynamic>.from(catRes['categories'] as Map);
      }
      if (catRes is Map && catRes['presets'] is List) {
        _presets = catRes['presets'] as List;
      }
      // Failed reloads retain existing records and surface the error.
      if (results[1] is List) _classes = results[1] as List;
      if (results[2] is List) _logs = results[2] as List;
      if (results[3] is List) _campaigns = results[3] as List;
      if (results[4] is List) _optOuts = results[4] as List;
      if (results[5] is List) _dueCampaigns = results[5] as List;
      _errors
        ..clear()
        ..addAll(errors);
      _loading = false;
    });
  }

  bool _canSend() =>
      context.read<AuthProvider>().hasPermission('communications.send');

  Future<void> _openCompose({required bool campaign}) async {
    if (!_canSend() || _changingRecord) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _CommunicationsComposeScreen(
          campaign: campaign,
          categories: _categoriesMap,
          presets: _presets,
          classes: _classes,
        ),
      ),
    );
    if (saved == true && mounted) await _loadData();
  }

  Future<void> _changeCampaign(Map row, String status) async {
    if (!mounted || !_canSend() || _changingRecord || row['id'] == null) return;
    setState(() => _changingRecord = true);
    try {
      await ApiService().post('/communications/campaigns/${row['id']}/status', {
        'status': status,
      });
      if (mounted) {
        EduFlowToast.showSuccess(
          context,
          status == 'paused' ? 'Campaign paused.' : 'Campaign resumed.',
        );
        await _loadData();
      }
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _changingRecord = false);
    }
  }

  List<ModuleDirectoryAction> _campaignActions(Map row, bool canSend) {
    if (!canSend || row['id'] == null) return [];
    final status = row['status']?.toString().toLowerCase();
    return [
      ModuleDirectoryAction(
        Icons.schedule_rounded,
        row['send_at'] == null ? 'Schedule' : 'Reschedule',
        () => _scheduleCampaign(row),
        enabled: !_changingRecord,
      ),
      if (row['send_at'] != null)
        ModuleDirectoryAction(
          Icons.event_busy_rounded,
          'Unschedule',
          () => _unscheduleCampaign(row),
          enabled: !_changingRecord,
        ),
      if (status == 'active')
        ModuleDirectoryAction(
          Icons.pause_circle_outline,
          'Pause',
          () => _changeCampaign(row, 'paused'),
          enabled: !_changingRecord,
        ),
      if (status == 'paused')
        ModuleDirectoryAction(
          Icons.play_circle_outline,
          'Resume',
          () => _changeCampaign(row, 'active'),
          enabled: !_changingRecord,
        ),
    ];
  }

  Future<void> _openCampaign(Map row, [Object? identity]) async {
    await showReadOnlyRecord(
      context,
      heading: 'Campaign details',
      titleHeroTag: identity,
      title: _title(row['name'], 'Campaign'),
      icon: Icons.campaign_outlined,
      fields: {
        'Channel': _channelName(row['channel']),
        'Category': _categoryName(row['category']),
        'Audience': row['audience'],
        'Status': row['status'],
        'Schedule': _scheduleLine(row),
        if (row['channel'] == 'call')
          'Calling hours':
              row['calling_hours_start'] == null &&
                  row['calling_hours_end'] == null
              ? null
              : '${row['calling_hours_start'] ?? '—'}–${row['calling_hours_end'] ?? '—'}',
        'Maximum retries': row['max_retries'],
        if (row['channel'] == 'call') 'Voice call mode': row['call_mode'],
        if (row['channel'] == 'call' && row['call_mode'] == 'one_way_audio')
          'Audio URL': row['audio_url'],
        'Message': row['message_text'] ?? row['message'],
        'Date added': _prettyStamp(row['created_at']),
      },
      actions: _campaignActions(row, _canSend()),
    );
  }

  Future<void> _openDndForm() async {
    if (!_canSend() || _changingRecord) return;
    final saved = await showEduFlowModal<bool>(
      context: context,
      builder: (_) => const _OptOutForm(),
    );
    if (mounted && saved == true) {
      EduFlowToast.showSuccess(context, 'Opt-out added.');
      await _loadData();
    }
  }

  Future<void> _removeOptOut(Map row) async {
    if (!_canSend() || _changingRecord || row['id'] == null) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove opt-out?'),
        content: Text(
          '${_title(row['target'], 'This contact')} may receive communications again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true || !_canSend() || _changingRecord) return;
    setState(() => _changingRecord = true);
    try {
      await ApiService().delete('/communications/opt-out/${row['id']}');
      if (mounted) {
        EduFlowToast.showSuccess(context, 'Opt-out removed.');
        await _loadData();
      }
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _changingRecord = false);
    }
  }

  Future<void> _openOptOut(Map row, [Object? identity]) async {
    final action = await showReadOnlyRecord(
      context,
      heading: 'Opt-out details',
      titleHeroTag: identity,
      title: _title(row['target'], 'Contact'),
      icon: Icons.do_not_disturb_on_outlined,
      fields: {
        'Channel': _channelName(row['channel']),
        'Reason': row['reason'],
        'Date added': _prettyStamp(row['created_at']),
      },
      canDelete: _canSend() && !_changingRecord && row['id'] != null,
    );
    if (mounted && action == RecordPageAction.delete) await _removeOptOut(row);
  }

  void _openLog(Map row, [Object? identity]) => showReadOnlyRecord(
    context,
    heading: 'Dispatch details',
    titleHeroTag: identity,
    title:
        '${_channelName(row['channel'])} · ${_categoryName(row['category'])}',
    icon: _channelIcon(row['channel']),
    detailBuilder: (_) => _DispatchDetailContent(row: row),
    fields: {
      'Recipient': row['recipient_target'],
      'Status': row['status'],
      'Message preview': row['message_preview'],
      'Sent at': row['created_at'] ?? row['sent_at'],
      'Delivery error': row['error_message'] ?? row['error'],
    },
  );

  String _title(Object? value, String fallback) =>
      value == null || value.toString().trim().isEmpty
      ? fallback
      : value.toString();

  String _categoryName(Object? raw) {
    final category = _categoriesMap[raw?.toString()];
    return _title(
      category is Map ? category['label'] : category,
      _title(raw, 'Not available'),
    );
  }

  String _channelName(Object? raw) {
    switch (raw?.toString().toLowerCase()) {
      case 'email':
        return 'Email';
      case 'sms':
        return 'SMS';
      case 'call':
        return 'Voice call';
      case 'whatsapp':
        return 'WhatsApp';
      case 'all':
        return 'All channels';
      default:
        return _title(raw, 'Dispatch');
    }
  }

  static IconData _channelIcon(Object? raw) =>
      switch (raw?.toString().toLowerCase()) {
        'email' => Icons.email_outlined,
        'sms' => Icons.sms_outlined,
        'call' => Icons.phone_in_talk_outlined,
        'whatsapp' => Icons.chat_bubble_outline,
        _ => Icons.message_outlined,
      };
  static String _prettyStamp(Object? value) {
    final dt = DateTime.tryParse('${value ?? ''}');
    return dt == null
        ? 'Unavailable'
        : DateFormat('d MMM yyyy, h:mm a').format(dt.toLocal());
  }

  String? _statusCaption(Map row) {
    final raw = row['status']?.toString().toLowerCase();
    if (raw == null || raw.isEmpty) return null;
    return raw[0].toUpperCase() + raw.substring(1).replaceAll('_', ' ');
  }

  Color? _statusColor(Map row) {
    final scheme = Theme.of(context).colorScheme;
    switch (row['status']?.toString().toLowerCase()) {
      case 'sent':
      case 'active':
        return Theme.of(context).brightness == Brightness.dark
            ? const Color(0xff78d9a7)
            : const Color(0xff187845);
      case 'failed':
      case 'error':
        return scheme.error;
      default:
        return null;
    }
  }

  bool _matches(Iterable<Object?> fields) {
    final query = _query.trim().toLowerCase();
    return query.isEmpty ||
        fields.any(
          (value) => value?.toString().toLowerCase().contains(query) == true,
        );
  }

  List<Map> _filteredRows() {
    if (_tab == 1) {
      return _logs
          .whereType<Map>()
          .where(
            (row) =>
                (_logFilterChannel == 'all' ||
                    row['channel']?.toString().toLowerCase() ==
                        _logFilterChannel) &&
                _matches([
                  row['channel'],
                  _categoryName(row['category']),
                  row['category'],
                  row['recipient_target'],
                  row['message_preview'],
                  row['status'],
                ]),
          )
          .toList();
    }
    if (_tab == 2) {
      return _campaigns
          .whereType<Map>()
          .where(
            (row) => _matches([
              row['name'],
              row['status'],
              row['channel'],
              row['category'],
              _categoryName(row['category']),
            ]),
          )
          .toList();
    }
    return _optOuts
        .whereType<Map>()
        .where(
          (row) => _matches([row['target'], row['channel'], row['reason']]),
        )
        .toList();
  }

  Widget _row(Map row, bool canSend) {
    if (_tab == 1) {
      return ModuleDirectoryRow(
        title: _title(row['recipient_target'], 'Unknown recipient'),
        caption: [
          _channelName(row['channel']),
          _categoryName(row['category']),
          if (_statusCaption(row) != null) _statusCaption(row)!,
        ].join(' · '),
        captionColor: _statusColor(row),
        icon: _channelIcon(row['channel']),
        onOpenWithIdentity: (identity) => _openLog(row, identity),
        menuTooltip: 'Dispatch actions',
      );
    }
    if (_tab == 2) {
      return ModuleDirectoryRow(
        title: _title(row['name'], 'Campaign'),
        caption: [
          _channelName(row['channel']),
          if (_statusCaption(row) != null) _statusCaption(row)!,
          _scheduleLine(row),
        ].join(' · '),
        captionColor: _statusColor(row),
        icon: Icons.campaign_outlined,
        onOpenWithIdentity: (identity) => _openCampaign(row, identity),
        menuTooltip: 'Campaign actions',
        actions: _campaignActions(row, canSend),
      );
    }
    return ModuleDirectoryRow(
      title: _title(row['target'], 'Contact'),
      caption: [
        _channelName(row['channel']),
        if (row['reason'] != null) row['reason'].toString(),
      ].join(' · '),
      icon: Icons.do_not_disturb_on_outlined,
      onOpenWithIdentity: (identity) => _openOptOut(row, identity),
      menuTooltip: 'Opt-out actions',
      actions: [
        if (canSend && row['id'] != null)
          ModuleDirectoryAction(
            Icons.delete_outline,
            'Remove opt-out',
            () => _removeOptOut(row),
            destructive: true,
            enabled: !_changingRecord,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final canSend = context.watch<AuthProvider>().hasPermission(
      'communications.send',
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final compactShell =
        context.findAncestorWidgetOfExactType<AppShell>() != null;
    final rows = _filteredRows();
    final size = _pageSizes[_tab];
    final page = _pages[_tab].clamp(
      0,
      rows.isEmpty ? 0 : (rows.length - 1) ~/ size,
    );
    final searchLabel = switch (_tab) {
      1 => 'Search message logs',
      2 => 'Search campaigns',
      _ => 'Search opt-outs',
    };
    final error = _errors[_tab + 1];
    return Scaffold(
      backgroundColor: isDark
          ? AppConstants.darkBackground
          : AppConstants.lightBackground,
      appBar: compactShell
          ? null
          : AppBar(
              leading: EduFlowBackButton.maybe(context),
              title: const Text('Communications'),
            ),
      floatingActionButton: canSend
          ? EduFlowAdaptiveFab(
              onPressed: () {
                if (_changingRecord) return;
                if (_tab == 3) {
                  _openDndForm();
                } else {
                  _openCompose(campaign: _tab == 2);
                }
              },
              icon: const EduFlowIcon(Icons.add_rounded),
              label: Text(switch (_tab) {
                1 => 'New message',
                2 => 'New campaign',
                _ => 'Add DND',
              }),
            )
          : null,
      body: EduFlowPullRefresh(
        onRefresh: _loadData,
        enabled: !_changingRecord,
        child: SafeArea(
          top: false,
          bottom: false,
          child: SingleChildScrollView(
            key: PageStorageKey('communications-tab-$_tab'),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              AppShell.floatingFabPadding(context, hasFab: canSend),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: EduFlowResponsive.directoryMaxWidth,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RoundedExpandableSearch(
                      key: const ValueKey('communications-search'),
                      initiallyExpanded: true,
                      controller: _searchCtrl,
                      hintText: searchLabel,
                      tooltip: searchLabel,
                      onChanged: (q) => setState(() {
                        _query = q;
                        _pages[_tab] = 0;
                      }),
                    ),
                    const SizedBox(height: 12),
                    EduFlowFilterTabs<int>(
                      items: const [1, 2, 3],
                      selectedItem: _tab,
                      labelBuilder: (i) => switch (i) {
                        1 => 'Delivery Logs',
                        2 => 'Campaigns',
                        _ => 'Opt-outs',
                      },
                      onSelected: (i) {
                        if (_tab == i) return;
                        FocusScope.of(context).unfocus();
                        setState(() {
                          _tab = i;
                          _query = '';
                          _searchCtrl.clear();
                          _pages[_tab] = 0;
                        });
                      },
                    ),
                    if (_tab == 1) ...[
                      const SizedBox(height: 12),
                      EduFlowFilterMenu<String>(
                        items: const [
                          'all',
                          'call',
                          'sms',
                          'whatsapp',
                          'email',
                        ],
                        selectedItem: _logFilterChannel,
                        labelBuilder: _channelName,
                        onSelected: (c) => setState(() {
                          _logFilterChannel = c;
                          _pages[_tab] = 0;
                        }),
                      ),
                    ],
                    const SizedBox(height: 8),
                    if (_tab == 2 && _dueCampaigns.isNotEmpty)
                      EduFlowCard(
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${_dueCampaigns.length} campaign(s) are due now.',
                            ),
                            if (canSend)
                              FilledButton(
                                onPressed: _changingRecord ? null : _sendDueNow,
                                child: const Text('Send due now'),
                              ),
                          ],
                        ),
                      ),
                    if (_loading) const LinearProgressIndicator(minHeight: 2),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'Could not load this list. Pull down to retry.\n$error',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (!_loading && rows.isEmpty && error == null)
                      EduFlowCard(
                        child: Text(
                          _query.trim().isNotEmpty
                              ? 'No matching records.'
                              : switch (_tab) {
                                  1 => 'No message dispatches logged yet.',
                                  2 => 'No campaigns saved yet.',
                                  _ => 'No opted-out contacts.',
                                },
                        ),
                      ),
                    if (rows.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          '${rows.length} ${rows.length == 1 ? 'record' : 'records'}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      EduFlowModuleListView.separated(
                        adaptiveDirectory: true,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: (rows.length - page * size).clamp(0, size),
                        itemBuilder: (_, i) =>
                            _row(rows[page * size + i], canSend),
                        separatorBuilder: (_, __) => const SizedBox.shrink(),
                      ),
                      if (rows.length > 10 || size != 10)
                        EduFlowPaginator(
                          totalItems: rows.length,
                          page: page,
                          pageSize: size,
                          onPageChanged: (page) =>
                              setState(() => _pages[_tab] = page),
                          onPageSizeChanged: (size) => setState(() {
                            _pageSizes[_tab] = size;
                            _pages[_tab] = 0;
                          }),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OptOutForm extends StatefulWidget {
  const _OptOutForm();

  @override
  State<_OptOutForm> createState() => _OptOutFormState();
}

class _OptOutFormState extends State<_OptOutForm> {
  final _controller = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving ||
        !context.read<AuthProvider>().hasPermission('communications.send') ||
        !_form.currentState!.validate())
      return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiService().post('/communications/opt-out', {
        'target': _controller.text.trim(),
        'channel': 'all',
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted)
        setState(() {
          _saving = false;
          _error = friendlyError(e);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSend = context.watch<AuthProvider>().hasPermission(
      'communications.send',
    );
    return PopScope(
      canPop: !_saving,
      child: EduFlowFormSheet(
        title: 'Add opt-out',
        icon: Icons.do_not_disturb_on_outlined,
        onClose: _saving ? null : () => Navigator.pop(context),
        error: _error,
        body: Form(
          key: _form,
          child: TextFormField(
            key: const ValueKey('communication-opt-out-target'),
            controller: _controller,
            onChanged: (_) => setState(() {}),
            readOnly: _saving || !canSend,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: const InputDecoration(
              label: StudentFormLabel('Phone or email', required: true),
              helperText: 'Opt out from all channels.',
              prefixIcon: EduFlowIcon(Icons.person_outline, size: 20),
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Enter a phone number or email'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _saving || !canSend || _controller.text.trim().isEmpty
                ? null
                : _save,
            child: Text(_saving ? 'Saving...' : 'Add DND'),
          ),
        ],
      ),
    );
  }
}

class _CommunicationsComposeScreen extends StatefulWidget {
  const _CommunicationsComposeScreen({
    required this.campaign,
    required this.categories,
    required this.presets,
    required this.classes,
  });
  final bool campaign;
  final Map<String, dynamic> categories;
  final List<dynamic> presets, classes;
  @override
  State<_CommunicationsComposeScreen> createState() =>
      _CommunicationsComposeScreenState();
}

class _CommunicationsComposeScreenState
    extends State<_CommunicationsComposeScreen> {
  final _form = GlobalKey<FormState>();
  late bool _campaign = widget.campaign;
  bool _sending = false;
  String _channel = 'email';
  String _category = 'general';
  String _audience = 'parents';
  String _callMode = 'one_way_tts';
  int? _classId;
  final _nameCtrl = TextEditingController();
  final _recipientsCtrl = TextEditingController();
  final _subjectCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  final _audioUrlCtrl = TextEditingController();
  final _consentCtrl = TextEditingController();

  Map<String, dynamic> get _categoriesMap => widget.categories;
  List<dynamic> get _presets => widget.presets;
  List<dynamic> get _classes => widget.classes;

  bool get _manualRequired => !_campaign && _audience == 'manual';
  bool get _audioAlternative =>
      _channel == 'call' && _callMode == 'one_way_audio';
  bool get _messageRequired => !_audioAlternative;
  bool _recipientValid(String value) => _channel == 'email'
      ? RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value)
      : RegExp(r'^\+?[0-9][0-9 ()-]{5,19}$').hasMatch(value);
  bool get _valid {
    if (_campaign && _nameCtrl.text.trim().isEmpty) return false;
    if (_manualRequired && _manualRecipients.isEmpty) return false;
    if (!_campaign && _manualRecipients.any((value) => !_recipientValid(value)))
      return false;
    if (!_campaign && _channel == 'email' && _subjectCtrl.text.trim().isEmpty)
      return false;
    final audio = Uri.tryParse(_audioUrlCtrl.text.trim());
    if (_audioAlternative &&
        _audioUrlCtrl.text.trim().isNotEmpty &&
        (audio == null || audio.scheme != 'https' || audio.host.isEmpty))
      return false;
    if (_messageCtrl.text.trim().isEmpty &&
        (!_audioAlternative || _audioUrlCtrl.text.trim().isEmpty))
      return false;
    if (!_campaign && _channel == 'call' && _consentCtrl.text.trim().isEmpty)
      return false;
    return true;
  }

  bool get _dirty =>
      [
        _nameCtrl,
        _recipientsCtrl,
        _subjectCtrl,
        _messageCtrl,
        _audioUrlCtrl,
      ].any((c) => c.text.trim().isNotEmpty) ||
      _channel != 'email' ||
      _audience != 'parents' ||
      _classId != null;
  bool get _canSend =>
      context.read<AuthProvider>().hasPermission('communications.send');
  List<String> get _manualRecipients => _recipientsCtrl.text
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  @override
  void initState() {
    super.initState();
    if (_categoriesMap.isNotEmpty && !_categoriesMap.containsKey(_category)) {
      _category = _categoriesMap.keys.first;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _recipientsCtrl.dispose();
    _subjectCtrl.dispose();
    _messageCtrl.dispose();
    _audioUrlCtrl.dispose();
    _consentCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveCampaign() async {
    if (!_canSend || _sending || !_valid || !_form.currentState!.validate())
      return;
    setState(() => _sending = true);
    try {
      await ApiService().post('/communications/campaigns', {
        'name': _nameCtrl.text.trim(),
        'channel': _channel,
        'category': _category,
        'audience': _audience == 'manual' ? 'parents' : _audience,
        if (_classId != null) 'class_id': _classId,
        'call_mode': _callMode,
        if (_audioUrlCtrl.text.trim().isNotEmpty)
          'audio_url': _audioUrlCtrl.text.trim(),
        if (_messageCtrl.text.trim().isNotEmpty)
          'message_text': _messageCtrl.text.trim(),
      });
      if (mounted) {
        EduFlowToast.showSuccess(context, 'Campaign created.');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        EduFlowToast.showError(context, friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSend = context.watch<AuthProvider>().hasPermission(
      'communications.send',
    );
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        leading: EduFlowBackButton.maybe(context),
        title: Text(_campaign ? 'New campaign' : 'New message'),
      ),
      body: EduFlowDirtyGuard(
        dirty: _dirty,
        saving: _sending,
        child: SafeArea(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: EduFlowResponsive.focusedMaxWidth,
                ),
                child: AbsorbPointer(
                  absorbing: _sending || !canSend,
                  child: Form(
                    key: _form,
                    onChanged: () => setState(() {}),
                    child: _buildComposeCard(canSend, dark),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const Map<String, String> _fallbackCategories = {
    'admissions': 'Admissions & Onboarding',
    'academic': 'Academic & Coursework',
    'attendance': 'Attendance Alerts',
    'fees': 'Fees, Invoices & Receipts',
    'examinations': 'Examinations & Results',
    'events_sports': 'Sports, Competitions & Events',
    'leaves_workflow': 'Leave & Approval Workflows',
    'certificates': 'Certificates & Credentials',
    'payroll': 'Staff Salary & Payroll',
    'security': 'Account & Security',
    'general': 'General Notices & Circulars',
  };

  Future<void> _dispatch() async {
    if (!_canSend || _sending || !_valid || !_form.currentState!.validate())
      return;
    final manualList = _manualRecipients;

    if (_audience == 'manual' && manualList.isEmpty && _classId == null) {
      EduFlowToast.showError(
        context,
        'Enter recipient addresses/phones or pick a target audience.',
      );
      return;
    }
    if (_channel != 'email' &&
        _messageCtrl.text.trim().isEmpty &&
        !(_channel == 'call' &&
            _callMode == 'one_way_audio' &&
            _audioUrlCtrl.text.trim().isNotEmpty)) {
      EduFlowToast.showError(
        context,
        _channel == 'call' && _callMode == 'one_way_audio'
            ? 'Provide an audio URL or a fallback message.'
            : 'Enter a message to send.',
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Review recipients'),
        content: Text(
          'Channel: $_channel\nAudience: $_audience\n${manualList.length} manually entered recipient(s).${_classId != null ? '\nRestricted to the selected class.' : ''}\n\nSend this message now?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const EduFlowIcon(Icons.send_rounded),
            label: const Text('Send now'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !_canSend || !_valid || _sending)
      return;
    setState(() => _sending = true);
    try {
      dynamic res;
      if (_channel == 'email') {
        res = await ApiService().post('/communications/email/send', {
          'category': _category,
          'to_emails': manualList,
          if (_audience != 'manual') 'audience': _audience,
          if (_classId != null) 'class_id': _classId,
          'context': {
            if (_subjectCtrl.text.trim().isNotEmpty)
              'subject': _subjectCtrl.text.trim(),
            if (_messageCtrl.text.trim().isNotEmpty)
              'message': _messageCtrl.text.trim(),
          },
        });
      } else {
        final endpoint = _channel == 'sms'
            ? '/communications/sms/send'
            : (_channel == 'call'
                  ? '/communications/calls/trigger'
                  : '/communications/whatsapp/send');
        res = await ApiService().post(endpoint, {
          'category': _category,
          'to_phones': manualList,
          if (_audience != 'manual') 'audience': _audience,
          if (_classId != null) 'class_id': _classId,
          if (_messageCtrl.text.trim().isNotEmpty)
            'text': _messageCtrl.text.trim(),
          if (_channel == 'call') 'call_mode': _callMode,
          if (_channel == 'call' &&
              _callMode == 'one_way_audio' &&
              _audioUrlCtrl.text.trim().isNotEmpty)
            'audio_url': _audioUrlCtrl.text.trim(),
          if (_channel == 'call') 'consent': _consentCtrl.text.trim(),
        });
      }
      final total = res is Map ? (res['total'] ?? 0) : 0;
      final sent = res is Map ? (res['sent'] ?? total) : total;
      final failed = res is Map ? (res['failed'] ?? 0) : 0;
      final error = res is Map ? res['error'] : null;
      if (!mounted) return;
      setState(() => _sending = false);
      if (failed is int && failed > 0) {
        EduFlowToast.showError(
          context,
          '$failed of $total could not be sent'
          '${error is String && error.isNotEmpty ? ': $error' : '.'}',
        );
      } else {
        EduFlowToast.showSuccess(
          context,
          'Dispatched $_channel ($_category) to $sent recipient(s).',
        );
      }
      // A response may include partial delivery. Return to logs instead of
      // leaving an already-dispatched draft ready to send duplicate messages.
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      EduFlowToast.showError(context, friendlyError(e));
    }
  }

  Widget _section(String title, IconData icon, List<Widget> children) {
    return EduFlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              EduFlowIcon(
                icon,
                size: 20,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _buildComposeCard(bool canSend, bool isDark) {
    final categoryEntries = _categoriesMap.isNotEmpty
        ? _categoriesMap.entries
              .map(
                (e) => MapEntry(
                  e.key,
                  (e.value is Map ? e.value['label'] : e.key).toString(),
                ),
              )
              .toList()
        : _fallbackCategories.entries.toList();

    final channelCard = _section(
      _campaign ? 'Campaign channel' : 'Message channel',
      Icons.send_rounded,
      [
        if (_campaign) ...[
          TextFormField(
            key: const ValueKey('communication-campaign-name'),
            controller: _nameCtrl,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: const InputDecoration(
              label: StudentFormLabel('Campaign name', required: true),
              prefixIcon: EduFlowIcon(Icons.edit_outlined, size: 20),
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Enter a campaign name'
                : null,
          ),
          const SizedBox(height: 14),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final channel in const ['email', 'sms', 'call', 'whatsapp'])
              EduFlowChoiceChip(
                label: const {
                  'email': 'Email',
                  'sms': 'SMS',
                  'call': 'Voice call',
                  'whatsapp': 'WhatsApp',
                }[channel]!,
                icon: const {
                  'email': Icons.email_outlined,
                  'sms': Icons.message_outlined,
                  'call': Icons.phone_outlined,
                  'whatsapp': Icons.chat_bubble_outline_rounded,
                }[channel]!,
                selected: _channel == channel,
                onSelected: (_) => setState(() => _channel = channel),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (_presets.isNotEmpty) ...[
          Text(
            'Quick Reason Templates (Holiday, Performance, Absentee, PTM)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: TierPalette.textSecondary(isDark),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _presets.whereType<Map>().map((p) {
              return ActionChip(
                label: Text(
                  '${p['label'] ?? p['key']}',
                  style: const TextStyle(fontSize: 12),
                ),
                onPressed: () {
                  setState(() {
                    if (p['category'] != null &&
                        categoryEntries.any((e) => e.key == p['category'])) {
                      _category = p['category'].toString();
                    }
                    _subjectCtrl.text = (p['subject'] ?? '').toString();
                    _messageCtrl.text = (p['text'] ?? '').toString();
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
        ],
        EduFlowSearchSelect<String>(
          value: categoryEntries.any((e) => e.key == _category)
              ? _category
              : categoryEntries.first.key,
          isExpanded: true,
          decoration: const InputDecoration(
            label: StudentFormLabel('Communication category', required: true),
            prefixIcon: EduFlowIcon(Icons.category_outlined, size: 20),
          ),
          items: categoryEntries
              .map(
                (e) => DropdownMenuItem(
                  value: e.key,
                  child: Text(
                    e.value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (v) => setState(() => _category = v ?? 'general'),
        ),
      ],
    );
    final recipientsCard = _section(
      'Recipients',
      Icons.people_outline_rounded,
      [
        EduFlowSearchSelect<String>(
          value: _audience,
          isExpanded: true,
          decoration: const InputDecoration(
            label: StudentFormLabel('Target audience', required: true),
            prefixIcon: EduFlowIcon(Icons.people_outline_rounded, size: 20),
          ),
          items: [
            const DropdownMenuItem(
              value: 'parents',
              child: Text('All Parents'),
            ),
            DropdownMenuItem(value: 'students', child: Text('All Students')),
            DropdownMenuItem(value: 'teachers', child: Text('Teaching Staff')),
            DropdownMenuItem(
              value: 'support_staff',
              child: Text('Support Staff'),
            ),
            DropdownMenuItem(value: 'all', child: Text('Entire Institution')),
            if (!_campaign)
              const DropdownMenuItem(
                value: 'manual',
                child: Text('Manual Recipients Only'),
              ),
          ],
          onChanged: (v) => setState(() {
            _audience = v ?? 'parents';
            if (_audience == 'manual') _classId = null;
          }),
        ),
        if (_classes.isNotEmpty && _audience != 'manual') ...[
          const SizedBox(height: 14),
          EduFlowSearchSelect<String>(
            value: _classId?.toString() ?? 'all',
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Optional Class Filter',
              prefixIcon: EduFlowIcon(Icons.school_outlined, size: 20),
            ),
            items: [
              const DropdownMenuItem<String>(
                value: 'all',
                child: Text('All Classes'),
              ),
              ..._classes
                  .whereType<Map>()
                  .where((c) => HierarchyAdapter.asInt(c['id']) != null)
                  .map(
                    (c) => DropdownMenuItem<String>(
                      value: HierarchyAdapter.asInt(c['id']).toString(),
                      child: Text('${c['name']} - ${c['section']}'),
                    ),
                  ),
            ],
            onChanged: (v) => setState(() => _classId = int.tryParse(v ?? '')),
          ),
        ],
        if (!_campaign) ...[
          const SizedBox(height: 14),
          TextFormField(
            key: const ValueKey('communication-manual-recipients'),
            controller: _recipientsCtrl,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: (_) => _manualRequired && _manualRecipients.isEmpty
                ? 'Enter a recipient address or number'
                : (_manualRecipients.any((r) => !_recipientValid(r))
                      ? 'Check the recipient address or phone number'
                      : null),
            keyboardType: _channel == 'email'
                ? TextInputType.emailAddress
                : TextInputType.text,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              label: StudentFormLabel(
                _channel == 'email'
                    ? 'Additional emails'
                    : 'Additional phone numbers',
                required: _manualRequired,
              ),
              helperText: 'Separate multiple recipients with commas',
              helperMaxLines: 2,
              prefixIcon: EduFlowIcon(
                _channel == 'email'
                    ? Icons.email_outlined
                    : Icons.phone_outlined,
                size: 20,
              ),
            ),
          ),
        ],
      ],
    );
    final messageCard = _section('Message', Icons.edit_note_rounded, [
      if (_channel == 'email' && !_campaign) ...[
        TextFormField(
          controller: _subjectCtrl,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a subject' : null,
          decoration: const InputDecoration(
            label: StudentFormLabel('Email Subject / Title', required: true),
            prefixIcon: EduFlowIcon(Icons.edit_outlined, size: 20),
          ),
        ),
      ],
      const SizedBox(height: 14),
      TextFormField(
        key: const ValueKey('communication-message-input'),
        controller: _messageCtrl,
        maxLines: 3,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        validator: (value) {
          final missing = value == null || value.trim().isEmpty;
          if (missing && _messageRequired) return 'Enter a message';
          if (missing &&
              _audioAlternative &&
              _audioUrlCtrl.text.trim().isEmpty) {
            return 'Enter a message or an audio URL';
          }
          return null;
        },
        decoration: InputDecoration(
          label: StudentFormLabel(
            'Message Content',
            required: _messageRequired,
          ),
          alignLabelWithHint: true,
        ),
      ),
      if (_channel == 'call') ...[
        const SizedBox(height: 14),
        EduFlowSearchSelect<String>(
          value: _callMode,
          isExpanded: true,
          decoration: const InputDecoration(
            label: StudentFormLabel('Voice Call Mode', required: true),
            prefixIcon: EduFlowIcon(Icons.phone_in_talk_outlined, size: 20),
          ),
          items: const [
            DropdownMenuItem(
              value: 'one_way_tts',
              child: Text('Play Message Only (One-Way TTS · No Input)'),
            ),
            DropdownMenuItem(
              value: 'one_way_audio',
              child: Text('Play Audio Recording Only (One-Way · No Input)'),
            ),
            DropdownMenuItem(
              value: 'interactive_ai',
              child: Text('Two-Way Interactive AI Voice Call'),
            ),
          ],
          onChanged: (v) => setState(() => _callMode = v ?? 'one_way_tts'),
        ),
        if (_callMode == 'one_way_audio') ...[
          const SizedBox(height: 14),
          TextFormField(
            controller: _audioUrlCtrl,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: (v) {
              final value = (v ?? '').trim();
              if (value.isEmpty)
                return _messageCtrl.text.trim().isEmpty
                    ? 'Enter an audio URL or fallback message'
                    : null;
              final url = Uri.tryParse(value);
              return url == null || url.scheme != 'https' || url.host.isEmpty
                  ? 'Enter a valid HTTPS audio URL'
                  : null;
            },
            decoration: InputDecoration(
              label: StudentFormLabel(
                'Audio URL (.mp3 / .wav)',
                required: _messageCtrl.text.trim().isEmpty,
              ),
              hintText: 'https://cdn.example.com/holiday-announcement.mp3',
              prefixIcon: EduFlowIcon(Icons.audiotrack_rounded, size: 20),
            ),
          ),
        ],
        if (!_campaign) ...[
          const SizedBox(height: 14),
          TextFormField(
            controller: _consentCtrl,
            validator: (v) =>
                (v ?? '').trim().isEmpty ? 'Enter actual consent basis' : null,
            decoration: const InputDecoration(
              labelText: 'Voice Call Consent Basis',
            ),
          ),
        ],
      ],
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: (!canSend || _sending || !_valid)
            ? null
            : (_campaign ? _saveCampaign : _dispatch),
        icon: const EduFlowIcon(Icons.send_rounded, size: 17),
        label: Text(
          _sending
              ? 'Saving...'
              : _campaign
              ? 'Save campaign'
              : 'Send via ${_channel.toUpperCase()}',
        ),
      ),
      if (!_campaign && canSend)
        TextButton.icon(
          onPressed: _sending
              ? null
              : () {
                  FocusScope.of(context).unfocus();
                  setState(() {
                    _campaign = true;
                    if (_audience == 'manual') _audience = 'parents';
                    _nameCtrl.text =
                        'Daily ${_category.toUpperCase()} (${_channel.toUpperCase()})';
                  });
                },
          icon: const EduFlowIcon(Icons.campaign_outlined),
          label: const Text('Save as campaign'),
        ),
    ]);
    return LayoutBuilder(
      builder: (context, bounds) {
        final delivery = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [channelCard, const SizedBox(height: 14), recipientsCard],
        );
        if (bounds.maxWidth >= 740) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: delivery),
              const SizedBox(width: 14),
              Expanded(child: messageCard),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [delivery, const SizedBox(height: 14), messageCard],
        );
      },
    );
  }
}

/// A dispatch is a message, not a generic database record. Preserve exact
/// preview wording and status; never infer delivery from a send event.
class _DispatchDetailContent extends StatelessWidget {
  const _DispatchDetailContent({required this.row});
  final Map row;
  String _text(Object? value, [String fallback = 'Not available']) =>
      value == null || value.toString().trim().isEmpty
      ? fallback
      : value.toString();
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final typography = Theme.of(context).textTheme;
    final raw = _text(row['status'], 'unknown');
    final status = switch (raw.toLowerCase()) {
      'sent' => 'Sent',
      'delivered' => 'Delivered',
      'failed' => 'Failed',
      'queued' => 'Queued',
      'pending' => 'Pending',
      'sending' => 'Sending',
      'unknown' => 'Status unavailable',
      _ => raw,
    };
    final statusColor = raw == 'failed' ? cs.error : cs.primary;
    final stamp = row['sent_at'] ?? row['created_at'];
    final parsed = DateTime.tryParse(_text(stamp, ''));
    final time = parsed == null
        ? _text(stamp)
        : DateFormat('d MMM yyyy, h:mm a').format(parsed.toLocal());
    final error = row['error_message'] ?? row['error'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EduFlowCard(
          color: cs.primaryContainer.withValues(alpha: .38),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EduFlowIcon(
                raw == 'failed'
                    ? Icons.error_outline
                    : raw == 'sent' || raw == 'delivered'
                    ? Icons.check_circle_outline
                    : Icons.schedule_rounded,
                color: statusColor,
                size: 27,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Delivery status',
                      style: typography.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      status,
                      style: typography.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      time,
                      style: typography.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  EduFlowIcon(
                    Icons.person_outline,
                    size: 21,
                    color: cs.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Recipient',
                      style: typography.labelLarge?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              SelectableText(
                _text(row['recipient_target']),
                style: typography.bodyLarge,
              ),
              const SizedBox(height: 18),
              Divider(height: 1, color: cs.outlineVariant),
              const SizedBox(height: 18),
              Text(
                'Message preview',
                style: typography.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: .60),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SelectableText(
                  _text(row['message_preview'], 'No message preview available'),
                  style: typography.bodyLarge,
                ),
              ),
            ],
          ),
        ),
        if (error != null && error.toString().trim().isNotEmpty) ...[
          const SizedBox(height: 14),
          EduFlowCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Delivery error',
                  style: typography.titleSmall?.copyWith(color: cs.error),
                ),
                const SizedBox(height: 8),
                SelectableText(error.toString()),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
