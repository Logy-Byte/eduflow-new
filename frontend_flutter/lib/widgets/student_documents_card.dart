import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/eduflow_toast.dart';

/// One student's admission documents: pending, received, verified or rejected.
/// Admission never waits on these; this is the follow-up.
class StudentDocumentsCard extends StatefulWidget {
  const StudentDocumentsCard({super.key, required this.studentId});

  final int studentId;

  @override
  State<StudentDocumentsCard> createState() => _StudentDocumentsCardState();
}

class _StudentDocumentsCardState extends State<StudentDocumentsCard> {
  bool _loading = true;
  String? _error;
  List<dynamic> _documents = [];
  int _pending = 0;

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
      final res = await ApiService().get('/admissions/documents/${widget.studentId}');
      if (!mounted) return;
      final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
      setState(() {
        _documents = (map['documents'] as List?) ?? const [];
        _pending = (map['pending'] as num?)?.toInt() ?? 0;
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

  Future<void> _upload(Map<String, dynamic> doc) async {
    try {
      final picked = await FilePicker.platform.pickFiles(withData: true);
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.first;
      if (file.bytes == null) {
        if (!mounted) return;
        EduFlowToast.show(context, 'That file could not be read');
        return;
      }
      final fields = <String, String>{'name': (doc['name'] ?? file.name).toString()};
      if (doc['requirement_id'] != null) {
        fields['requirement_id'] = doc['requirement_id'].toString();
      }
      await ApiService().postMultipart(
        '/admissions/documents/${widget.studentId}/upload',
        filename: file.name,
        bytes: file.bytes!,
        fields: fields,
      );
      if (!mounted) return;
      EduFlowToast.showSuccess(context, 'Document uploaded');
      await _load();
    } catch (e) {
      if (!mounted) return;
      EduFlowToast.show(context, friendlyError(e));
    }
  }

  Future<void> _verify(Map<String, dynamic> doc) async {
    try {
      await ApiService().post('/admissions/documents/${doc['id']}/verify', {});
      if (!mounted) return;
      EduFlowToast.showSuccess(context, 'Document verified');
      await _load();
    } catch (e) {
      if (!mounted) return;
      EduFlowToast.show(context, friendlyError(e));
    }
  }

  Future<void> _reject(Map<String, dynamic> doc) async {
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Reject ${doc['name']}?'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Why is it rejected?'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Reject')),
        ],
      ),
    );
    if (ok != true || ctl.text.trim().length < 2) return;
    try {
      await ApiService()
          .post('/admissions/documents/${doc['id']}/reject', {'reason': ctl.text.trim()});
      if (!mounted) return;
      EduFlowToast.show(context, 'Document rejected and put back to pending');
      await _load();
    } catch (e) {
      if (!mounted) return;
      EduFlowToast.show(context, friendlyError(e));
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'verified':
        return const Color(0xFF047857);
      case 'received':
        return const Color(0xFF1D4ED8);
      case 'rejected':
        return const Color(0xFFB91C1C);
      default:
        return const Color(0xFFB45309);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: LinearProgressIndicator(minHeight: 2),
        ),
      );
    }
    if (_error != null) {
      return Card(
        child: ListTile(
          title: const Text('Admission documents'),
          subtitle: Text(_error!, style: const TextStyle(fontSize: 12)),
          trailing: TextButton(onPressed: _load, child: const Text('Retry')),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Admission documents',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                ),
                if (_pending > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('$_pending pending',
                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF92400E))),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (_documents.isEmpty)
              const Text('This institution has no document checklist yet.',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)))
            else
              for (final d in _documents)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text((d['name'] ?? '').toString(),
                                style: const TextStyle(fontSize: 13.5)),
                            Text(
                              '${(d['status'] ?? '').toString()}'
                              '${d['file_name'] != null ? ' · ${d['file_name']}' : ''}'
                              '${d['rejection_reason'] != null ? ' · ${d['rejection_reason']}' : ''}',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: _statusColor((d['status'] ?? '').toString())),
                            ),
                          ],
                        ),
                      ),
                      if ((d['status'] ?? '') == 'received')
                        TextButton(
                          onPressed: () => _verify(Map<String, dynamic>.from(d)),
                          child: const Text('Verify', style: TextStyle(fontSize: 12)),
                        ),
                      if ((d['status'] ?? '') == 'received' || (d['status'] ?? '') == 'verified')
                        TextButton(
                          onPressed: () => _reject(Map<String, dynamic>.from(d)),
                          child: const Text('Reject',
                              style: TextStyle(fontSize: 12, color: Color(0xFFB91C1C))),
                        ),
                      if ((d['status'] ?? '') != 'verified')
                        TextButton.icon(
                          onPressed: () => _upload(Map<String, dynamic>.from(d)),
                          icon: const EduFlowIcon(Icons.upload_file, size: 16),
                          label: const Text('Upload', style: TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
