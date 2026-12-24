import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/students_screen.dart';
import 'package:eduflow_app/screens/student_detail_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/student_bulk_import_sheet.dart';

class _Auth extends AuthProvider {
  final bool manage;
  _Auth(this.manage);
  @override
  bool hasPermission(String p) => p == 'students.manage' && manage;
}

class _Picker extends FilePicker {
  final PlatformFile file;
  _Picker(this.file);
  @override
  Future<FilePickerResult?> pickFiles(
      {String? dialogTitle,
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
      bool readSequential = false}) async {
    expect(type, FileType.custom);
    expect(allowedExtensions, ['csv']);
    expect(withData, true);
    expect(allowMultiple, false);
    return FilePickerResult([file]);
  }
}

PlatformFile _file(String csv, {String name = 'students.csv', int? size}) {
  final bytes = Uint8List.fromList(utf8.encode(csv));
  return PlatformFile(name: name, size: size ?? bytes.length, bytes: bytes);
}

const csv =
    'full_name,email,class_name,password\r\n"Sample, Student",student@example.invalid,Class 1,SampleOnly123!\r\n';
http.Response _json(Object? value) => http.Response(jsonEncode(value), 200,
    headers: {'content-type': 'application/json'});
void main() {
  test(
      'CSV decoder preserves UTF-8 quoted records and rejects unsupported files',
      () {
    expect(decodeStudentCsv(_file('\uFEFF$csv')), csv);
    for (final bad in [
      _file(csv, name: 'students.exe'),
      _file(csv, size: maxStudentCsvBytes + 1),
      _file(''),
      _file('full_name\nSample'),
      _file('full_name,email\n'),
      _file('full_name,email,class_name\nSample,a@example.invalid,Class 1'),
      _file('full_name,email\nA,\u0000')
    ]) {
      expect(() => decodeStudentCsv(bad), throwsFormatException);
    }
  });
  testWidgets(
      'CSV file picker uploads exact existing JSON only after explicit Import',
      (t) async {
    await t.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    FilePicker.platform = _Picker(_file(csv));
    var posts = 0;
    Map<String, dynamic>? result;
    await http.runWithClient(() async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (context) => FilledButton(
                      onPressed: () async {
                        result = await showStudentBulkImport(context);
                      },
                      child: const Text('Open import'))))));
      await t.tap(find.text('Open import'));
      await t.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(posts, 0);
      await t.ensureVisible(find.text('Choose file'));
      await t.pumpAndSettle();
      await t.tap(find.text('Choose file'));
      await t.pumpAndSettle();
      expect(find.text('students.csv'), findsOneWidget);
      expect(posts, 0);
      await t.tap(find.text('Import students').last);
      await t.pumpAndSettle();
      expect(posts, 1);
      expect(result?['imported'], 1);
      expect(t.takeException(), isNull);
    },
        () => MockClient((request) async {
              expect(request.method, 'POST');
              expect(request.url.path, endsWith('/students/bulk-import'));
              expect(jsonDecode(request.body), {'csv_text': csv});
              posts++;
              return _json({'imported': 1, 'skipped': 0});
            }));
  });
  for (final manage in [false, true])
    testWidgets(
        'student directory at 320px manage=$manage, details and archive permissions',
        (t) async {
      await t.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => t.binding.setSurfaceSize(null));
      var deleted = 0;
      var archived = false;
      final requests = <String>[];
      final student = {
        'id': 17,
        'full_name': 'Example Student',
        'email': 'student@example.invalid',
        'status': 'active',
        'roll_number': 'A17',
        'class_id': 1,
        'class_name': 'Class 1'
      };
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Auth(manage),
            child: const MaterialApp(home: StudentsScreen())));
        await t.pumpAndSettle();
        expect(find.text('Student directory'), findsNothing);
        expect(find.text('Example Student'), findsOneWidget);
        expect(find.text('Active'), findsNothing);
        expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
        expect(find.byTooltip('Import CSV'),
            manage ? findsOneWidget : findsNothing);
        expect(find.byTooltip('Student actions for Example Student'),
            manage ? findsOneWidget : findsNothing);
        await t.tap(find.byKey(const ValueKey('student-class-filter')));
        await t.pumpAndSettle();
        await t.tap(find.text('Class 1').last);
        await t.pumpAndSettle();
        expect(requests.any((p) => p.contains('class_id=1')), true);
        await t.tap(find.text('Example Student'));
        await t.pumpAndSettle();
        expect(find.byType(StudentDetailScreen), findsOneWidget);
        expect(requests.any((p) => p.endsWith('/students/17/overview')), true);
        await t.pageBack();
        await t.pumpAndSettle();
        if (manage) {
          await t.tap(find.byTooltip('Student actions for Example Student'));
          await t.pumpAndSettle();
          expect(find.text('Edit student'), findsOneWidget);
          await t.tap(find.text('Delete / archive'));
          await t.pumpAndSettle();
          expect(find.text('Delete / archive student?'), findsOneWidget);
          expect(deleted, 0);
          await t.tap(find.text('Cancel'));
          await t.pumpAndSettle();
          expect(deleted, 0);
          await t.tap(find.byTooltip('Student actions for Example Student'));
          await t.pumpAndSettle();
          await t.tap(find.text('Delete / archive'));
          await t.pumpAndSettle();
          await t.tap(find.text('Archive student'));
          await t.pumpAndSettle();
          expect(deleted, 1);
          expect(find.text('Archived'), findsOneWidget);
          await t.pump(const Duration(seconds: 4));
          await t.pumpAndSettle();
        } else {
          expect(deleted, 0);
        }
        expect(t.takeException(), isNull);
      },
          () => MockClient((request) async {
                requests.add(request.url.toString());
                if (request.method == 'DELETE' &&
                    request.url.path.endsWith('/students/17')) {
                  deleted++;
                  archived = true;
                  return _json(
                      {'id': 17, 'status': 'archived', 'open_invoices': 0});
                }
                if (request.url.path.endsWith('/students/17/overview'))
                  return _json(
                      {'student': student, 'attendance': {}, 'fees': {}});
                if (request.url.path.endsWith('/students'))
                  return _json([
                    {...student, 'status': archived ? 'archived' : 'active'}
                  ]);
                if (request.url.path.endsWith('/classes'))
                  return _json([
                    {'id': 1, 'name': 'Class 1'}
                  ]);
                return _json([]);
              }));
    });
}
