import '../core/responsive_layout.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_icon.dart';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import '../widgets/student_form_controls.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/save_text_file.dart';
import '../widgets/eduflow_date_picker.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';

const boardResultCsvTemplate =
    'admission_number,subject,max_marks,marks_obtained,student_name,class,subject_code,grade,remarks\r\n';

const maxBoardCsvBytes = 2 * 1024 * 1024;

/// Decode the chosen file once. Backend preview remains responsible for
/// actual enrollment matching, subject resolution and mark validation.
String decodeBoardResultCsv(PlatformFile file) {
  if (!file.name.toLowerCase().endsWith('.csv')) {
    throw const FormatException('Choose a .csv file.');
  }
  final bytes = file.bytes;
  if (file.size > maxBoardCsvBytes || (bytes?.length ?? 0) > maxBoardCsvBytes) {
    throw const FormatException('Choose a CSV smaller than 2 MB.');
  }
  if (bytes == null) {
    throw const FormatException(
        'That file could not be read. Choose it again.');
  }
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    throw const FormatException('Save the CSV as UTF-8 and choose it again.');
  }
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  if (text.trim().isEmpty) {
    throw const FormatException('That file is empty.');
  }
  if (text.contains('\u0000')) {
    throw const FormatException('The file is not a valid text CSV.');
  }
  return text;
}

/// Board and state result imports: an outside result sheet, previewed, then imported.
class BoardImportScreen extends StatefulWidget {
  const BoardImportScreen({super.key});

  @override
  State<BoardImportScreen> createState() => _BoardImportScreenState();
}

class _BoardImportScreenState extends State<BoardImportScreen> {
  final _examName = TextEditingController();
  var _examNameKey = GlobalKey<FormFieldState<String>>();
  final _board = TextEditingController(text: 'CBSE');

  String? _csv;
  String? _filename;
  String? _error;
  Map<String, dynamic>? _preview;
  Map<String, dynamic>? _previewBody;
  bool _busy = false;
  bool _confirming = false;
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

  void _invalidatePreview() {
    _preview = null;
    _previewBody = null;
  }

  void _edited(VoidCallback refresh) {
    setState(() {
      _invalidatePreview();
      _error = null;
    });
    refresh();
  }

  Future<void> _pick() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
        withData: true,
      );
      if (!mounted) return;
      final file = picked?.files.single;
      if (file == null) return;
      // A failed replacement must not leave an old preview importable.
      setState(() {
        _csv = null;
        _filename = null;
        _invalidatePreview();
      });
      final text = decodeBoardResultCsv(file);
      setState(() {
        _csv = text;
        _filename = file.name;
      });
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) {
        setState(
            () => _error = 'That file could not be read. Choose it again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _template() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await saveTextFile(
          'eduflow-board-result-template.csv', boardResultCsvTemplate);
      _toast('CSV template saved.');
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Map<String, dynamic> get _body => {
        'csv': _csv,
        'exam_name': _examName.text.trim(),
        'board': _board.text.trim(),
        'exam_date': _examDate.toIso8601String().split('T').first,
      };

  bool get _readyToPreview => _csv != null && _examName.text.trim().isNotEmpty;
  bool get _readyToImport =>
      _readyToPreview &&
      _preview != null &&
      mapEquals(_previewBody, _body) &&
      (_preview!['would_import'] as num? ?? 0) > 0 &&
      _preview!['problems'] is List &&
      (_preview!['problems'] as List).isEmpty &&
      _preview!['existing_exam_id'] == null;

  Future<void> _previewSheet() async {
    _examNameKey.currentState?.validate();
    if (!_readyToPreview || _busy) return;
    final payload = _body;
    setState(() {
      _busy = true;
      _error = null;
      _invalidatePreview();
    });
    try {
      final res = await ApiService().post('/board-results/preview', payload);
      if (!mounted) return;
      setState(() {
        if (res is Map<String, dynamic> && mapEquals(payload, _body)) {
          _preview = res;
          _previewBody = payload;
        } else {
          _error = 'A valid preview could not be loaded. Try again.';
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import(VoidCallback refresh) async {
    if (_busy ||
        !_readyToImport ||
        !context.read<AuthProvider>().hasPermission('exams.manage')) return;
    final payload = _body;
    final resultCount = _preview!['would_import'];
    // Lock the underlying draft during confirmation and network submission.
    // This keeps its PopScope, controls and explicit Close in sync.
    setState(() {
      _busy = true;
      _confirming = true;
      _error = null;
    });
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          constraints: const BoxConstraints(maxWidth: 480),
          title: const Text('Publish imported results?'),
          content: Text(
            'Import $resultCount result(s) as the published exam '
            '“${payload['exam_name']}”? Review the CSV and preview before continuing.',
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const EduFlowIcon(Icons.check_circle_rounded, size: 18),
                label: const Text('Publish results')),
          ],
        ),
      );
      if (confirmed != true ||
          !mounted ||
          !_readyToImport ||
          !mapEquals(payload, _body) ||
          !context.read<AuthProvider>().hasPermission('exams.manage')) return;
      setState(() => _confirming = false);
      refresh();
      final res = await ApiService().post('/board-results/import', payload);
      if (!mounted) return;
      final rows = res is Map ? res['rows_imported'] : null;
      final students = res is Map ? res['students'] : null;
      _toast('Imported $rows result(s) for $students student(s)');
      setState(() {
        _invalidatePreview();
        _csv = null;
        _filename = null;
        _examName.clear();
        // A successful import begins a pristine draft, not a failed validation.
        _examNameKey = GlobalKey<FormFieldState<String>>();
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted)
        setState(() {
          _busy = false;
          _confirming = false;
        });
    }
  }

  Future<void> _openImport(bool canImport) async {
    await showEduFlowModal<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (sheetContext) => StatefulBuilder(
        builder: (_, refresh) => PopScope(
          canPop: !_busy,
          child: EduFlowFormSheet(
            title: 'Import board results',
            subtitle: 'Choose, preview and import a CSV result',
            icon: Icons.upload_file_rounded,
            onClose: () {
              if (!_busy) Navigator.pop(sheetContext);
            },
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _importFields(canImport, () {
                if (sheetContext.mounted) refresh(() {});
              }),
            ),
            actions: [
              TextButton(
                  onPressed: _busy ? null : () => Navigator.pop(sheetContext),
                  child: const Text('Close')),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canImport = auth.hasPermission('exams.manage');
    return EduFlowModuleScaffold(
      title: 'Board result imports',
      maxContentWidth: EduFlowResponsive.focusedMaxWidth,
      subtitle: 'Bring an outside result sheet in as a real exam',
      icon: Icons.upload_file_rounded,
      body: EduFlowModuleListView(
        padding: const EdgeInsets.all(16),
        children: [
          EduFlowModuleCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    EduFlowIcon(Icons.upload_file_rounded,
                        color: Theme.of(context).colorScheme.primary, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Text('Import a result sheet',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700))),
                  ]),
                  const SizedBox(height: 8),
                  const Text(
                      'Preview an outside board or state CSV before publishing results. Nothing is written until you import.'),
                  const SizedBox(height: 16),
                  EduFlowPillButton(
                    onPressed: () => _openImport(canImport),
                    icon: Icons.upload_file_rounded,
                    label: 'Choose a result sheet',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _importFields(bool canImport, VoidCallback refresh) {
    Future<void> run(Future<void> Function() action) async {
      final pending = action();
      refresh();
      await pending;
      refresh();
    }

    return [
      EduFlowModuleCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Use one row per student and subject. The admission number must belong to an enrolled student. Results are checked before they can be published.',
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _busy ? null : () => run(_template),
                icon: const EduFlowIcon(Icons.download_rounded, size: 18),
                label: const Text('Download CSV template'),
              ),
              const Text(
                'Required columns: admission_number, subject, max_marks, marks_obtained.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 4),
              const Text(
                'Example: YOUR-ADMISSION-NO, Mathematics, 100, 80. Replace the example with actual authorized records.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(builder: (context, bounds) {
                final name = TextFormField(
                  enabled: !_busy,
                  key: _examNameKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter a result name' : null,
                  controller: _examName,
                  onChanged: (_) => _edited(refresh),
                  decoration: const InputDecoration(
                      label:
                          StudentFormLabel('Name this result', required: true),
                      hintText: 'e.g. 2026 board results'),
                );
                final board = TextField(
                  enabled: !_busy,
                  controller: _board,
                  onChanged: (_) => _edited(refresh),
                  decoration:
                      const InputDecoration(labelText: 'Board (optional)'),
                );
                if (bounds.maxWidth < 420) {
                  return Column(
                      children: [name, const SizedBox(height: 12), board]);
                }
                return Row(children: [
                  Expanded(child: name),
                  const SizedBox(width: 12),
                  Expanded(child: board),
                ]);
              }),
              const SizedBox(height: 12),
              const StudentFormLabel('Result CSV', required: true),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () async {
                            final picked = await showEduFlowDatePicker(
                              context: context,
                              initialDate: _examDate,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                            );
                            if (picked != null) {
                              if (!mounted) return;
                              _examDate = picked;
                              _edited(refresh);
                            }
                          },
                    icon: const EduFlowIcon(Icons.calendar_today_rounded,
                        size: 16),
                    label: Text(
                        'Exam date: ${_examDate.toIso8601String().split('T').first}'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => run(_pick),
                    icon: const EduFlowIcon(Icons.file_open_rounded, size: 18),
                    label: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: Text(_filename ?? 'Choose CSV',
                            overflow: TextOverflow.ellipsis)),
                  ),
                  FilledButton.icon(
                    onPressed: _busy || !_readyToPreview
                        ? null
                        : () => run(_previewSheet),
                    icon: const EduFlowIcon(Icons.visibility_rounded, size: 18),
                    label: const Text('Preview'),
                  ),
                ],
              ),
              if (!_readyToPreview) ...[
                const SizedBox(height: 8),
                Text(
                    'Enter a result name and choose a CSV to preview it (max 2 MB).',
                    style: Theme.of(context).textTheme.bodySmall),
              ],
              if (_busy && !_confirming) ...[
                const SizedBox(height: 10),
                const LinearProgressIndicator(),
              ],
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
                  Text(
                      '${(_preview!['problems'] as List).length} line(s) cannot be imported',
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
                if (_preview!['existing_exam_id'] != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'A board import with this name already exists. Give this one a different name.',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                if (canImport && _readyToImport) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _busy ? null : () => run(() => _import(refresh)),
                    icon:
                        const EduFlowIcon(Icons.check_circle_rounded, size: 18),
                    label: const Text('Import as a published exam'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
      if (_preview != null &&
          (_preview!['sample'] as List?)?.isNotEmpty == true) ...[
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
    ];
  }
}
