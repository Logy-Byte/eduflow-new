import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';

/// Backups: when the database was last copied, and whether the copy was proved to restore.
class BackupsScreen extends StatefulWidget {
  const BackupsScreen({super.key});

  @override
  State<BackupsScreen> createState() => _BackupsScreenState();
}

class _BackupsScreenState extends State<BackupsScreen> {
  bool _isLoading = true;
  bool _busy = false;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _runs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/ops/backups');
      if (!mounted) return;
      setState(() {
        _summary = res is Map<String, dynamic> ? res : {};
        _runs = (res is Map && res['runs'] is List)
            ? (res['runs'] as List).map((e) => e as Map<String, dynamic>).toList()
            : <Map<String, dynamic>>[];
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

  Future<void> _record() async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => const _BackupDialog(),
    );
    if (values == null) return;
    setState(() => _busy = true);
    try {
      await ApiService().post('/ops/backups', values);
      _toast('Backup recorded');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _when(dynamic value) {
    if (value == null) return '';
    return value.toString().replaceFirst('T', ' ').split('.').first;
  }

  static String _size(dynamic bytes) {
    final value = bytes is num ? bytes.toDouble() : double.tryParse('$bytes');
    if (value == null || value <= 0) return '';
    if (value >= 1024 * 1024 * 1024) {
      return '${(value / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    if (value >= 1024 * 1024) {
      return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(value / 1024).toStringAsFixed(0)} KB';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('settings.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final stale = _summary['stale'] == true;
    final proved = _summary['restore_proved'] == true;
    final days = _summary['days_since_proved'];
    return EduFlowModuleScaffold(
      title: 'Backups',
      subtitle: 'When the database was last copied, and whether it restored',
      icon: Icons.backup_outlined,
      onReload: _load,
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: _busy ? null : _record,
              icon: const Icon(Icons.add),
              label: const Text('Record a backup'),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: ListView(
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            stale
                                ? Icons.warning_amber_rounded
                                : Icons.check_circle_rounded,
                            color: stale ? Colors.orange : Colors.green,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  stale
                                      ? 'No proved backup on record'
                                      : 'Last proved backup: ${_when(_summary['last_proved_at'])}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  stale
                                      ? 'Nothing on record shows a copy that restored. The backup workflow runs on the server; record a run here once it has.'
                                      : (days is int
                                          ? '$days day(s) ago. A copy that was dumped and restored with matching row counts.'
                                          : 'A copy that was dumped and restored with matching row counts.'),
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black54),
                                ),
                                if (!proved && !stale) ...[
                                  const SizedBox(height: 4),
                                  const Text(
                                    'A copy exists but no restore has been proved for it yet.',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_runs.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'No backup run has been recorded. This screen records and shows runs; it does not take the backup itself, and the dump and restore check stay with the server workflow.',
                          style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white60 : Colors.black54),
                        ),
                      ),
                    )
                  else
                    ..._runs.map((run) {
                      final ok = run['status'] == 'ok';
                      final checked = run['restore_checked'] == true;
                      return Card(
                        child: ListTile(
                          leading: Icon(
                            ok ? Icons.archive_outlined : Icons.error_outline,
                            color: ok ? Colors.green : Colors.red,
                          ),
                          title: Text(
                            '${run['kind'] ?? 'manual'} · ${_when(run['started_at'])}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text([
                            run['status']?.toString() ?? '',
                            if (checked) 'restore checked' else 'not restored',
                            if (_size(run['size_bytes']).isNotEmpty)
                              _size(run['size_bytes']),
                            if (run['location'] != null)
                              run['location'].toString(),
                            if (run['note'] != null) run['note'].toString(),
                          ].where((s) => s.isNotEmpty).join(' · ')),
                          trailing: checked
                              ? const Icon(Icons.verified_rounded,
                                  color: Colors.green, size: 18)
                              : null,
                        ),
                      );
                    }),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }
}

class _BackupDialog extends StatefulWidget {
  const _BackupDialog();

  @override
  State<_BackupDialog> createState() => _BackupDialogState();
}

class _BackupDialogState extends State<_BackupDialog> {
  final _location = TextEditingController();
  final _size = TextEditingController();
  final _note = TextEditingController();
  String _kind = 'manual';
  String _status = 'ok';
  bool _restoreChecked = false;

  @override
  void dispose() {
    _location.dispose();
    _size.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Record a backup'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _kind,
                    decoration: const InputDecoration(labelText: 'Kind'),
                    items: const [
                      DropdownMenuItem(value: 'manual', child: Text('Manual')),
                      DropdownMenuItem(value: 'scheduled', child: Text('Scheduled')),
                    ],
                    onChanged: (v) => setState(() => _kind = v ?? 'manual'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration: const InputDecoration(labelText: 'Result'),
                    items: const [
                      DropdownMenuItem(value: 'ok', child: Text('Succeeded')),
                      DropdownMenuItem(value: 'failed', child: Text('Failed')),
                    ],
                    onChanged: (v) => setState(() => _status = v ?? 'ok'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _location,
              decoration: const InputDecoration(
                  labelText: 'Where the copy is',
                  hintText: '/home/deploy/eduflow-backups/…'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _size,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Size in bytes (optional)'),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _restoreChecked,
              onChanged: (v) => setState(() => _restoreChecked = v),
              title: const Text('The copy was restored and checked',
                  style: TextStyle(fontSize: 13)),
            ),
            TextField(
              controller: _note,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, {
            'kind': _kind,
            'status': _status,
            'restore_checked': _restoreChecked,
            if (_location.text.trim().isNotEmpty)
              'location': _location.text.trim(),
            if (int.tryParse(_size.text.trim()) != null)
              'size_bytes': int.parse(_size.text.trim()),
            if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
          }),
          child: const Text('Record'),
        ),
      ],
    );
  }
}
