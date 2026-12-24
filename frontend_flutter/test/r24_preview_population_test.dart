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
  test(
      'new directories cross at least two ten-row pages with distinct identities',
      () async {
    for (final path in [
      '/fees/concessions',
      '/substitutions',
      '/achievements/awards',
      '/achievements/matches',
      '/campus/incidents',
      '/campus/ptm/slots',
      '/campus/surveys',
      '/transport/routes',
      '/transport/vehicles',
      '/transport/assignments',
      '/inventory/items',
      '/inventory/issues',
      '/campus/visitors',
      '/attendance/corrections?status=pending',
      '/exams/revaluations?status=pending',
      '/programmes',
      '/saved-reports',
      '/communications/logs',
      '/communications/campaigns',
      '/communications/opt-out'
    ]) {
      final list = (await data(path)) as List;
      final identities = list.map((r) => r['id']).toSet();
      expect(list.length, greaterThanOrEqualTo(20), reason: path);
      expect(identities, hasLength(list.length), reason: path);
      final pageOne = list.take(10).map((r) => r['id']).toSet();
      final pageTwo = list.skip(10).take(10).map((r) => r['id']).toSet();
      expect(pageTwo, hasLength(10), reason: path);
      expect(pageTwo.intersection(pageOne), isEmpty, reason: path);
      expect((await data(path) as List).map((r) => r['id']),
          list.map((r) => r['id']),
          reason: 'Stable page ordering for $path');
    }
    final route1 = await data('/transport/routes/1');
    final route3 = await data('/transport/routes/3');
    expect(route1['riders'], hasLength(24));
    expect(route3['stops'], hasLength(2));
    expect(route3['stops'][0]['id'], isNot(route1['stops'][0]['id']));
    final p1 = await data('/programmes/1/semesters') as List;
    final p3 = await data('/programmes/3/semesters') as List;
    expect(p1, hasLength(2));
    expect(p3, hasLength(4));
    expect(p3[0]['classes'][0]['id'], isNot(p1[0]['classes'][0]['id']));
    expect((await req('/programmes/99999/semesters')).statusCode, 404);
    final t1 = await data('/exams/students/1/transcript');
    final t5 = await data('/exams/students/5/transcript');
    expect(t1['exams'], hasLength(24));
    expect(t5['exams'], hasLength(24));
    expect(t5['student']['name'], isNot(t1['student']['name']));
    expect(t1['exams'][0]['subjects'][0]['marks_obtained'],
        isNot(t5['exams'][0]['subjects'][0]['marks_obtained']));
    expect(await data('/health/students/1'), hasLength(24));
    expect(await data('/grade-scales'), hasLength(1));
  });

  test('local communication actions and no external dispatch', () async {
    final original = (await data('/communications/campaigns') as List).length;
    final campaign = await data('/communications/campaigns',
        method: 'POST',
        body: {'name': 'QA draft', 'channel': 'email', 'category': 'general'});
    final id = campaign['id'];
    await data('/communications/campaigns/$id/status',
        method: 'POST', body: {'status': 'paused'});
    expect((await data('/communications/campaigns') as List).first['status'],
        'paused');
    expect(
        (await data('/communications/campaigns') as List).length, original + 1);
    final dnd = await data('/communications/opt-out',
        method: 'POST',
        body: {'target': 'qa-new@example.invalid', 'channel': 'all'});
    await data('/communications/opt-out/${dnd['id']}', method: 'DELETE');
    expect(
        (await data('/communications/opt-out') as List)
            .any((r) => r['id'] == dnd['id']),
        false);
    final count = (await data('/communications/logs') as List).length;
    expect(
        (await req('/communications/email/send', method: 'POST', body: {}))
            .statusCode,
        403);
    expect((await data('/communications/logs') as List).length, count);
    previewStressUseRole('faculty');
    expect(
        (await req('/communications/campaigns',
                method: 'POST', body: {'name': 'QA'}))
            .statusCode,
        403);
  });

  test('inventory and library detail actions mutate only local stock',
      () async {
    final item = await data('/inventory/items',
        method: 'POST',
        body: {'name': 'Sample test item', 'quantity': 3, 'reorder_level': 2});
    final id = item['id'];
    final issue = await data('/inventory/items/$id/issue',
        method: 'POST',
        body: {
          'quantity': 2,
          'issued_to_type': 'staff',
          'issued_to_name': 'Sample staff'
        });
    expect((await data('/inventory/items/$id'))['available'], 1);
    expect(
        (await req('/inventory/items/$id', method: 'DELETE')).statusCode, 409);
    await data('/inventory/issues/${issue['id']}/return',
        method: 'POST', body: {});
    expect((await data('/inventory/items/$id'))['available'], 3);
    await data('/inventory/items/$id', method: 'DELETE');
    expect((await req('/inventory/items/$id')).statusCode, 404);
    final book = await data('/library/books',
        method: 'POST', body: {'title': 'QA reader', 'total_copies': 2});
    final bid = book['id'];
    final student = (await data('/students') as List).first;
    final loan = await data('/library/issue', method: 'POST', body: {
      'book_id': bid,
      'user_id': student['user_id'],
      'due_date': '2027-01-10'
    });
    expect((await data('/library/books/$bid'))['available_copies'], 1);
    expect(
        (await req('/library/books/$bid', method: 'DELETE')).statusCode, 409);
    await data('/library/issues/${loan['id']}/return',
        method: 'POST', body: {'fine_amount': 0});
    expect((await data('/library/books/$bid'))['available_copies'], 2);
    await data('/library/books/$bid', method: 'DELETE');
    expect((await req('/library/books/$bid')).statusCode, 404);
  });
  test(
      'revaluation changes the actual linked grade while keeping request history',
      () async {
    final row =
        (await data('/exams/revaluations?status=pending') as List).first;
    final id = row['id'];
    final examId = row['exam_id'];
    final sid = row['student_id'];
    final subjectId = row['subject_id'];
    final grades = await data('/exams/$examId/grades?student_id=$sid') as List;
    expect(
        grades
            .firstWhere((r) => r['subject_id'] == subjectId)['marks_obtained'],
        row['old_marks']);
    await data('/exams/revaluations/$id/decide',
        method: 'POST', body: {'new_marks': 89.5, 'note': 'Sample corrected'});
    final corrected =
        await data('/exams/$examId/grades?student_id=$sid') as List;
    expect(
        corrected
            .firstWhere((r) => r['subject_id'] == subjectId)['marks_obtained'],
        89.5);
    final transcript =
        await data('/exams/students/$sid/transcript?include_unpublished=true');
    final exam =
        (transcript['exams'] as List).firstWhere((r) => r['exam_id'] == examId);
    expect(
        (exam['subjects'] as List).firstWhere(
            (r) => r['subject'] == row['subject_name'])['marks_obtained'],
        89.5);
    expect((await data('/exams/revaluations/$id'))['status'], 'approved');
    expect(
        (await req('/exams/revaluations/$id/decide',
                method: 'POST', body: {'new_marks': 90}))
            .statusCode,
        409);
  });
  test(
      'programme retirement, attendance decisions and local attendance save survive reload',
      () async {
    final p = await data('/programmes',
        method: 'POST',
        body: {'name': 'QA New programme', 'duration_semesters': 2});
    final id = p['id'];
    final semesters = await data('/programmes/$id/semesters') as List;
    expect(semesters, hasLength(2));
    expect(semesters.every((r) => (r['classes'] as List).isEmpty), true);
    await data('/programmes/$id', method: 'PUT', body: {'is_active': false});
    expect(
        (await data('/programmes') as List).any((r) => r['id'] == id), false);
    final pending =
        (await data('/attendance/corrections?status=pending') as List).first;
    final correctionId = pending['id'];
    final day = pending['att_date'];
    final sid = pending['student_id'];
    await data('/attendance/corrections/$correctionId/approve',
        method: 'POST', body: {'note': 'Sample review'});
    final corrected = await data('/attendance/class?class_id=1&date=$day');
    expect(
        (corrected as List).firstWhere((r) => r['student_id'] == sid)['status'],
        pending['new_status']);
    await data('/attendance/batch', method: 'POST', body: {
      'class_id': 1,
      'date': day,
      'attendances': [
        {'student_id': sid, 'status': 'late'}
      ]
    });
    final refreshed = await data('/attendance/class?class_id=1&date=$day');
    expect(
        (refreshed as List).firstWhere((r) => r['student_id'] == sid)['status'],
        'late');
    previewStressUseRole('parent');
    expect(
        (await req('/attendance/batch', method: 'POST', body: {})).statusCode,
        403);
  });
}
