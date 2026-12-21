import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/api_error_notice.dart';

/// Who is still missing which required admission document, filterable by class.
class MissingDocumentsScreen extends StatefulWidget {
  const MissingDocumentsScreen({super.key});

  @override
  State<MissingDocumentsScreen> createState() => _MissingDocumentsScreenState();
}

class _MissingDocumentsScreenState extends State<MissingDocumentsScreen> {
  bool _loading = true;
  String? _error;
  List<dynamic> _rows = [];
  List<dynamic> _classes = [];
  int? _classId;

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
      final classes = await ApiService().get('/classes').catchError((_) => const []);
      final rows = await ApiService().get('/admissions/missing', queryParams: {
        if (_classId != null) 'class_id': _classId,
      });
      if (!mounted) return;
      setState(() {
        _classes = classes is List ? classes : const [];
        _rows = rows is List ? rows : const [];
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Missing documents'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: DropdownButton<int?>(
              value: _classId,
              hint: const Text('All classes', style: TextStyle(fontSize: 12)),
              underline: const SizedBox.shrink(),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('All classes')),
                for (final c in _classes)
                  DropdownMenuItem<int?>(
                    value: (c is Map ? c['id'] : null) as int?,
                    child: Text((c is Map ? (c['name'] ?? '') : '').toString(),
                        style: const TextStyle(fontSize: 12)),
                  ),
              ],
              onChanged: (v) {
                setState(() => _classId = v);
                _load();
              },
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ApiErrorNotice(message: _error!, onRetry: _load)
              : _rows.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Every student has every required document.',
                          style: TextStyle(color: Color(0xFF64748B)),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _rows.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final r = (_rows[i] as Map).cast<String, dynamic>();
                        final missing = ((r['missing'] as List?) ?? const []).join(', ');
                        return ListTile(
                          dense: true,
                          title: Text((r['student_name'] ?? '').toString(),
                              style: const TextStyle(fontSize: 14)),
                          subtitle: Text(
                            'Roll ${r['roll_number'] ?? '-'} · missing: $missing',
                            style: const TextStyle(fontSize: 12, color: Color(0xFFB91C1C)),
                          ),
                        );
                      },
                    ),
    );
  }
}
