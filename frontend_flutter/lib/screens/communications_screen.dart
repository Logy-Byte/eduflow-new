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
  String _audience = 'parents'; // manual, all, students, parents, teachers, support_staff
  String _callMode = 'one_way_tts'; // one_way_tts, one_way_audio, interactive_ai
  String _logFilterChannel = 'all';
  int? _classId;

  Map<String, dynamic> _categoriesMap = {};
  List<dynamic> _presets = [];
  List<dynamic> _classes = [];
  List<dynamic> _logs = [];
  List<dynamic> _campaigns = [];
  List<dynamic> _optOuts = [];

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
    _recipientsCtrl.dispose();
    _subjectCtrl.dispose();
    _messageCtrl.dispose();
    _audioUrlCtrl.dispose();
    _consentCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final results = await Future.wait<dynamic>([
      ApiService().get('/communications/categories').catchError((_) => null),
      ApiService().get('/classes').catchError((_) => const []),
      ApiService().get('/communications/logs').catchError((_) => const []),
      ApiService().get('/communications/campaigns').catchError((_) => const []),
      ApiService().get('/communications/opt-out').catchError((_) => const []),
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
        title: const Text(
          'Communications Hub (Email, SMS & Calls)',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh logs',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadData,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: EduFlowFilterTabs<int>(
              items: const [0, 1, 2],
              selectedItem: _tab,
              labelBuilder: (i) {
                if (i == 0) return 'Multi-Channel Dispatch';
                if (i == 1) return 'Delivery Logs (${_logs.length})';
                return 'Campaigns & DND (${_campaigns.length})';
              },
              onSelected: (i) => setState(() => _tab = i),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: _tab == 0
                  ? _buildComposeCard(canSend, isDark)
                  : (_tab == 1
                      ? _buildLogsList(isDark)
                      : _buildCampaignsAndDnd(canSend, isDark)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComposeCard(bool canSend, bool isDark) {
    final categoryEntries = _categoriesMap.isNotEmpty
        ? _categoriesMap.entries
            .map((e) => MapEntry(
                e.key, (e.value is Map ? e.value['label'] : e.key).toString()))
            .toList()
        : _fallbackCategories.entries.toList();

    return EduFlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Send Categorized Email, SMS, Voice Call or WhatsApp',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15.5,
              color: TierPalette.textPrimary(isDark),
            ),
          ),
          const SizedBox(height: 12),
          EduFlowFilterTabs<String>(
            items: const ['email', 'sms', 'call', 'whatsapp'],
            selectedItem: _channel,
            labelBuilder: (c) {
              switch (c) {
                case 'sms':
                  return 'SMS';
                case 'call':
                  return 'Voice Call';
                case 'whatsapp':
                  return 'WhatsApp';
                case 'email':
                default:
                  return 'Categorized Email';
              }
            },
            onSelected: (c) => setState(() => _channel = c),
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
            decoration: const InputDecoration(labelText: 'Communication Category'),
            items: categoryEntries
                .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
            onChanged: (v) => setState(() => _category = v ?? 'general'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _audience,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Target Audience'),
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
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              value: _classId,
              isExpanded: true,
              decoration:
                  const InputDecoration(labelText: 'Optional Class Filter'),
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
          const SizedBox(height: 12),
          TextField(
            controller: _recipientsCtrl,
            decoration: InputDecoration(
              labelText: _channel == 'email'
                  ? 'Additional Emails (comma-separated)'
                  : 'Additional Phone Numbers (comma-separated)',
            ),
          ),
          if (_channel == 'email') ...[
            const SizedBox(height: 12),
            TextField(
              controller: _subjectCtrl,
              decoration: const InputDecoration(labelText: 'Email Subject / Title'),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _messageCtrl,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Message Content'),
          ),
          if (_channel == 'call') ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _callMode,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Voice Call Mode',
                prefixIcon: Icon(Icons.phone_in_talk_outlined, size: 20),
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
              const SizedBox(height: 12),
              TextField(
                controller: _audioUrlCtrl,
                decoration: const InputDecoration(
                  labelText: 'Audio Recording URL (.mp3 / .wav)',
                  hintText: 'https://cdn.example.com/holiday-announcement.mp3',
                  prefixIcon: Icon(Icons.audiotrack_rounded, size: 20),
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _consentCtrl,
              decoration:
                  const InputDecoration(labelText: 'Voice Call Consent Basis'),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: (!canSend || _sending) ? null : _dispatch,
            icon: const Icon(Icons.send_rounded, size: 17),
            label: Text(_sending
                ? 'Dispatching...'
                : 'Send via ${_channel.toUpperCase()}'),
          ),
        ],
      ),
    );
  }

  Widget _buildLogsList(bool isDark) {
    final filtered = _logFilterChannel == 'all'
        ? _logs
        : _logs
            .where((r) =>
                (r['channel'] ?? '').toString().toLowerCase() ==
                _logFilterChannel)
            .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EduFlowFilterTabs<String>(
          items: const ['all', 'call', 'sms', 'whatsapp', 'email'],
          selectedItem: _logFilterChannel,
          labelBuilder: (c) => c == 'all' ? 'All Channels' : c.toUpperCase(),
          onSelected: (c) => setState(() => _logFilterChannel = c),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          const EduFlowCard(
            child: Text('No Email, SMS, Voice Call, or WhatsApp dispatches logged yet.'),
          )
        else
          ...filtered.map((row) {
        final ok = row['status'] == 'sent' || row['status'] == 'queued';
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: EduFlowCard(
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
                if ((row['message_preview'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    '${row['message_preview']}',
                    style: TextStyle(
                        fontSize: 12, color: TierPalette.textSecondary(isDark)),
                  ),
                ],
              ],
            ),
          ),
        );
      }),
      ],
    );
  }

  Widget _buildCampaignsAndDnd(bool canSend, bool isDark) {
    final dndCtrl = TextEditingController();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Automated Calling & Broadcast Campaigns',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  if (canSend)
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
                          EduFlowToast.showSuccess(context, 'Campaign created.');
                          _loadData();
                        }
                      },
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Save Current as Campaign'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (_campaigns.isEmpty)
                const Text('No campaigns saved yet.')
              else
                ..._campaigns.whereType<Map>().map((c) {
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
                            ],
                          ),
                        ),
                        if (canSend)
                          Wrap(
                            spacing: 4,
                            children: [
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
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: dndCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Phone or Email to Opt-Out',
                          hintText: '+919876543210',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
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
                ..._optOuts.whereType<Map>().map((o) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${o['target']} (${o['channel']})'),
                      subtitle: Text('${o['reason'] ?? ''}'),
                      trailing: canSend
                          ? IconButton(
                              icon: const Icon(Icons.delete_outline,
                                  color: Colors.red),
                              onPressed: () async {
                                await ApiService()
                                    .delete('/communications/opt-out/${o['id']}');
                                _loadData();
                              },
                            )
                          : null,
                    )),
            ],
          ),
        ),
      ],
    );
  }
}
