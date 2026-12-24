import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/app_shell.dart';
import '../widgets/eduflow_paginator.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

class CommunicationsScreen extends StatefulWidget {
  const CommunicationsScreen({super.key});

  @override
  State<CommunicationsScreen> createState() => _CommunicationsScreenState();
}

class _CommunicationsScreenState extends State<CommunicationsScreen> {
  int _tab = 0; // 0: Compose, 1: Delivery Logs, 2: Campaigns & DND
  bool _loading = true;
  bool _sending = false;

  String _channel = 'email'; // email, sms, call, whatsapp
  String _category = 'general';
  String _audience =
      'parents'; // manual, all, students, parents, teachers, support_staff
  String _callMode =
      'one_way_tts'; // one_way_tts, one_way_audio, interactive_ai
  String _logFilterChannel = 'all';
  String _logQuery = '';
  int? _classId;
  int _logPage = 0, _logPageSize = 10;
  int _campaignPage = 0, _campaignPageSize = 10;
  int _dndPage = 0, _dndPageSize = 10;

  Map<String, dynamic> _categoriesMap = {};
  List<dynamic> _presets = [];
  List<dynamic> _classes = [];
  List<dynamic> _logs = [];
  List<dynamic> _campaigns = [];
  List<dynamic> _dueCampaigns = [];
  List<dynamic> _optOuts = [];

  final _dndCtrl = TextEditingController();
  final _logSearchCtrl = TextEditingController();
  final _recipientsCtrl = TextEditingController();
  final _subjectCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  final _audioUrlCtrl = TextEditingController();
  final _consentCtrl = TextEditingController(text: 'Institution portal opt-in');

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

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _dndCtrl.dispose();
    _logSearchCtrl.dispose();
    _recipientsCtrl.dispose();
    _subjectCtrl.dispose();
    _messageCtrl.dispose();
    _audioUrlCtrl.dispose();
    _consentCtrl.dispose();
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
    final now = DateTime.now();
    final existing = c['send_at'] == null
        ? null
        : DateTime.tryParse(c['send_at'].toString());
    final day = await showDatePicker(
      context: context,
      initialDate: existing ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
      helpText: 'Send this campaign on',
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
          existing ?? DateTime(now.year, now.month, now.day, 9)),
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
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    try {
      await ApiService().put('/communications/campaigns/${c['id']}/schedule',
          {'send_at': at.toIso8601String(), 'repeat': chosen});
      if (!mounted) return;
      EduFlowToast.showSuccess(context,
          'Scheduled for ${_shortWhen(at.toIso8601String())}${chosen == 'none' ? '' : ' · $chosen'}');
      _loadData();
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    }
  }

  Future<void> _sendDueNow() async {
    final count = _dueCampaigns.length;
    if (count == 0) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Send $count due campaign(s) now?'),
        content: const Text(
            'Each one goes out on its own channel to its audience, and a repeating campaign moves to its next date. This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Send now')),
        ],
      ),
    );
    if (go != true || !mounted) return;
    try {
      final res =
          await ApiService().post('/communications/campaigns/dispatch-due', {});
      if (!mounted) return;
      final sent = res is Map ? res['dispatched'] : null;
      EduFlowToast.showSuccess(context, 'Dispatched ${sent ?? 0} campaign(s).');
      _loadData();
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    }
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final results = await Future.wait<dynamic>([
      ApiService().get('/communications/categories').catchError((_) => null),
      ApiService().get('/classes').catchError((_) => const []),
      ApiService().get('/communications/logs').catchError((_) => const []),
      ApiService().get('/communications/campaigns').catchError((_) => const []),
      ApiService().get('/communications/opt-out').catchError((_) => const []),
      ApiService().get('/communications/campaigns/due').catchError((_) => const []),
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
      _classes = results[1] is List ? results[1] as List : [];
      _logs = results[2] is List ? results[2] as List : [];
      _campaigns = results[3] is List ? results[3] as List : [];
      _optOuts = results[4] is List ? results[4] as List : [];
      _dueCampaigns = results[5] is List ? results[5] as List : [];
      _loading = false;
    });
  }

  Future<void> _dispatch() async {
    final manualList = _recipientsCtrl.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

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
      _recipientsCtrl.clear();
      _messageCtrl.clear();
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      EduFlowToast.showError(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canSend = auth.hasPermission('communications.send');

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      appBar: AppBar(
        leading: EduFlowBackButton.maybe(context),
        title: const Text(
          'Communications',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh logs',
            icon: const EduFlowIcon(Icons.refresh_rounded),
            onPressed: _loadData,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: SingleChildScrollView(
          key: PageStorageKey('communications-tab-$_tab'),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
              16, 12, 16, AppShell.floatingBarPadding(context, 24)),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_loading) const LinearProgressIndicator(minHeight: 2),
                  Row(children: [
                    Expanded(
                      child: Text('Communications hub',
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    EduFlowIcon(Icons.forum_outlined,
                        color: Theme.of(context).colorScheme.primary),
                  ]),
                  const SizedBox(height: 14),
                  EduFlowFilterTabs<int>(
                    items: const [0, 1, 2],
                    selectedItem: _tab,
                    labelBuilder: (i) {
                      if (i == 0) return 'Dispatch';
                      if (i == 1) return 'Delivery Logs';
                      return 'Campaigns';
                    },
                    onSelected: (i) {
                      FocusScope.of(context).unfocus();
                      setState(() => _tab = i);
                    },
                  ),
                  const SizedBox(height: 16),
                  if (_tab == 0)
                    _buildComposeCard(canSend, isDark)
                  else if (_tab == 1)
                    _buildLogsList(isDark)
                  else
                    _buildCampaignsAndDnd(canSend, isDark),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(String title, IconData icon, List<Widget> children) {
    return EduFlowCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          EduFlowIcon(icon,
              size: 20, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
              child: Text(title,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 14),
        ...children,
      ]),
    );
  }

  List<dynamic> _pageRows(List<dynamic> rows, int page, int size) {
    final clamped = page.clamp(0, rows.isEmpty ? 0 : (rows.length - 1) ~/ size);
    return rows.skip(clamped * size).take(size).toList();
  }

  Widget _pagination(int total, int page, int size, ValueChanged<int> onPage,
          ValueChanged<int> onSize) =>
      Align(
          alignment: Alignment.centerRight,
          child: EduFlowPaginator(
            totalItems: total,
            page: page,
            pageSize: size,
            onPageChanged: onPage,
            onPageSizeChanged: onSize,
          ));

  Widget _buildComposeCard(bool canSend, bool isDark) {
    final categoryEntries = _categoriesMap.isNotEmpty
        ? _categoriesMap.entries
            .map((e) => MapEntry(
                e.key, (e.value is Map ? e.value['label'] : e.key).toString()))
            .toList()
        : _fallbackCategories.entries.toList();

    final channelCard = _section(
        'Send Categorized Email, SMS, Voice Call or WhatsApp',
        Icons.send_rounded, [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final channel in const ['email', 'sms', 'call', 'whatsapp'])
          ChoiceChip(
            label: Text(const {
              'email': 'Email',
              'sms': 'SMS',
              'call': 'Voice call',
              'whatsapp': 'WhatsApp'
            }[channel]!),
            avatar: EduFlowIcon(
                const {
                  'email': Icons.email_outlined,
                  'sms': Icons.message_outlined,
                  'call': Icons.phone_outlined,
                  'whatsapp': Icons.chat_bubble_outline_rounded
                }[channel]!,
                size: 18),
            selected: _channel == channel,
            onSelected: (_) => setState(() => _channel = channel),
          ),
      ]),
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
              label: Text('${p['label'] ?? p['key']}',
                  style: const TextStyle(fontSize: 12)),
              onPressed: () {
                setState(() {
                  if (p['category'] != null) {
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
      DropdownButtonFormField<String>(
        value: categoryEntries.any((e) => e.key == _category)
            ? _category
            : categoryEntries.first.key,
        isExpanded: true,
        decoration: const InputDecoration(
            labelText: 'Communication Category',
            prefixIcon: EduFlowIcon(Icons.category_outlined, size: 20)),
        items: categoryEntries
            .map((e) => DropdownMenuItem(
                value: e.key,
                child: Text(e.value,
                    maxLines: 2, overflow: TextOverflow.ellipsis)))
            .toList(),
        onChanged: (v) => setState(() => _category = v ?? 'general'),
      ),
    ]);
    final recipientsCard =
        _section('Recipients', Icons.people_outline_rounded, [
      DropdownButtonFormField<String>(
        value: _audience,
        isExpanded: true,
        decoration: const InputDecoration(
            labelText: 'Target Audience',
            prefixIcon: EduFlowIcon(Icons.people_outline_rounded, size: 20)),
        items: const [
          DropdownMenuItem(value: 'parents', child: Text('All Parents')),
          DropdownMenuItem(value: 'students', child: Text('All Students')),
          DropdownMenuItem(value: 'teachers', child: Text('Teaching Staff')),
          DropdownMenuItem(
              value: 'support_staff', child: Text('Support Staff')),
          DropdownMenuItem(value: 'all', child: Text('Entire Institution')),
          DropdownMenuItem(
              value: 'manual', child: Text('Manual Recipients Only')),
        ],
        onChanged: (v) => setState(() => _audience = v ?? 'parents'),
      ),
      if (_classes.isNotEmpty) ...[
        const SizedBox(height: 14),
        EduFlowSearchSelect<int?>(
          value: _classId,
          isExpanded: true,
          decoration: const InputDecoration(
              labelText: 'Optional Class Filter',
              prefixIcon: EduFlowIcon(Icons.school_outlined, size: 20)),
          items: [
            const DropdownMenuItem<int?>(
                value: null, child: Text('All Classes')),
            ..._classes.map((c) => DropdownMenuItem<int?>(
                  value: HierarchyAdapter.asInt(c['id']),
                  child: Text('${c['name']} - ${c['section']}'),
                )),
          ],
          onChanged: (v) => setState(() => _classId = v),
        ),
      ],
      const SizedBox(height: 14),
      TextField(
        controller: _recipientsCtrl,
        keyboardType: _channel == 'email'
            ? TextInputType.emailAddress
            : TextInputType.text,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: _channel == 'email'
              ? 'Additional emails'
              : 'Additional phone numbers',
          helperText: 'Separate multiple recipients with commas',
          helperMaxLines: 2,
          prefixIcon: EduFlowIcon(
              _channel == 'email' ? Icons.email_outlined : Icons.phone_outlined,
              size: 20),
        ),
      ),
    ]);
    final messageCard = _section('Message', Icons.edit_note_rounded, [
      if (_channel == 'email') ...[
        TextField(
          controller: _subjectCtrl,
          decoration: const InputDecoration(
              labelText: 'Email Subject / Title',
              prefixIcon: EduFlowIcon(Icons.edit_outlined, size: 20)),
        ),
      ],
      const SizedBox(height: 14),
      TextField(
        controller: _messageCtrl,
        maxLines: 3,
        decoration: const InputDecoration(
            labelText: 'Message Content', alignLabelWithHint: true),
      ),
      if (_channel == 'call') ...[
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          value: _callMode,
          itemHeight: null,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Voice Call Mode',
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
          TextField(
            controller: _audioUrlCtrl,
            decoration: const InputDecoration(
              labelText: 'Audio URL (.mp3 / .wav)',
              hintText: 'https://cdn.example.com/holiday-announcement.mp3',
              prefixIcon: EduFlowIcon(Icons.audiotrack_rounded, size: 20),
            ),
          ),
        ],
        const SizedBox(height: 14),
        TextField(
          controller: _consentCtrl,
          decoration:
              const InputDecoration(labelText: 'Voice Call Consent Basis'),
        ),
      ],
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: (!canSend || _sending) ? null : _dispatch,
        icon: const EduFlowIcon(Icons.send_rounded, size: 17),
        label: Text(
            _sending ? 'Dispatching...' : 'Send via ${_channel.toUpperCase()}'),
      ),
    ]);
    return LayoutBuilder(builder: (context, bounds) {
      final delivery = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [channelCard, const SizedBox(height: 14), recipientsCard]);
      if (bounds.maxWidth >= 740) {
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: delivery),
          const SizedBox(width: 14),
          Expanded(child: messageCard),
        ]);
      }
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [delivery, const SizedBox(height: 14), messageCard]);
    });
  }

  Widget _buildLogsList(bool isDark) {
    final channelRows = _logFilterChannel == 'all'
        ? _logs
        : _logs
            .where((r) =>
                (r['channel'] ?? '').toString().toLowerCase() ==
                _logFilterChannel)
            .toList();
    final q = _logQuery.trim().toLowerCase();
    final filtered = channelRows
        .where((r) =>
            q.isEmpty ||
            [
              r['category'],
              r['recipient_target'],
              r['message_preview'],
              r['status']
            ].any((v) => v?.toString().toLowerCase().contains(q) == true))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RoundedExpandableSearch(
            key: const ValueKey('communications-log-search'),
            initiallyExpanded: true,
            controller: _logSearchCtrl,
            hintText: 'Search message logs',
            tooltip: 'Search message logs',
            onChanged: (q) => setState(() {
                  _logQuery = q;
                  _logPage = 0;
                })),
        const SizedBox(height: 8),
        EduFlowFilterMenu<String>(
          items: const ['all', 'call', 'sms', 'whatsapp', 'email'],
          selectedItem: _logFilterChannel,
          labelBuilder: (c) => c == 'all' ? 'All Channels' : c.toUpperCase(),
          onSelected: (c) => setState(() {
            _logFilterChannel = c;
            _logPage = 0;
          }),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          EduFlowCard(
            child: Text(q.isEmpty
                ? 'No Email, SMS, Voice Call, or WhatsApp dispatches logged yet.'
                : 'No matching dispatches.'),
          )
        else
          ..._pageRows(filtered, _logPage, _logPageSize).map((row) {
            final ok = row['status'] == 'sent' || row['status'] == 'queued';
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                onTap: () => showReadOnlyRecord(context,
                    heading: 'Dispatch details',
                    title:
                        '${row['channel'] ?? 'Dispatch'} · ${row['category'] ?? ''}',
                    icon: Icons.message_outlined,
                    fields: {
                      'Recipient': row['recipient_target'],
                      'Status': row['status'],
                      'Message preview': row['message_preview']
                    }),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${(row['channel'] ?? '').toString().toUpperCase()} · ${row['category']} → ${row['recipient_target']}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: TierPalette.textPrimary(isDark),
                            ),
                          ),
                        ),
                        ok
                            ? EduFlowStatusBadge.active(
                                label: '${row['status']}'.toUpperCase(),
                                showArrow: false)
                            : EduFlowStatusBadge.pending(
                                label: '${row['status']}'.toUpperCase(),
                                showArrow: false),
                      ],
                    ),
                    if ((row['message_preview'] ?? '')
                        .toString()
                        .isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${row['message_preview']}',
                        style: TextStyle(
                            fontSize: 12,
                            color: TierPalette.textSecondary(isDark)),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
        if (filtered.length > 10)
          _pagination(
              filtered.length,
              _logPage,
              _logPageSize,
              (page) => setState(() => _logPage = page),
              (size) => setState(() {
                    _logPageSize = size;
                    _logPage = 0;
                  })),
      ],
    );
  }

  Widget _buildCampaignsAndDnd(bool canSend, bool isDark) {
    final dndCtrl = _dndCtrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Automated Calling & Broadcast Campaigns',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  if (canSend) ...[
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: () async {
                        await ApiService().post('/communications/campaigns', {
                          'name':
                              'Daily ${_category.toUpperCase()} (${_channel.toUpperCase()})',
                          'channel': _channel,
                          'category': _category,
                          'audience':
                              _audience == 'manual' ? 'parents' : _audience,
                          if (_classId != null) 'class_id': _classId,
                          'call_mode': _callMode,
                          if (_audioUrlCtrl.text.trim().isNotEmpty)
                            'audio_url': _audioUrlCtrl.text.trim(),
                          if (_messageCtrl.text.trim().isNotEmpty)
                            'message_text': _messageCtrl.text.trim(),
                        });
                        if (mounted) {
                          EduFlowToast.showSuccess(
                              context, 'Campaign created.');
                          _loadData();
                        }
                      },
                      icon: const EduFlowIcon(Icons.add_rounded, size: 16),
                      label: const Text('Save Current as Campaign'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              if (_dueCampaigns.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      const Icon(Icons.schedule_send_rounded,
                          size: 18, color: Color(0xFFF59E0B)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${_dueCampaigns.length} campaign(s) are due now.',
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (canSend)
                        FilledButton(
                          onPressed: _sendDueNow,
                          child: const Text('Send due now'),
                        ),
                    ],
                  ),
                ),
              if (_campaigns.isEmpty)
                const Text('No campaigns saved yet.')
              else
                ..._pageRows(_campaigns, _campaignPage, _campaignPageSize)
                    .whereType<Map>()
                    .map((c) {
                  final st = '${c['status'] ?? 'active'}';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${c['name']}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              Text(
                                '${c['channel']} · ${c['calling_hours_start']}-${c['calling_hours_end']} · Retries: ${c['max_retries']} · Status: ${st.toUpperCase()}',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: TierPalette.textSecondary(isDark)),
                              ),
                              Text(
                                _scheduleLine(c),
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _isDue(c)
                                        ? const Color(0xFFF59E0B)
                                        : TierPalette.textSecondary(isDark)),
                              ),
                            ],
                          ),
                        ),
                        if (canSend)
                          Wrap(
                            spacing: 4,
                            children: [
                              TextButton(
                                onPressed: () => _scheduleCampaign(c),
                                child: Text(c['send_at'] == null
                                    ? 'Schedule'
                                    : 'Reschedule'),
                              ),
                              if (c['send_at'] != null)
                                TextButton(
                                  onPressed: () async {
                                    await ApiService().put(
                                        '/communications/campaigns/${c['id']}/schedule',
                                        {'send_at': null});
                                    if (!mounted) return;
                                    EduFlowToast.showSuccess(
                                        context, 'Schedule cleared.');
                                    _loadData();
                                  },
                                  child: const Text('Unschedule'),
                                ),
                              if (st == 'active')
                                TextButton(
                                  onPressed: () async {
                                    await ApiService().post(
                                        '/communications/campaigns/${c['id']}/status',
                                        {'status': 'paused'});
                                    _loadData();
                                  },
                                  child: const Text('Pause'),
                                )
                              else if (st == 'paused')
                                TextButton(
                                  onPressed: () async {
                                    await ApiService().post(
                                        '/communications/campaigns/${c['id']}/status',
                                        {'status': 'active'});
                                    _loadData();
                                  },
                                  child: const Text('Resume'),
                                ),
                            ],
                          ),
                      ],
                    ),
                  );
                }),
              if (_campaigns.length > 10)
                _pagination(
                    _campaigns.length,
                    _campaignPage,
                    _campaignPageSize,
                    (page) => setState(() => _campaignPage = page),
                    (size) => setState(() {
                          _campaignPageSize = size;
                          _campaignPage = 0;
                        })),
            ],
          ),
        ),
        const SizedBox(height: 14),
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Do-Not-Call / Opt-Out Registry (DND)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 8),
              if (canSend)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: dndCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Phone or Email to Opt-Out',
                        hintText: '+919876543210',
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: () async {
                        if (dndCtrl.text.trim().isEmpty) return;
                        await ApiService().post('/communications/opt-out', {
                          'target': dndCtrl.text.trim(),
                          'channel': 'all',
                        });
                        dndCtrl.clear();
                        _loadData();
                      },
                      child: const Text('Add DND'),
                    ),
                  ],
                ),
              const SizedBox(height: 10),
              if (_optOuts.isEmpty)
                const Text('No opted-out contacts.')
              else
                ..._pageRows(_optOuts, _dndPage, _dndPageSize)
                    .whereType<Map>()
                    .map((o) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${o['target']} (${o['channel']})'),
                          subtitle: Text('${o['reason'] ?? ''}'),
                          trailing: canSend
                              ? IconButton(
                                  icon: const EduFlowIcon(Icons.delete_outline,
                                      color: Colors.red),
                                  onPressed: () async {
                                    await ApiService().delete(
                                        '/communications/opt-out/${o['id']}');
                                    _loadData();
                                  },
                                )
                              : null,
                        )),
              if (_optOuts.length > 10)
                _pagination(
                    _optOuts.length,
                    _dndPage,
                    _dndPageSize,
                    (page) => setState(() => _dndPage = page),
                    (size) => setState(() {
                          _dndPageSize = size;
                          _dndPage = 0;
                        })),
            ],
          ),
        ),
      ],
    );
  }
}
