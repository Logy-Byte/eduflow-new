import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/faculty_bulk_import_sheet.dart';

PlatformFile file(String s) {
  final bytes = Uint8List.fromList(utf8.encode(s));
  return PlatformFile(name: 'faculty.csv', size: bytes.length, bytes: bytes);
}

void main() {
  test('strict CSV supports quotes and trims safe fields, preserves password',
      () {
    final r = parseFacultyCsv(file(
        '\uFEFFfull_name,email,password,designation\r\n"Jane, Doe", jane@example.com ," a12345678 ","Lead ""A"""\r\n'));
    expect(r, [
      {
        'full_name': 'Jane, Doe',
        'email': 'jane@example.com',
        'password': ' a12345678 ',
        'designation': 'Lead "A"'
      }
    ]);
  });
  test(
      'reject malformed fields, missing headers, unsafe unknown header, duplicate email and oversize count',
      () {
    for (final csv in [
      'full_name,email\nA,a@b.co',
      'full_name,email,password,role\nA,a@b.co,12345678,admin',
      'full_name,email,password\nA,a@b.co,short',
      'full_name,email,password\nA,a@b.co,12345678\nB,A@B.CO,12345678',
      'full_name,email,password\n"A,a@b.co,12345678',
      'full_name,email,password\n${List.generate(51, (i) => 'A,a$i@b.co,12345678').join('\n')}',
    ]) {
      expect(() => parseFacultyCsv(file(csv)), throwsFormatException);
    }
  });
  test(
      'batch submits once per row, stops on first unconfirmed, reports confirmed count',
      () async {
    final rows = parseFacultyCsv(file(
        'full_name,email,password\nA,a@b.co,12345678\nB,b@b.co,12345678\nC,c@b.co,12345678'));
    final calls = <String>[], progress = <int>[];
    final confirmed = await submitFacultyRows(rows, (row) async {
      calls.add(row['full_name'] as String);
      if (calls.length == 2) throw StateError('synthetic failure');
    }, progress.add);
    expect(calls, ['A', 'B']);
    expect(progress, [1]);
    expect(confirmed, 1);
  });
}
