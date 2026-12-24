import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../core/friendly_error.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'student_form_controls.dart';

const maxFacultyCsvBytes = 256 * 1024;
const maxFacultyCsvRows = 50;
const _required = {'full_name', 'email', 'password'};
const _optional = {
  'phone',
  'employee_code',
  'qualification',
  'designation',
  'specialization'
};

/// Strict CSV, including quoted commas, embedded newlines, and doubled quotes.
/// Errors never contain file contents, passwords, or emails.
List<Map<String, dynamic>> parseFacultyCsv(PlatformFile file) {
  if (!file.name.toLowerCase().endsWith('.csv'))
    throw const FormatException('Choose a CSV file.');
  final bytes = file.bytes;
  if (bytes == null || bytes.isEmpty)
    throw const FormatException('The CSV file is empty or unreadable.');
  if (bytes.length > maxFacultyCsvBytes || file.size > maxFacultyCsvBytes)
    throw const FormatException('Choose a CSV file under 256 KB.');
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    throw const FormatException('Choose a valid UTF-8 CSV file.');
  }
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  if (text.contains('\u0000')) throw const FormatException('Invalid CSV text.');
  final rows = <List<String>>[];
  var row = <String>[], field = StringBuffer();
  var quoted = false, closed = false;
  void finishField() {
    row.add(field.toString());
    field = StringBuffer();
    closed = false;
  }

  void finishRow() {
    finishField();
    if (row.any((v) => v.trim().isNotEmpty)) rows.add(row);
    row = <String>[];
    if (rows.length > maxFacultyCsvRows + 1)
      throw const FormatException('Choose at most 50 faculty rows.');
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
    } else if (ch == '\n' || ch == '\r') {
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
  if (rows.length < 2)
    throw const FormatException(
        'Include a header and at least one faculty row.');
  final header = rows.first.map((v) => v.trim()).toList();
  final names = header.toSet();
  if (names.length != header.length ||
      !_required.every(names.contains) ||
      names.any((v) => !_required.contains(v) && !_optional.contains(v)))
    throw const FormatException(
        'CSV headers must contain full_name, email, password and only supported optional columns.');
  final emails = <String>{};
  final values = <Map<String, dynamic>>[];
  for (var i = 1; i < rows.length; i++) {
    final r = rows[i], rowNumber = i + 1;
    if (r.length != header.length)
      throw FormatException(
          'CSV row $rowNumber has the wrong number of columns.');
    final data = <String, String>{
      for (var j = 0; j < header.length; j++) header[j]: r[j]
    };
    final name = data['full_name']!.trim(),
        email = data['email']!.trim(),
        password = data['password']!;
    if (name.isEmpty ||
        name.length > 255 ||
        studentEmailError(email, required: true) != null ||
        password.length < 8 ||
        password.length > 128)
      throw FormatException(
          'CSV row $rowNumber has invalid name, email format or password length.');
    if (!emails.add(email.toLowerCase()))
      throw FormatException(
          'CSV row $rowNumber repeats an email in this file.');
    values.add({
      'full_name': name,
      'email': email,
      'password': password,
      for (final key in _optional)
        if (data[key]?.trim().isNotEmpty == true) key: data[key]!.trim()
    });
  }
  return values;
}

/// A successful response increments the count; any exception stops the batch.
Future<int> submitFacultyRows(
    List<Map<String, dynamic>> rows,
    Future<void> Function(Map<String, dynamic>) submit,
    void Function(int) onConfirmed,
    {bool Function()? isCurrent}) async {
  var confirmed = 0;
  for (final row in rows) {
    if (isCurrent != null && !isCurrent()) break;
    try {
      await submit(row);
    } catch (_) {
      break;
    }
    confirmed++;
    onConfirmed(confirmed);
  }
  return confirmed;
}

/// No bulk endpoint: each confirmed row uses the existing authorized create
/// callback. Stops on first unconfirmed response and never retries automatically.
Future<int?> showFacultyBulkImport(BuildContext context,
        {required Future<void> Function(Map<String, dynamic>) onSubmit}) =>
    showEduFlowModal<int>(
        context: context,
        isDismissible: false,
        enableDrag: false,
        builder: (_) => _FacultyBulkImportSheet(onSubmit: onSubmit));

class _FacultyBulkImportSheet extends StatefulWidget {
  final Future<void> Function(Map<String, dynamic>) onSubmit;
  const _FacultyBulkImportSheet({required this.onSubmit});
  @override
  State<_FacultyBulkImportSheet> createState() =>
      _FacultyBulkImportSheetState();
}

class _FacultyBulkImportSheetState extends State<_FacultyBulkImportSheet> {
  List<Map<String, dynamic>> _rows = [];
  String? _fileName, _error;
  bool _picking = false,
      _confirming = false,
      _saving = false,
      _attempted = false;
  int _created = 0;
  bool get _busy => _picking || _confirming || _saving;
  void _close() {
    if (_busy) return;
    if (_attempted) {
      Navigator.pop(context, _created);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _pick() async {
    if (_busy || _attempted) return;
    setState(() => _picking = true);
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
      await Future<void>.delayed(Duration.zero);
      if (!mounted) return;
      final rows = parseFacultyCsv(file);
      setState(() {
        _fileName = file.name;
        _rows = rows;
        _error = null;
        _picking = false;
      });
    } catch (e) {
      if (mounted)
        setState(() {
          _picking = false;
          _rows = [];
          _fileName = null;
          _error = e is FormatException ? e.message : friendlyError(e);
        });
    }
  }

  Future<void> _import() async {
    if (_busy || _attempted || _rows.isEmpty) return;
    setState(() => _confirming = true);
    final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Create faculty accounts?'),
                content: Text(
                    'Create ${_rows.length} accounts one at a time. If any request fails, remaining rows will not be sent. Successful accounts remain created.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel')),
                  FilledButton.icon(
                      onPressed: () => Navigator.pop(ctx, true),
                      icon: const EduFlowIcon(Icons.person_add_outlined),
                      label: const Text('Create accounts'))
                ]));
    if (!mounted) return;
    if (confirm != true || _attempted) {
      setState(() => _confirming = false);
      return;
    }
    setState(() {
      _confirming = false;
      _saving = true;
      _attempted = true;
      _error = null;
    });
    final confirmed = await submitFacultyRows(_rows, widget.onSubmit, (count) {
      if (mounted) setState(() => _created = count);
    }, isCurrent: () => mounted);
    if (mounted)
      setState(() {
        _saving = false;
        // Once attempted, the batch cannot be resent in-place. Retain only
        // the display names/count and drop password-bearing parsed objects.
        _rows = [
          for (final row in _rows) {'full_name': row['full_name']}
        ];
        if (confirmed < _rows.length) {
          _error =
              'Row ${confirmed + 2} was not confirmed. Remaining rows were not sent. Check the faculty list before retrying to avoid duplicate accounts.';
        }
      });
  }

  @override
  Widget build(BuildContext context) {
    final body = EduFlowFormSheet(
      title: 'Import faculty CSV',
      icon: Icons.upload_file_rounded,
      error: _error,
      onClose: _close,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_picking)
          const LinearProgressIndicator(semanticsLabel: 'Reading faculty CSV'),
        Text(_fileName ??
            'Choose one UTF-8 CSV file (at most 50 rows, 256 KB).'),
        const SizedBox(height: 8),
        const Text(
            'Required columns: full_name, email, password. Optional: phone, employee_code, qualification, designation, specialization. Login passwords must be provided; they are never shown in this preview.'),
        const SizedBox(height: 12),
        if (!_attempted)
          OutlinedButton.icon(
              onPressed: _busy ? null : _pick,
              icon: const EduFlowIcon(Icons.folder_open_rounded),
              label: Text(_picking
                  ? 'Choosing…'
                  : _fileName == null
                      ? 'Choose file'
                      : 'Replace file')),
        if (_rows.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('${_rows.length} validated faculty rows',
              style: Theme.of(context).textTheme.titleSmall),
          const Text(
              'Duplicate emails in the file are rejected before submission. Existing school accounts are checked by the server.'),
          for (final row in _rows.take(5))
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text(row['full_name'].toString(),
                    maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (_rows.length > 5) Text('And ${_rows.length - 5} more'),
        ],
        if (_attempted) ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(value: _created / _rows.length),
          const SizedBox(height: 8),
          Text('$_created of ${_rows.length} accounts confirmed created.',
              semanticsLabel:
                  '$_created of ${_rows.length} accounts confirmed created'),
        ],
      ]),
      actions: [
        TextButton(
            onPressed: _busy ? null : _close,
            child: Text(_attempted ? 'Done' : 'Cancel')),
        if (!_attempted)
          FilledButton.icon(
              onPressed: _busy || _rows.isEmpty ? null : _import,
              icon: const EduFlowIcon(Icons.cloud_upload_outlined, size: 17),
              label: const Text('Review and import')),
        if (_saving)
          const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2)),
      ],
    );
    if (_attempted) {
      // System back must return confirmed count too; otherwise the caller
      // would incorrectly skip refresh after a completed/partial import.
      return PopScope<int>(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop && !_busy && mounted) Navigator.pop(context, _created);
          },
          child: body);
    }
    return EduFlowDirtyGuard(
        dirty: _rows.isNotEmpty, saving: _busy, child: body);
  }
}
