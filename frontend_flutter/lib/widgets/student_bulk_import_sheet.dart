import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';

/// The existing backend accepts CSV text. Local files are decoded, not sent as
/// new multipart requests, and nothing is submitted until Import is pressed.
const maxStudentCsvBytes = 2 * 1024 * 1024;
String decodeStudentCsv(PlatformFile file) {
  if (!file.name.toLowerCase().endsWith('.csv'))
    throw const FormatException('Choose a .csv file.');
  final bytes = file.bytes;
  if (file.size > maxStudentCsvBytes ||
      (bytes?.length ?? 0) > maxStudentCsvBytes)
    throw const FormatException('Choose a CSV file smaller than 2 MB.');
  if (bytes == null)
    throw const FormatException(
        'This file could not be read. Choose it again.');
  var text = utf8
      .decode(bytes); // Strict UTF-8; retain quoted fields and line endings.
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  if (text.trim().isEmpty || text.contains('\u0000'))
    throw const FormatException('Choose a non-empty UTF-8 CSV file.');
  final lines = text.split(RegExp(r'\r?\n'));
  final headers = lines.first
      .split(',')
      .map((cell) => cell.trim().replaceAll('"', ''))
      .toSet();
  if (!headers.contains('full_name') || !headers.contains('email'))
    throw const FormatException('CSV header must contain full_name and email.');
  if (!lines.skip(1).any((line) => line.trim().isNotEmpty))
    throw const FormatException(
        'This CSV contains a header but no student rows.');
  return text;
}

Future<Map<String, dynamic>?> showStudentBulkImport(BuildContext context) =>
    showEduFlowPage<Map<String, dynamic>>(
        context: context, builder: (_) => const StudentBulkImportSheet());

class StudentBulkImportSheet extends StatefulWidget {
  const StudentBulkImportSheet({super.key});
  @override
  State<StudentBulkImportSheet> createState() => _StudentBulkImportSheetState();
}

class _StudentBulkImportSheetState extends State<StudentBulkImportSheet> {
  PlatformFile? _file;
  String? _csv, _error;
  bool _picking = false, _importing = false;
  Future<void> _pick() async {
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['csv'],
          allowMultiple: false,
          withData: true);
      if (!mounted) return;
      if (result == null || result.files.isEmpty) {
        setState(() => _picking = false);
        return;
      }
      final file = result.files.single, csv = decodeStudentCsv(file);
      setState(() {
        _file = file;
        _csv = csv;
        _picking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _file = null;
        _csv = null;
        _picking = false;
        _error = e is FormatException ? e.message : friendlyError(e);
      });
    }
  }

  Future<void> _import() async {
    final csv = _csv;
    if (csv == null || _importing) return;
    setState(() {
      _importing = true;
      _error = null;
    });
    try {
      final res =
          await ApiService().post('/students/bulk-import', {'csv_text': csv});
      if (!mounted) return;
      Navigator.pop(context,
          res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{});
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final busy = _picking || _importing;
    return EduFlowDirtyGuard(
        dirty: _csv != null,
        saving: busy,
        child: EduFlowFormSheet(
            title: 'Import students',
            subtitle:
                'Choose a CSV file to match classes and link parent accounts.',
            icon: Icons.upload_file_rounded,
            error: _error,
            onClose: busy ? () {} : () => Navigator.of(context).maybePop(),
            body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DecoratedBox(
                      decoration: BoxDecoration(
                          color: cs.primaryContainer.withValues(alpha: .35),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: cs.outlineVariant)),
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(children: [
                            EduFlowIcon(
                                _file == null
                                    ? Icons.upload_file_outlined
                                    : Icons.description_outlined,
                                color: cs.primary,
                                size: 32),
                            const SizedBox(height: 10),
                            Text(_file?.name ?? 'Select a CSV file',
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text(
                                _file == null
                                    ? 'UTF-8 CSV · maximum 2 MB'
                                    : '${(_file!.size / 1024).toStringAsFixed(1)} KB · Ready to import',
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: cs.onSurfaceVariant)),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                                onPressed: busy ? null : _pick,
                                icon: const EduFlowIcon(
                                    Icons.folder_open_outlined),
                                label: Text(_picking
                                    ? 'Choosing…'
                                    : _file == null
                                        ? 'Choose file'
                                        : 'Replace file'))
                          ]))),
                  const SizedBox(height: 14),
                  Text('CSV columns',
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(
                      'full_name, email, password, class_name, roll_number, phone, parent_name, parent_email, parent_phone',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 10),
                  Text(
                      'Use the header row in your CSV. Student and parent data is submitted only when you press Import students.',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant))
                ]),
            actions: [
              TextButton(
                  onPressed:
                      busy ? null : () => Navigator.of(context).maybePop(),
                  child: const Text('Cancel')),
              FilledButton.icon(
                  onPressed: _csv == null || busy ? null : _import,
                  icon:
                      const EduFlowIcon(Icons.cloud_upload_outlined, size: 17),
                  label: Text(_importing ? 'Importing…' : 'Import students'))
            ]));
  }
}
