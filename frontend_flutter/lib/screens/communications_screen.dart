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
  int _tab = 0; // 0: Compose, 1: Delivery Logs
  bool _loading = true;
  bool _sending = false;

  String _channel = 'email'; // email, sms, call, whatsapp
  String _category = 'general';
  String _audience = 'parents'; // manual, all, students, parents, teachers, support_staff
  String _callMode = 'one_way_tts'; // one_way_tts, one_way_audio, interactive_ai
  int? _classId;

  Map<String, dynamic> _categoriesMap = {};
  List<dynamic> _presets = [];
  List<dynamic> _classes = [];
  List<dynamic> _logs = [];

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
      final count = res is Map ? (res['total'] ?? 0) : 0;
      if (!mounted) return;
      setState(() => _sending = false);
      EduFlowToast.showSuccess(
        context,
        'Dispatched $_channel ($_category) to $count recipient(s).',
      );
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
              items: const [0, 1],
              selectedItem: _tab,
              labelBuilder: (i) => i == 0 ? 'Multi-Channel Dispatch' : 'Delivery Logs (${_logs.length})',
              onSelected: (i) => setState(() => _tab = i),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: _tab == 0
                  ? _buildComposeCard(canSend, isDark)
                  : _buildLogsList(isDark),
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
    if (_logs.isEmpty) {
      return const EduFlowCard(
        child: Text('No Email, SMS, Voice Call, or WhatsApp dispatches logged yet.'),
      );
    }
    return Column(
      children: _logs.map((row) {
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
      }).toList(),
    );
  }
}
