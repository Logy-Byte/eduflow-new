import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';

/// Board and state result imports: an outside result sheet, previewed, then imported.
class BoardImportScreen extends StatefulWidget {
  const BoardImportScreen({super.key});

  @override
  State<BoardImportScreen> createState() => _BoardImportScreenState();
}

class _BoardImportScreenState extends State<BoardImportScreen> {
  static const _maxBytes = 2 * 1024 * 1024;

  final _examName = TextEditingController();
  final _board = TextEditingController(text: 'CBSE');

  String? _csv;
  String? _filename;
  String? _error;
  Map<String, dynamic>? _preview;
  bool _busy = false;
  DateTime _examDate = DateTime.now();

  @override
  void dispose() {
    _examName.dispose();
    _board.dispose();
    super.dispose();
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<void> _pick() async {
    setState(() => _error = null);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
        withData: true,
      );
      final file = picked?.files.single;
      if (file == null) return;
      final bytes = file.bytes;
      if (file.size > _maxBytes || (bytes?.length ?? 0) > _maxBytes) {
        setState(() => _error = 'Choose a CSV smaller than 2 MB.');
        return;
      }
      if (bytes == null) {
        setState(() => _error = 'That file could not be read. Choose it again.');
        return;
      }
      var text = utf8.decode(bytes);
      if (text.startsWith('\uFEFF')) text = text.substring(1);
      if (text.trim().isEmpty) {
        setState(() => _error = 'That file is empty.');
        return;
      }
      setState(() {
        _csv = text;
        _filename = file.name;
        _preview = null;
      });
    } catch (e) {
      setState(() => _error = 'That file could not be read: ${friendlyError(e)}');
    }
  }

  Map<String, dynamic> get _body => {
        'csv': _csv,
        'exam_name': _examName.text.trim(),
        'board': _board.text.trim(),
        'exam_date': _examDate.toIso8601String().split('T').first,
      };

  Future<void> _previewSheet() async {
    if (_csv == null) {
      _toast('Choose the result sheet first');
      return;
    }
    if (_examName.text.trim().isEmpty) {
      _toast('Name this result, for example 2026');
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await ApiService().post('/board-results/preview', _body);
      if (!mounted) return;
      setState(() => _preview = res is Map<String, dynamic> ? res : null);
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    setState(() => _busy = true);
    try {
      final res = await ApiService().post('/board-results/import', _body);
      if (!mounted) return;
      final rows = res is Map ? res['rows_imported'] : null;
      final students = res is Map ? res['students'] : null;
      _toast('Imported $rows result(s) for $students student(s)');
      setState(() {
        _preview = null;
        _csv = null;
        _filename = null;
      });
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canImport = auth.hasPermission('exams.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Board result imports',
      subtitle: 'Bring an outside result sheet in as a real exam',
      icon: Icons.upload_file_rounded,
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ListView(
          children: [
            EduFlowModuleCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'A board or state sheet needs these columns: admission_number, subject, max_marks, marks_obtained. student_name, class, subject_code, grade and remarks are optional. Nothing is written until you press Import, and a row that cannot be matched stops the whole import rather than half of it landing.',
                      style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white60 : Colors.black54),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _examName,
                            decoration: const InputDecoration(
                                labelText: 'Name this result',
                                hintText: 'e.g. 2026'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _board,
                            decoration:
                                const InputDecoration(labelText: 'Board'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _examDate,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                            );
                            if (picked != null) {
                              setState(() => _examDate = picked);
                            }
                          },
                          icon: const Icon(Icons.calendar_today_rounded, size: 16),
                          label: Text(_examDate.toIso8601String().split('T').first),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _pick,
                          icon: const Icon(Icons.file_open_rounded, size: 18),
                          label: Text(_filename ?? 'Choose CSV'),
                        ),
                        const SizedBox(width: 12),
                        FilledButton.icon(
                          onPressed: _busy ? null : _previewSheet,
                          icon: const Icon(Icons.visibility_rounded, size: 18),
                          label: const Text('Preview'),
                        ),
                      ],
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(_error!,
                          style: const TextStyle(fontSize: 12, color: Colors.red)),
                    ],
                  ],
                ),
              ),
            ),
            if (_preview != null) ...[
              const SizedBox(height: 12),
              EduFlowModuleCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_preview!['would_import'] ?? 0} result(s) for '
                        '${_preview!['students'] ?? 0} student(s) across '
                        '${_preview!['subjects'] ?? 0} subject(s), read from '
                        '${_preview!['lines_read'] ?? 0} line(s)',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if ((_preview!['problems'] as List?)?.isNotEmpty == true) ...[
                        const SizedBox(height: 10),
                        Text('${(_preview!['problems'] as List).length} line(s) cannot be imported',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.red)),
                        const SizedBox(height: 6),
                        ...(_preview!['problems'] as List).take(20).map((raw) {
                          final problem = raw as Map<String, dynamic>;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              'Line ${problem['line']}'
                              '${problem['admission_number'] != null ? ' (${problem['admission_number']})' : ''}'
                              ': ${problem['problem']}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          );
                        }),
                      ],
                      if ((_preview!['existing_exam_id'] as int?) != null) ...[
                        const SizedBox(height: 10),
                        const Text(
                          'A board import with this name already exists. Give this one a different name.',
                          style: TextStyle(fontSize: 12, color: Colors.orange),
                        ),
                      ],
                      if (canImport &&
                          (_preview!['would_import'] as int? ?? 0) > 0 &&
                          (_preview!['problems'] as List?)?.isEmpty == true) ...[
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _busy ? null : _import,
                          icon: const Icon(Icons.check_circle_rounded, size: 18),
                          label: const Text('Import as a published exam'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            if (_preview != null && (_preview!['sample'] as List?)?.isNotEmpty == true) ...[
              const SizedBox(height: 12),
              EduFlowModuleCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('First rows, as they will land',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      ...(_preview!['sample'] as List).map((raw) {
                        final row = raw as Map<String, dynamic>;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '${row['student_name']} · ${row['class_name'] ?? ''} · '
                            '${row['subject']}: ${row['marks_obtained']} of ${row['max_marks']}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
