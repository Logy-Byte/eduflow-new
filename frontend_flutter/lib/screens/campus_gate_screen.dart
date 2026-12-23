import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

/// The gate register: who is on campus now, and who has left.
class CampusGateScreen extends StatefulWidget {
  const CampusGateScreen({super.key});

  @override
  State<CampusGateScreen> createState() => _CampusGateScreenState();
}

class _CampusGateScreenState extends State<CampusGateScreen> {
  static const _tabs = ['Inside now', 'Everyone today'];

  String _tab = 'Inside now';
  bool _isLoading = true;
  List<dynamic> _visitors = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/campus/visitors',
          queryParams: {if (_tab == 'Inside now') 'status': 'in'});
      if (!mounted) return;
      setState(() {
        _visitors = res is List ? res : [];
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

  Future<void> _checkIn() async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => const _VisitorDialog(),
    );
    if (values == null) return;
    try {
      await ApiService().post('/campus/visitors', values);
      _toast('Visitor signed in');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _checkOut(Map<String, dynamic> visitor) async {
    try {
      await ApiService()
          .post('/campus/visitors/${visitor['id']}/check-out', {});
      _toast('Signed out');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  static String _time(dynamic value) {
    if (value == null) return '';
    final text = value.toString();
    final parts = text.split('T');
    if (parts.length < 2) return text;
    final time = parts[1].split('.');
    return '${parts[0]} ${time[0].substring(0, time[0].length >= 5 ? 5 : time[0].length)}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Campus gate',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Reload',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _checkIn,
        icon: const Icon(Icons.login_rounded),
        label: const Text('Sign in a visitor'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EduFlowFilterTabs<String>(
              items: _tabs,
              selectedItem: _tab,
              labelBuilder: (t) => t,
              onSelected: (t) {
                setState(() => _tab = t);
                _load();
              },
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _visitors.isEmpty
                      ? Center(
                          child: Text(
                            _tab == 'Inside now'
                                ? 'Nobody is signed in at the gate.'
                                : 'No visitor has been signed in today.',
                            style: TextStyle(
                                fontSize: 13,
                                color: isDark
                                    ? Colors.white60
                                    : Colors.black54),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _visitors.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final visitor = _visitors[i] as Map<String, dynamic>;
                            final inside = visitor['status'] == 'in';
                            return Card(
                              child: ListTile(
                                leading: Container(
                                  padding: const EdgeInsets.all(9),
                                  decoration: BoxDecoration(
                                    color: (inside ? Colors.green : Colors.grey)
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                      inside
                                          ? Icons.person_pin_circle_rounded
                                          : Icons.person_outline_rounded,
                                      size: 20,
                                      color: inside
                                          ? Colors.green.shade800
                                          : Colors.grey),
                                ),
                                title: Text(
                                    visitor['visitor_name']?.toString() ??
                                        'Visitor',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text([
                                  if (visitor['purpose'] != null)
                                    visitor['purpose'].toString(),
                                  if (visitor['host_name'] != null)
                                    'to see ${visitor['host_name']}',
                                  if (visitor['badge_number'] != null)
                                    'badge ${visitor['badge_number']}',
                                  if (visitor['check_in'] != null)
                                    'in ${_time(visitor['check_in'])}',
                                  if (visitor['check_out'] != null)
                                    'out ${_time(visitor['check_out'])}',
                                ].join(' · ')),
                                trailing: inside
                                    ? TextButton(
                                        onPressed: () => _checkOut(visitor),
                                        child: const Text('Sign out'),
                                      )
                                    : null,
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

class _VisitorDialog extends StatefulWidget {
  const _VisitorDialog();

  @override
  State<_VisitorDialog> createState() => _VisitorDialogState();
}

class _VisitorDialogState extends State<_VisitorDialog> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _purpose = TextEditingController();
  final _host = TextEditingController();
  final _badge = TextEditingController();

  @override
  void dispose() {
    for (final c in [_name, _phone, _purpose, _host, _badge]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Sign in a visitor'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _key,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(
                      labelText: 'Visitor name', hintText: 'e.g. Ravi Kumar'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Name them' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                      labelText: 'Phone (optional)'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _purpose,
                  decoration: const InputDecoration(
                      labelText: 'Why they are here',
                      hintText: 'e.g. Parent meeting, delivery'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _host,
                  decoration: const InputDecoration(
                      labelText: 'Who they are seeing (optional)',
                      hintText: 'e.g. Principal, Accounts'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _badge,
                  decoration: const InputDecoration(
                      labelText: 'Badge number (optional)'),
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
            String? opt(TextEditingController c) =>
                c.text.trim().isEmpty ? null : c.text.trim();
            Navigator.pop(context, {
              'visitor_name': _name.text.trim(),
              if (opt(_phone) != null) 'phone': opt(_phone),
              if (opt(_purpose) != null) 'purpose': opt(_purpose),
              if (opt(_host) != null) 'host_name': opt(_host),
              if (opt(_badge) != null) 'badge_number': opt(_badge),
            });
          },
          child: const Text('Sign in'),
        ),
      ],
    );
  }
}
