import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'student_form_controls.dart';
import 'student_personal_fields.dart';

/// The existing backend accepts CSV text. Local files are decoded, not sent as
/// new multipart requests, and nothing is submitted until Import is pressed.
const maxStudentCsvBytes = 2 * 1024 * 1024;

class StudentCsvPreflight {
  const StudentCsvPreflight(
      this.text, this.rowCount, this.classCount, this.duplicateEmails);
  final String text;
  final int rowCount, classCount, duplicateEmails;
}

/// Validate structure and email/name locally without rewriting the server payload.
/// Quoted commas/newlines and BOM are supported. Errors mention row numbers only.
StudentCsvPreflight inspectStudentCsv(PlatformFile file) {
  if (!file.name.toLowerCase().endsWith('.csv')) {
    throw const FormatException('Choose a .csv file.');
  }
  final bytes = file.bytes;
  if (file.size > maxStudentCsvBytes ||
      (bytes?.length ?? 0) > maxStudentCsvBytes) {
    throw const FormatException('Choose a CSV file smaller than 2 MB.');
  }
  if (bytes == null) {
    throw const FormatException(
        'This file could not be read. Choose it again.');
  }
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    throw const FormatException('Choose a valid UTF-8 CSV file.');
  }
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  if (text.trim().isEmpty || text.contains('\u0000')) {
    throw const FormatException('Choose a non-empty UTF-8 CSV file.');
  }
  List<String>? header;
  var row = <String>[], field = StringBuffer();
  var quoted = false, closed = false, rows = 0, duplicateEmails = 0;
  final emails = <String>{}, classes = <String>{};
  int nameColumn = -1,
      emailColumn = -1,
      classColumn = -1,
      parentEmailColumn = -1,
      passwordColumn = -1,
      dobColumn = -1,
      genderColumn = -1,
      bloodColumn = -1;
  void finishField() {
    row.add(field.toString());
    field = StringBuffer();
    closed = false;
  }

  void finishRow() {
    finishField();
    if (row.every((v) => v.trim().isEmpty)) {
      row = [];
      return;
    }
    if (header == null) {
      header = row.map((v) => v.trim()).toList();
      nameColumn = header!.indexOf('full_name');
      emailColumn = header!.indexOf('email');
      classColumn = header!.indexOf('class_name');
      parentEmailColumn = header!.indexOf('parent_email');
      passwordColumn = header!.indexOf('password');
      dobColumn = header!.indexOf('dob');
      genderColumn = header!.indexOf('gender');
      bloodColumn = header!.indexOf('blood_group');
      if (header!.toSet().length != header!.length ||
          header!.any((v) => v.isEmpty) ||
          nameColumn < 0 ||
          emailColumn < 0 ||
          passwordColumn < 0) {
        throw const FormatException(
            'CSV header must contain unique full_name, email and password columns.');
      }
    } else {
      final rowNumber = rows + 2;
      if (row.length != header!.length) {
        throw FormatException(
            'CSV row $rowNumber has the wrong number of columns.');
      }
      final name = row[nameColumn].trim(), email = row[emailColumn].trim();
      if (name.isEmpty ||
          studentEmailError(email, required: true) != null ||
          (parentEmailColumn >= 0 &&
              studentEmailError(row[parentEmailColumn].trim()) != null)) {
        throw FormatException(
            'CSV row $rowNumber has a missing name or invalid email format.');
      }
      final password = row[passwordColumn];
      if (password.trim().isEmpty ||
          password.length < 8 ||
          password.length > 128) {
        throw FormatException(
            'CSV row $rowNumber must provide an 8–128 character password.');
      }
      if (dobColumn >= 0 && row[dobColumn].trim().isNotEmpty) {
        final raw = row[dobColumn].trim();
        final date = studentBirthDate(raw);
        if (date == null ||
            studentDateValue(date) != raw ||
            date.isAfter(DateUtils.dateOnly(DateTime.now()))) {
          throw FormatException(
              'CSV row $rowNumber has an invalid birth date. Use YYYY-MM-DD.');
        }
      }
      if (genderColumn >= 0 &&
          row[genderColumn].trim().isNotEmpty &&
          !['male', 'female', 'other']
              .contains(row[genderColumn].trim().toLowerCase())) {
        throw FormatException(
            'CSV row $rowNumber has an invalid gender. Use male, female or other.');
      }
      if (bloodColumn >= 0 &&
          row[bloodColumn].trim().isNotEmpty &&
          !['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-']
              .contains(row[bloodColumn].trim().toUpperCase())) {
        throw FormatException('CSV row $rowNumber has an invalid blood group.');
      }
      if (!emails.add(email.toLowerCase())) duplicateEmails++;
      if (classColumn >= 0 && row[classColumn].trim().isNotEmpty) {
        classes.add(row[classColumn].trim());
      }
      rows++;
    }
    row = [];
  }

  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (quoted) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
          closed = true;
        }
      } else {
        field.write(ch);
      }
    } else if (ch == ',') {
      finishField();
    } else if (ch == '\r' || ch == '\n') {
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      finishRow();
    } else if (closed) {
      throw const FormatException(
          'Unexpected characters after a quoted CSV field.');
    } else if (ch == '"') {
      if (field.isNotEmpty)
        throw const FormatException('Invalid quote in CSV field.');
      quoted = true;
    } else {
      field.write(ch);
    }
  }
  if (quoted) throw const FormatException('Unclosed quoted CSV field.');
  if (field.isNotEmpty || row.isNotEmpty || closed) finishRow();
  if (header == null || rows == 0) {
    throw const FormatException(
        'This CSV contains a header but no student rows.');
  }
  return StudentCsvPreflight(text, rows, classes.length, duplicateEmails);
}

String decodeStudentCsv(PlatformFile file) => inspectStudentCsv(file).text;

Future<Map<String, dynamic>?> showStudentBulkImport(BuildContext context) =>
    showEduFlowForm<Map<String, dynamic>>(
        context: context, builder: (_) => const StudentBulkImportSheet());

class StudentBulkImportSheet extends StatefulWidget {
  const StudentBulkImportSheet({super.key});
  @override
  State<StudentBulkImportSheet> createState() => _StudentBulkImportSheetState();
}

class _StudentBulkImportSheetState extends State<StudentBulkImportSheet> {
  PlatformFile? _file;
  StudentCsvPreflight? _preflight;
  String? _error;
  bool _picking = false, _importing = false;
  Future<void> _pick() async {
    if (_picking || _importing) return;
    setState(() {
      _picking = true;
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
      final file = result.files.single;
      // Let the loading state paint before parsing bounded file content.
      await Future<void>.delayed(Duration.zero);
      if (!mounted) return;
      final preflight = inspectStudentCsv(file);
      setState(() {
        _file = file;
        _preflight = preflight;
        _error = null;
        _picking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _file = null;
        _preflight = null;
        _picking = false;
        _error = e is FormatException ? e.message : friendlyError(e);
      });
    }
  }

  Future<void> _import() async {
    final csv = _preflight?.text;
    if (csv == null || _importing || _picking) return;
    setState(() {
      _importing = true;
      _error = null;
    });
    try {
      final res =
          await ApiService().post('/students/bulk-import', {'csv_text': csv});
      if (!mounted) return;
      if (res is! Map || res['imported'] == null || res['skipped'] == null) {
        setState(() {
          _importing = false;
          _error =
              'The import count was not confirmed. Check the student directory before retrying.';
        });
        return;
      }
      Navigator.pop(context, Map<String, dynamic>.from(res));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _error =
            '${friendlyError(e)} Check the student directory before retrying an unconfirmed import.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final busy = _picking || _importing;
    return EduFlowDirtyGuard(
        dirty: _preflight != null,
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
                                    : '${(_file!.size / 1024).toStringAsFixed(1)} KB · ${_preflight!.rowCount} student rows',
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
                  if (_picking || _importing) ...[
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                        semanticsLabel:
                            _picking ? 'Reading CSV' : 'Importing students'),
                  ],
                  if (_preflight != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      '${_preflight!.rowCount} student rows · ${_preflight!.classCount} distinct class labels',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    if (_preflight!.duplicateEmails > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                            '${_preflight!.duplicateEmails} duplicate student email row(s) in this file. Existing or repeated accounts may be skipped by the server.',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: cs.error)),
                      ),
                    const SizedBox(height: 6),
                    Text(
                        'File structure checked. Classes and existing accounts are matched by the server during import.',
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                  const SizedBox(height: 14),
                  Text('CSV columns',
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(
                      'full_name, email, password, class_name, roll_number, phone, parent_name, parent_email, parent_phone, dob (YYYY-MM-DD), gender, blood_group, address',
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
                  onPressed: _preflight == null || busy ? null : _import,
                  icon:
                      const EduFlowIcon(Icons.cloud_upload_outlined, size: 17),
                  label: Text(_importing ? 'Importing…' : 'Import students'))
            ]));
  }
}
