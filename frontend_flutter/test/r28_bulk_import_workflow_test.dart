import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:eduflow_app/core/api_service.dart';
import 'package:eduflow_app/widgets/faculty_bulk_import_sheet.dart';
import 'package:eduflow_app/widgets/student_bulk_import_sheet.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tool/design_preview.dart';

class _QueuePicker extends FilePicker {
  final List<PlatformFile?> results;
  _QueuePicker(this.results);
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    expect(type, FileType.custom);
    expect(allowedExtensions, ['csv']);
    expect(withData, true);
    expect(allowMultiple, false);
    final file = results.removeAt(0);
    return file == null ? null : FilePickerResult([file]);
  }
}

PlatformFile _disk(String name) {
  final bytes = File('tool/qa_csv/$name').readAsBytesSync();
  return PlatformFile(name: name, size: bytes.length, bytes: bytes);
}

PlatformFile _text(String value, {String name = 'qa.csv'}) {
  final bytes = Uint8List.fromList(utf8.encode(value));
  return PlatformFile(name: name, size: bytes.length, bytes: bytes);
}

Future<List> _rows(String endpoint) async {
  final r = await previewStressFixtureResponse(http.Request(
      'GET', Uri.parse('https://preview.example.invalid/api$endpoint')));
  expect(r.statusCode, 200);
  return jsonDecode(r.body) as List;
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previewStressReset();
    FilePicker.platform = _QueuePicker([]);
  });
  tearDown(() {
    FilePicker.platform = _QueuePicker([]);
    previewStressReset();
  });

  test(
      'Strict file preflight catches malformed rows, encoding and duplicate metadata',
      () {
    final p = inspectStudentCsv(_text(
        '\uFEFFfull_name,email,password,class_name,parent_email\r\n"Sample, A",a@example.invalid,Sample123,Grade 1 A,parent@example.invalid\r\n"Sample B",A@example.invalid,Sample123,Grade 1 A,\r\n'));
    final demographics = inspectStudentCsv(_text(
        'full_name,email,password,dob,gender,blood_group,address\nSample Person,p@example.invalid,Sample123,2015-01-03,female,O+,Fictional address'));
    expect(demographics.rowCount, 1);
    expect(
        () => inspectStudentCsv(
            _text('full_name,email,password\nSample,p@example.invalid,')),
        throwsFormatException);
    expect(
        () => inspectStudentCsv(_text(
            'full_name,email,password,dob\nSample,p@example.invalid,Sample123,2015-02-31')),
        throwsFormatException);
    expect(p.rowCount, 2);
    expect(p.classCount, 1);
    expect(p.duplicateEmails, 1);
    expect(p.text.startsWith('\uFEFF'), false);
    for (final invalid in [
      'full_name,email,email\nSample,a@example.invalid,b@example.invalid',
      'full_name,email\nSample,bad-email',
      'full_name,email\n"Sample",a@example.invalid,extra',
      'full_name,email\n"Sample,a@example.invalid',
      'full_name,email\n"Sample"x,a@example.invalid',
    ]) {
      expect(() => inspectStudentCsv(_text(invalid)), throwsFormatException);
    }
    final badEncoding = PlatformFile(
        name: 'bad.csv', size: 1, bytes: Uint8List.fromList([255]));
    expect(() => inspectStudentCsv(badEncoding), throwsFormatException);
    expect(() => parseFacultyCsv(badEncoding), throwsFormatException);
  });

  testWidgets(
      'Student 120-row file: cancellation, invalid CSV, explicit import, duplicate response, mobile layout',
      (t) async {
    await t.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    FilePicker.platform = _QueuePicker([
      null,
      _text('full_name,email,password\nSample,bad,Sample123'),
      _disk('students-class-roster-120.csv'),
      null,
      _disk('students-class-roster-120.csv')
    ]);
    var posts = 0;
    Map<String, dynamic>? result;
    await http.runWithClient(() async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (ctx) => FilledButton(
                      onPressed: () async {
                        result = await showStudentBulkImport(ctx);
                      },
                      child: const Text('Open import'))))));
      await _tap(t, find.text('Open import'));
      await _tap(t, find.text('Choose file'));
      expect(posts, 0);
      expect(
          t
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Import students'))
              .onPressed,
          isNull);
      await _tap(t, find.text('Choose file'));
      expect(find.textContaining('CSV row 2'), findsOneWidget);
      expect(posts, 0);
      await _tap(t, find.text('Choose file'));
      expect(find.textContaining('120 student rows'), findsWidgets);
      expect(posts, 0);
      await _tap(
          t,
          find.text(
              'Replace file')); // cancel preserves currently staged selection.
      expect(find.textContaining('120 student rows'), findsWidgets);
      await _tap(t, find.widgetWithText(FilledButton, 'Import students'));
      expect(posts, 1);
      expect(result?['imported'], 120);
      expect((await _rows('/students?class_id=1')).length, 124);
      await _tap(t, find.text('Open import'));
      await _tap(t, find.text('Choose file'));
      await _tap(t, find.widgetWithText(FilledButton, 'Import students'));
      expect(posts, 2);
      expect(result?['imported'], 0);
      expect(result?['skipped'], 120);
      expect((await _rows('/students?class_id=1')).length, 124);
      expect(t.takeException(), isNull);
    },
        () => MockClient((request) async {
              expect(request.url.path, endsWith('/students/bulk-import'));
              posts++;
              expect(jsonDecode(request.body)['csv_text'],
                  decodeStudentCsv(_disk('students-class-roster-120.csv')));
              return previewStressFixtureResponse(request);
            }));
  });

  testWidgets(
      'Faculty: three file-backed 40-row batches, review, cancellation and 120 confirmed creations on desktop',
      (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => t.binding.setSurfaceSize(null));
    FilePicker.platform = _QueuePicker([
      null,
      _text(
          'full_name,email,password\nA,a@example.invalid,Sample123\nB,A@example.invalid,Sample123'),
      for (var i = 1; i <= 3; i++) _disk('faculty-40-batch-$i.csv')
    ]);
    var posts = 0;
    int? result;
    await http.runWithClient(() async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (ctx) => FilledButton(
                      onPressed: () async {
                        result = await showFacultyBulkImport(ctx,
                            onSubmit: (row) async {
                          await ApiService().post('/teachers', row);
                        });
                      },
                      child: const Text('Open faculty import'))))));
      for (var batch = 1; batch <= 3; batch++) {
        await _tap(t, find.text('Open faculty import'));
        if (batch == 1) {
          await _tap(t, find.text('Choose file'));
          expect(posts, 0);
          await _tap(t, find.text('Choose file'));
          expect(find.text('CSV row 3 repeats an email in this file.'),
              findsOneWidget);
          expect(posts, 0);
        }
        await _tap(t, find.text('Choose file'));
        expect(find.text('40 validated faculty rows'), findsOneWidget);
        expect(posts, (batch - 1) * 40);
        await _tap(t, find.text('Review and import'));
        if (batch == 1) {
          await _tap(
              t,
              find
                  .widgetWithText(TextButton, 'Cancel')
                  .last); // back from confirmation, no writes.
          expect(posts, 0);
          await _tap(t, find.text('Review and import'));
        }
        await _tap(t, find.text('Create accounts'));
        expect(posts, batch * 40);
        expect(
            find.text('40 of 40 accounts confirmed created.'), findsOneWidget);
        await _tap(t, find.text('Done'));
        expect(result, 40);
        expect(t.takeException(), isNull);
      }
      expect((await _rows('/teachers')).length, 264);
    },
        () => MockClient((request) async {
              expect(request.url.path, endsWith('/teachers'));
              posts++;
              return previewStressFixtureResponse(request);
            }));
  });

  testWidgets(
      'Faculty stops on first unconfirmed request and never retries remaining rows',
      (t) async {
    FilePicker.platform = _QueuePicker([_disk('faculty-40-batch-1.csv')]);
    var calls = 0;
    int? result;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (ctx) => FilledButton(
                    onPressed: () async {
                      result = await showFacultyBulkImport(ctx,
                          onSubmit: (row) async {
                        calls++;
                        if (calls == 3)
                          throw StateError('synthetic response unconfirmed');
                      });
                    },
                    child: const Text('Open faculty import'))))));
    await _tap(t, find.text('Open faculty import'));
    await _tap(t, find.text('Choose file'));
    await _tap(t, find.text('Review and import'));
    await _tap(t, find.text('Create accounts'));
    expect(calls, 3);
    expect(find.textContaining('Row 4 was not confirmed'), findsOneWidget);
    expect(find.text('2 of 40 accounts confirmed created.'), findsOneWidget);
    expect(find.text('Review and import'), findsNothing);
    await _tap(t, find.text('Done'));
    expect(result, 2);
  });
  testWidgets(
      'Student duplicate warning is visible; malformed import acknowledgment stays open',
      (t) async {
    await t.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final file = _text(
        'full_name,email,class_name,password\nSample A,A@example.invalid,Grade 1 A,SamplePass123!\nSample B,a@example.invalid,Grade 1 A,SamplePass123!');
    FilePicker.platform = _QueuePicker([file]);
    var posts = 0;
    Map<String, dynamic>? result;
    await http.runWithClient(() async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (ctx) => FilledButton(
                      onPressed: () async {
                        result = await showStudentBulkImport(ctx);
                      },
                      child: const Text('Open import'))))));
      await _tap(t, find.text('Open import'));
      await _tap(t, find.text('Choose file'));
      expect(find.textContaining('1 duplicate student email row(s)'),
          findsOneWidget);
      expect(posts, 0);
      final import = find.widgetWithText(FilledButton, 'Import students');
      await t.ensureVisible(import);
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(import);
      await t.pump();
      await t.pump(const Duration(milliseconds: 350));
      expect(posts, 1);
      expect(result, isNull);
      expect(find.textContaining('import count was not confirmed'),
          findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    },
        () => MockClient((request) async {
              posts++;
              return http.Response('{}', 200,
                  headers: {'content-type': 'application/json'});
            }));
  });
}
