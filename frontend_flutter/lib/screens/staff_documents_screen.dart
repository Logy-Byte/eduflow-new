import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';

/// Staff documents and contracts: what is on file for each person, and what lapses.
class StaffDocumentsScreen extends StatefulWidget {
  const StaffDocumentsScreen({super.key});

  @override
  State<StaffDocumentsScreen> createState() => _StaffDocumentsScreenState();
}

class _StaffDocumentsScreenState extends State<StaffDocumentsScreen> {
  static const _kinds = {
    'contract': 'Contract',
    'degree': 'Degree certificate',
    'bed': 'B.Ed certificate',
    'identity': 'Identity proof',
    'police_verification': 'Police verification',
    'medical': 'Medical certificate',
    'experience': 'Experience letter',
    'other': 'Other',
  };

  bool _isLoading = true;
  bool _busy = false;
  bool _onlyExpiring = false;
  List<Map<String, dynamic>> _documents = [];
  List<Map<String, dynamic>> _staff = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/staff-documents', queryParams: {
          if (_onlyExpiring) 'expiring_days': 60,
        }),
        ApiService().get('/users'),
      ]);
      if (!mounted) return;
      setState(() {
        _documents = (results[0] is List ? results[0] as List : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _staff = (results[1] is List ? results[1] as List : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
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

  Future<void> _add() async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _DocumentDialog(staff: _staff, kinds: _kinds),
    );
    if (values == null) return;
    setState(() => _busy = true);
    try {
      await ApiService().post('/staff-documents', values);
      _toast('Document recorded');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload(Map<String, dynamic> document) async {
    try {
      final picked = await FilePicker.platform.pickFiles(withData: true);
      final file = picked?.files.single;
      if (file == null || file.bytes == null) return;
      await ApiService().postMultipart(
        '/staff-documents/${document['id']}/file',
        filename: file.name,
        bytes: file.bytes!,
      );
      _toast('File attached');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _remove(Map<String, dynamic> document) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove this document?'),
        content: Text(
            '${document['title'] ?? 'Document'} for ${document['staff_name'] ?? 'this person'} comes off file. The file itself, if one was attached, is removed with it.'),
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
    try {
      await ApiService().delete('/staff-documents/${document['id']}');
      _toast('Document removed');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  static String _day(dynamic value) {
    if (value == null) return '';
    return value.toString().split('T').first;
  }

  static Color _statusColour(String status) {
    switch (status) {
      case 'expired':
        return Colors.red;
      case 'expiring':
        return Colors.orange;
      case 'valid':
        return Colors.green;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('settings.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Staff documents',
      subtitle:
          'Contracts, certificates and checks, with the ones about to lapse',
      icon: Icons.folder_shared_outlined,
      onReload: _load,
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: _busy ? null : _add,
              icon: const Icon(Icons.add),
              label: const Text('Add a document'),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      FilterChip(
                        label: const Text('All documents',
                            style: TextStyle(fontSize: 12)),
                        selected: !_onlyExpiring,
                        onSelected: (_) {
                          setState(() => _onlyExpiring = false);
                          _load();
                        },
                      ),
                      FilterChip(
                        label: const Text('Expiring in 60 days',
                            style: TextStyle(fontSize: 12)),
                        selected: _onlyExpiring,
                        onSelected: (_) {
                          setState(() => _onlyExpiring = true);
                          _load();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _documents.isEmpty
                        ? Center(
                            child: Text(
                              _onlyExpiring
                                  ? 'Nothing on file lapses in the next 60 days.'
                                  : 'No staff documents on file yet. A contract, a degree certificate, an identity proof and a police verification are what an inspection asks for; the expiry date is what makes the reminder work.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 13,
                                  color:
                                      isDark ? Colors.white60 : Colors.black54),
                            ),
                          )
                        : ListView.separated(
                            itemCount: _documents.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) {
                              final document = _documents[i];
                              final status =
                                  document['status']?.toString() ?? '';
                              final colour = _statusColour(status);
                              final days = document['days_to_expiry'];
                              return Card(
                                child: ListTile(
                                  leading: Icon(Icons.description_outlined,
                                      color: colour),
                                  title: Text(
                                    '${document['staff_name'] ?? 'Staff'} · ${document['title'] ?? ''}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                  subtitle: Text([
                                    _kinds[document['kind']] ??
                                        document['kind']?.toString() ??
                                        '',
                                    if (document['issued_on'] != null)
                                      'issued ${_day(document['issued_on'])}',
                                    if (document['expires_on'] != null)
                                      'expires ${_day(document['expires_on'])}'
                                    else
                                      'no expiry',
                                    if (days is int)
                                      days < 0
                                          ? 'expired ${-days} day(s) ago'
                                          : '$days day(s) left',
                                    if (document['file_name'] != null)
                                      'file: ${document['file_name']}',
                                  ].join(' · ')),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (status == 'expiring' ||
                                          status == 'expired')
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 6),
                                          child: Icon(
                                              Icons.warning_amber_rounded,
                                              color: colour,
                                              size: 18),
                                        ),
                                      if (canManage)
                                        IconButton(
                                          tooltip: 'Attach a file',
                                          icon: const Icon(
                                              Icons.attach_file_rounded),
                                          onPressed: () => _upload(document),
                                        ),
                                      if (canManage)
                                        IconButton(
                                          tooltip: 'Remove',
                                          icon:
                                              const Icon(Icons.delete_outline),
                                          onPressed: () => _remove(document),
                                        ),
                                    ],
                                  ),
                                ),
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

class _DocumentDialog extends StatefulWidget {
  const _DocumentDialog({required this.staff, required this.kinds});

  final List<Map<String, dynamic>> staff;
  final Map<String, String> kinds;

  @override
  State<_DocumentDialog> createState() => _DocumentDialogState();
}

class _DocumentDialogState extends State<_DocumentDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _notes = TextEditingController();
  int? _userId;
  String _kind = 'contract';
  DateTime? _issued;
  DateTime? _expires;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime? initial) async {
    return showDatePicker(
      context: context,
      initialDate: initial ?? DateTime.now(),
      firstDate: DateTime(1990),
      lastDate: DateTime(2100),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add a staff document'),
      content: SizedBox(
        width: 500,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: _userId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Who it is for'),
                  items: widget.staff.map((person) {
                    return DropdownMenuItem<int>(
                      value: person['id'] as int,
                      child: Text(person['full_name']?.toString() ?? 'Staff',
                          overflow: TextOverflow.ellipsis),
                    );
                  }).toList(),
                  onChanged: (v) => setState(() => _userId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _kind,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Kind'),
                  items: widget.kinds.entries
                      .map((entry) => DropdownMenuItem<String>(
                          value: entry.key, child: Text(entry.value)))
                      .toList(),
                  onChanged: (v) => setState(() => _kind = v ?? 'contract'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(
                      labelText: 'Title',
                      hintText: 'e.g. Appointment letter 2026'),
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Give the document a title'
                      : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await _pick(_issued);
                          if (picked != null) setState(() => _issued = picked);
                        },
                        icon:
                            const Icon(Icons.event_available_rounded, size: 16),
                        label: Text(_issued == null
                            ? 'Issued on'
                            : _issued!.toIso8601String().split('T').first),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await _pick(_expires);
                          if (picked != null) setState(() => _expires = picked);
                        },
                        icon: const Icon(Icons.event_busy_rounded, size: 16),
                        label: Text(_expires == null
                            ? 'Expires on'
                            : _expires!.toIso8601String().split('T').first),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Leave the expiry blank for a document that does not lapse, such as a degree certificate.',
                  style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white54
                          : Colors.black45),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _notes,
                  maxLines: 2,
                  decoration:
                      const InputDecoration(labelText: 'Notes (optional)'),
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
            if (!_formKey.currentState!.validate()) return;
            if (_userId == null) {
              EduFlowToast.show(context, 'Choose who the document is for');
              return;
            }
            Navigator.pop(context, {
              'user_id': _userId,
              'kind': _kind,
              'title': _title.text.trim(),
              if (_issued != null)
                'issued_on': _issued!.toIso8601String().split('T').first,
              if (_expires != null)
                'expires_on': _expires!.toIso8601String().split('T').first,
              if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
            });
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
