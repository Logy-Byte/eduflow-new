import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:eduflow_app/screens/board_import_screen.dart';
import 'package:eduflow_app/core/save_text_file.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tool/design_preview.dart'
    show previewStressFixtureResponse, previewStressReset, previewStressUseRole;

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String _) => true;
}

class _Picker extends FilePicker {
  PlatformFile? file;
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
    expect(withData, isTrue);
    expect(allowMultiple, isFalse);
    return file == null ? null : FilePickerResult([file!]);
  }
}

PlatformFile _file(String csv, {String name = 'qa-results.csv', int? size}) {
  final bytes = Uint8List.fromList(utf8.encode(csv));
  return PlatformFile(name: name, size: size ?? bytes.length, bytes: bytes);
}

const _header = 'admission_number,subject,max_marks,marks_obtained\r\n';
const _valid = "${_header}QA-ADM-0001,Math,100,87.5\r\n";
const _invalid = "${_header}QA-ADM-0001,Math,100,101\r\n";

Future<void> _tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

void main() {
  test('board CSV validates file bounds, UTF-8 BOM, extension and binary bytes',
      () {
    expect(decodeBoardResultCsv(_file('\uFEFF$_valid')), _valid);
    for (final invalid in [
      _file(_valid, name: 'a.txt'),
      _file(_valid, size: maxBoardCsvBytes + 1),
      _file('    '),
      _file('${_header}QA-ADM-0001,Math,100,\u0000'),
      PlatformFile(name: 'bad.csv', size: 1, bytes: Uint8List.fromList([255])),
    ]) {
      expect(() => decodeBoardResultCsv(invalid), throwsFormatException);
    }
    expect(boardResultCsvTemplate.split(',').take(4),
        ['admission_number', 'subject', 'max_marks', 'marks_obtained']);
  });

  test('blank board template is saved as exact CSV via existing file saver',
      () async {
    final path =
        await saveTextFile('qa-r28-board-template.csv', boardResultCsvTemplate);
    final file = File(path);
    addTearDown(() async {
      if (await file.exists()) await file.delete();
    });
    expect(await file.readAsString(), boardResultCsvTemplate);
  });

  for (final width in [320.0, 1280.0]) {
    testWidgets(
        'board real picker → synthetic preview → reject or confirm at ${width.toInt()}px',
        (t) async {
      SharedPreferences.setMockInitialValues({});
      previewStressReset();
      previewStressUseRole('owner');
      addTearDown(previewStressReset);
      t.view.physicalSize = Size(width, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final picker = _Picker();
      FilePicker.platform = picker;
      final requests = <http.Request>[];
      final title = 'QA Widget Board R28 ${width.toInt()}';

      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Auth(),
            child: const MaterialApp(home: BoardImportScreen())));
        await t.pumpAndSettle();
        await _tap(t, find.text('Choose a result sheet'));
        final previewButton = find.widgetWithText(FilledButton, 'Preview');
        expect(t.widget<FilledButton>(previewButton).onPressed, isNull);
        final name = find.byType(TextFormField).first;
        await t.ensureVisible(name);
        await t.enterText(name, title);
        await t.pumpAndSettle();
        expect(t.widget<FilledButton>(previewButton).onPressed, isNull);

        // The button is exposed; native I/O is tested in its own real
        // async test rather than hanging the widget fake-async clock.
        expect(find.text('Download CSV template'), findsOneWidget);

        // Choose a syntactically valid CSV whose marks exceed the paper max.
        picker.file = _file(_invalid, name: 'invalid-marks.csv');
        await _tap(t, find.text('Choose CSV'));
        expect(find.text('invalid-marks.csv'), findsOneWidget);
        await _tap(t, previewButton);
        expect(find.textContaining('cannot be imported'), findsOneWidget);
        expect(find.text('Import as a published exam'), findsNothing);
        expect(
            requests.where((r) => r.url.path.endsWith('/board-results/import')),
            isEmpty);

        // A replacement file clears the old validation result.
        picker.file = _file(_valid);
        await _tap(t, find.text('invalid-marks.csv'));
        expect(find.textContaining('cannot be imported'), findsNothing);
        await _tap(t, previewButton);
        expect(find.textContaining('1 result(s) for 1 student(s)'),
            findsOneWidget);
        final publish = find.text('Import as a published exam');
        expect(publish, findsOneWidget);
        await _tap(t, publish);
        expect(find.text('Publish imported results?'), findsOneWidget);
        await _tap(t, find.text('Cancel').last);
        expect(
            requests.where((r) => r.url.path.endsWith('/board-results/import')),
            isEmpty);

        // Changing the name after preview requires another preview.
        await t.ensureVisible(name);
        await t.enterText(name, '$title edited');
        await t.pumpAndSettle();
        expect(publish, findsNothing);
        await _tap(t, previewButton);
        await _tap(t, publish);
        await _tap(t, find.text('Publish results'));
        final writes = requests
            .where((r) => r.url.path.endsWith('/board-results/import'))
            .toList();
        expect(writes, hasLength(1));
        final payload = jsonDecode(writes.single.body);
        expect(payload['csv'], _valid);
        expect(payload['exam_name'], '$title edited');
        expect(publish, findsNothing);

        expect(find.text('Enter a result name'), findsNothing,
            reason: 'successful import resets the validation state');

        // The same published name cannot be imported again.
        await t.ensureVisible(name);
        await t.enterText(name, '$title edited');
        await t.pumpAndSettle();
        picker.file = _file(_valid);
        await _tap(t, find.text('Choose CSV'));
        await _tap(t, previewButton);
        expect(find.textContaining('already exists'), findsOneWidget);
        expect(publish, findsNothing);
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                requests.add(r);
                return previewStressFixtureResponse(r);
              }));
    });
  }
}
