import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import '../tool/design_preview.dart';

Future<http.Response> req(String path,
    {String method = 'GET', Object? body}) async {
  final r = http.Request(
      method, Uri.parse('https://preview.example.invalid/api$path'));
  if (body != null) r.body = jsonEncode(body);
  return previewStressFixtureResponse(r);
}

Future<dynamic> data(String path, {String method = 'GET', Object? body}) async {
  final r = await req(path, method: method, body: body);
  expect(r.statusCode, inInclusiveRange(200, 299),
      reason: '$method $path: ${r.body}');
  return jsonDecode(r.body);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(previewStressReset);
  tearDown(previewStressReset);
  test('populated module tabs, linked first student and details', () async {
    for (final path in [
      '/bells/schedules',
      '/bells/rotations',
      '/achievements/awards',
      '/achievements/matches',
      '/campus/incidents',
      '/campus/ptm/slots',
      '/campus/surveys',
      '/api-keys',
      '/webhooks',
      '/push/devices',
      '/transport/routes',
      '/transport/vehicles',
      '/transport/assignments',
      '/hostel/blocks',
      '/inventory/items',
      '/inventory/issues',
      '/campus/visitors',
      '/attendance/corrections',
      '/grade-scales',
      '/programmes',
      '/programmes/1/semesters',
      '/exams/revaluations',
      '/saved-reports',
      '/users'
    ]) {
      expect(await data(path), isNotEmpty, reason: path);
    }
    final student = (await data('/students') as List).first;
    expect(student['id'], 1);
    expect(await data('/health/students/1'), hasLength(24));
    expect(await data('/health/students/1?kind=clinic_visit'), hasLength(15));
    expect((await data('/report-cards/students/1'))['terms'], isNotEmpty);
    final card = await data('/report-cards/students/1/data?exam_id=2');
    expect(card['subjects'], isNotEmpty);
    expect(card['grade']['grade'], isNotEmpty);
    expect(card['student']['name'], student['full_name']);
    final transcript = await data('/exams/students/1/transcript');
    expect(transcript['student']['name'], student['full_name']);
    final entries = transcript['exams'] as List;
    expect(entries, isNotEmpty);
    expect(entries.every((e) => e['exam'] is String), isTrue);
    expect(
        entries.every((e) => e['grade'] == null || e['grade'] is Map), isTrue);
    expect(entries.every((e) => ['pass', 'fail', null].contains(e['result'])),
        isTrue);
    expect(transcript['counts']['exams'], entries.length);
    expect((await data('/transport/routes/1'))['stops'], isNotEmpty);
    expect((await data('/hostel/blocks/1'))['beds_occupied'], 1);
    final today = await data('/bells/for-date');
    final periods = (today['schedule']['periods'] as List);
    expect(
        periods, hasLength(6)); // assembly + five clash-free teaching periods
    expect(periods.map((p) => p['label']), [
      'Morning assembly',
      'Period 1',
      'Period 2',
      'Period 3',
      'Period 4',
      'Period 5'
    ]);
    expect(today['rotation'], isA<Map>());
    expect((await data('/campus/surveys/1/summary'))['tally'], isNotEmpty);
  });
  test('grading lookup follows edited fictional default scale', () async {
    final original = await data('/grade-scales/default/grade?percentage=80');
    expect(original['grade'], 'A');
    final created = await data('/grade-scales', method: 'POST', body: {
      'name': 'Sample revised scale',
      'is_default': true,
      'pass_percent': 50,
      'bands': [
        {'grade': 'New', 'min_percent': 50, 'max_percent': 100, 'points': 7}
      ]
    });
    final result = await data('/grade-scales/default/grade?percentage=80');
    expect(result['grade'], 'New');
    expect(result['scale'], 'Sample revised scale');
    final noBand = await data('/grade-scales/default/grade?percentage=20');
    expect(noBand['grade'], isNull);
    expect(noBand['passed'], false);
    expect(
        (await data(
            '/grade-scales/${created['id']}/grade?percentage=80'))['points'],
        7);
    expect(
        (await data('/grade-scales') as List)
            .where((r) => r['is_default'] == true),
        hasLength(1));
  });
  test('fictional board preview/import is atomic and card PDF is offline',
      () async {
    final before = (await data('/exams') as List).length;
    final body = {
      'exam_name': 'Sample board release',
      'board': 'CBSE',
      'exam_date': '2026-12-23',
      'csv':
          'admission_number,subject,max_marks,marks_obtained\nQA-ADM-0001,Mathematics,100,87'
    };
    final preview =
        await data('/board-results/preview', method: 'POST', body: body);
    expect(preview['would_import'], 1);
    expect((await data('/exams') as List).length, before);
    final loaded =
        await data('/board-results/import', method: 'POST', body: body);
    expect(loaded['rows_imported'], 1);
    final exam = (await data('/report-cards/students/1'))['terms'][0];
    expect(exam['name'], 'Sample board release');
    expect(exam['subjects'][0]['marks_obtained'], 87);
    final pdf =
        await req('/report-cards/students/1/pdf?exam_id=${exam['exam_id']}');
    expect(pdf.statusCode, 200);
    expect(pdf.body, startsWith('%PDF-1.4'));
    expect(
        (await req('/board-results/import', method: 'POST', body: body))
            .statusCode,
        422);
  });
  test('compliance profile, balanced rollup and CSV exports', () async {
    final profile = await data('/compliance/udise/profile');
    expect(profile['board'], 'CBSE');
    expect(
        profile['classrooms_total'],
        profile['classrooms_good'] +
            profile['classrooms_minor_repair'] +
            profile['classrooms_major_repair']);
    final rollup = await data('/compliance/udise/rollup');
    expect(rollup['enrolment']['totals']['total'],
        (await data('/students') as List).length);
    expect(
        (await data('/compliance/udise/coverage'))['implemented'], isNotEmpty);
    for (final path in [
      '/compliance/udise/export',
      '/compliance/board/return?part=school',
      '/compliance/board/return?part=staff',
      '/compliance/board/return?part=enrolment'
    ]) {
      final r = await req(path);
      expect(r.statusCode, 200);
      expect(r.headers['content-type'], startsWith('text/csv'));
      expect(r.body.split('\n').length, greaterThan(2));
    }
    await data('/compliance/udise/profile',
        method: 'PUT', body: {'district': 'New sample district'});
    expect((await data('/compliance/udise/profile'))['district'],
        'New sample district');
  });
  test(
      'local create edit delete and readback, scoped roles, unknown writes blocked',
      () async {
    final newClass = await data('/classes',
        method: 'POST', body: {'name': 'Sample Test Class', 'section': 'Z'});
    final id = newClass['id'];
    await data('/classes/$id',
        method: 'PUT', body: {'name': 'Edited sample class'});
    expect(
        (await data('/classes?search=Edited%20sample%20class') as List)
            .single['id'],
        id);
    final newStudent = await data('/students', method: 'POST', body: {
      'full_name': 'Sample new learner',
      'email': 'sample-new@example.invalid',
      'password': 'example123'
    });
    final sid = newStudent['id'];
    expect(newStudent.containsKey('password'), false);
    await data('/students/$sid/enroll', method: 'POST', body: {'class_id': id});
    expect((await data('/students?class_id=$id') as List).single['id'], sid);
    await data('/students/$sid', method: 'DELETE');
    expect(await data('/students?class_id=$id'), isEmpty);
    await data('/classes/$id', method: 'DELETE');
    final award = await data('/achievements/awards',
        method: 'POST', body: {'student_id': 1, 'title': 'Sample new award'});
    expect(
        (await data('/achievements/awards') as List)
            .any((a) => a['id'] == award['id']),
        true);
    await data('/achievements/awards/${award['id']}', method: 'DELETE');
    expect(
        (await data('/achievements/awards') as List)
            .any((a) => a['id'] == award['id']),
        false);
    expect((await req('/push/send', method: 'POST', body: {})).statusCode, 403);
    previewStressUseRole('parent');
    expect((await req('/report-cards/students/480')).statusCode, 404);
    expect((await req('/health/students/1')).statusCode, 404);
    expect((await req('/classes', method: 'POST', body: {})).statusCode, 403);
  });
}
