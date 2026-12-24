import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../tool/design_preview.dart';

Future<http.Response> request(String path,
    {String method = 'GET', Object? body}) {
  final req = http.Request(
      method, Uri.parse('https://preview.example.invalid/api$path'));
  if (body != null) req.body = jsonEncode(body);
  return previewStressFixtureResponse(req);
}

Future<dynamic> data(String route,
    {String method = 'GET', Object? body}) async {
  final response = await request(route, method: method, body: body);
  expect(response.statusCode, inInclusiveRange(200, 299),
      reason: '$route: ${response.body}');
  return jsonDecode(response.body);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previewStressReset();
  });
  tearDown(previewStressReset);
  test('Low-stock filter uses current available stock and supports search',
      () async {
    final item = await data('/inventory/items', method: 'POST', body: {
      'name': 'Synthetic QA R28 stock',
      'quantity': 5,
      'reorder_level': 2
    });
    final id = item['id'];
    Future<List> filtered() async => await data(
            '/inventory/items?low_stock_only=true&search=Synthetic%20QA%20R28')
        as List;
    expect(await filtered(), isEmpty);
    final issue = await data('/inventory/items/$id/issue',
        method: 'POST',
        body: {
          'quantity': 4,
          'issued_to_type': 'staff',
          'issued_to_name': 'Sample staff'
        });
    expect((await filtered()).single['id'], id);
    await data('/inventory/issues/${issue['id']}/return',
        method: 'POST', body: {});
    expect(await filtered(), isEmpty);
    final active = await data('/inventory/issues?status=issued') as List;
    expect(active.any((r) => r['id'] == issue['id']), false);
    final history = await data('/inventory/issues?status=returned') as List;
    expect(history.any((r) => r['id'] == issue['id']), true);
    expect(
        (await request('/inventory/issues/${issue['id']}/return',
                method: 'POST', body: {}))
            .statusCode,
        409);
  });
  test(
      'Campus visitor is active, has timestamps and checkout is idempotent-safe',
      () async {
    final v = await data('/campus/visitors', method: 'POST', body: {
      'visitor_name': 'Synthetic QA visitor',
      'purpose': 'Sample visit',
      'host_name': 'Sample staff'
    });
    expect(v['status'], 'in');
    expect(DateTime.tryParse(v['check_in']), isNotNull);
    expect(v['check_out'], isNull);
    final active = await data('/campus/visitors?status=in') as List;
    expect(active.any((r) => r['id'] == v['id']), true);
    final out = await data('/campus/visitors/${v['id']}/check-out',
        method: 'POST', body: {});
    expect(out['status'], 'out');
    expect(DateTime.tryParse(out['check_out']), isNotNull);
    expect(
        (await data('/campus/visitors?status=in') as List)
            .any((r) => r['id'] == v['id']),
        false);
    expect(
        (await request('/campus/visitors/${v['id']}/check-out',
                method: 'POST', body: {}))
            .statusCode,
        409);
  });
  test('Attendance history, class date aliases and aggregate agree', () async {
    final now = DateTime.now();
    final day = now
        .subtract(Duration(days: now.weekday > 5 ? now.weekday - 5 : 0))
        .toIso8601String()
        .substring(0, 10);
    final roster =
        await data('/attendance/class?class_id=1&att_date=$day') as List;
    final recorded = roster.firstWhere((r) => r['student_id'] == 1);
    expect(recorded['date'], day);
    final history = await data(
        '/attendance/student/1/history?start_date=$day&end_date=$day');
    expect((history['records'] as List).single['status'], recorded['status']);
    await data('/attendance/batch', method: 'POST', body: {
      'att_date': day,
      'class_id': 1,
      'period': 1,
      'attendances': [
        {'student_id': 1, 'status': 'absent'}
      ]
    });
    final updated = await data(
        '/attendance/student/1/history?start_date=$day&end_date=$day');
    expect((updated['records'] as List).single['status'], 'absent');
  });
  test('Class topper and graded count derive from same results API', () async {
    final detail = await data('/classes/1/overview');
    final exam = (detail['exams'] as List).firstWhere((e) => e['exam_id'] == 2);
    final result = await data('/exams/2/results?class_id=1');
    final topper = (result['results'] as List).first;
    expect(exam['highest_scorer']['student_id'], topper['student_id']);
    expect(exam['highest_scorer']['obtained'], topper['total_obtained']);
    expect(
        (exam['subjects'] as List).every((s) => s['graded_count'] == 4), true);
    final ranking = detail['overall_toppers'] as List;
    expect(ranking.every((r) => (r['exams_count'] as int) > 0), true);
  });
  test('All timetable teacher slots are conflict-free and workload matches',
      () async {
    final rows = await data('/timetable') as List;
    final keys = rows
        .map((r) => '${r['teacher_id']}:${r['day_of_week']}:${r['start_time']}')
        .toSet();
    expect(keys.length, rows.length);
    final workload = await data('/timetable/workload') as List;
    for (final t in workload) {
      final count =
          rows.where((r) => r['teacher_id'] == t['teacher_id']).length;
      expect(t['lectures_per_week'], count);
      expect(t['weekly_hours_scheduled'], count * .75);
    }
    final leave = await data('/leaves/requests') as List;
    expect(
        leave.every((r) =>
            r['applicant_name'] != null &&
            r['total_days'] != null &&
            r['current_step'] != null &&
            r['required_steps'] != null),
        true);
    expect(
        (await data('/leaves/policies') as List)
            .every((r) => r['code'] != null),
        true);
  });
  test('Transport pickup/drop trip totals and assigned stop match', () async {
    for (final direction in ['pickup', 'drop']) {
      final trip = await data('/transport/routes/1/trip?direction=$direction');
      final riders = trip['riders'] as List;
      expect(trip['counts']['unmarked'], riders.length);
      expect(
          riders.every(
              (r) => r['stop'] == r['stop_name'] && r['status'] == 'unmarked'),
          true);
    }
  });
  test(
      'Board CSV preview rejects duplicate/non-finite marks and import preserves decimals',
      () async {
    Map body(String csv, String name) =>
        {'csv': csv, 'exam_name': name, 'board': 'CBSE'};
    const title = 'QA Board R28';
    const header = 'admission_number,subject,max_marks,marks_obtained\n';
    final invalid = body(
        '${header}QA-ADM-0001,Math,100,NaN\nQA-ADM-0001,Math,100,75\nQA-ADM-0001,Math,100,76',
        title);
    final preview =
        await data('/board-results/preview', method: 'POST', body: invalid);
    expect((preview['problems'] as List).length, 2);
    expect(
        (await request('/board-results/import', method: 'POST', body: invalid))
            .statusCode,
        422);
    final valid = body('${header}QA-ADM-0001,Math,100,87.5', title);
    final before = (await data('/exams') as List).length;
    expect(
        (await data('/board-results/preview',
            method: 'POST', body: valid))['would_import'],
        1);
    expect((await data('/exams') as List).length, before);
    final applied =
        await data('/board-results/import', method: 'POST', body: valid);
    expect(applied['rows_imported'], 1);
    final cards = await data('/report-cards/students/1');
    final term = (cards['terms'] as List).firstWhere((r) => r['name'] == title);
    expect(term['total_obtained'], 87.5);
    final unrelated = await data('/report-cards/students/5');
    expect((unrelated['terms'] as List).any((r) => r['name'] == title), false);
  });
  test('Bell schedule has a matching actual period for every timetable slot',
      () async {
    final slots = await data('/timetable') as List;
    final bell = await data('/bells/for-date');
    final periods = bell['schedule']['periods'] as List;
    for (final row in slots) {
      final period = periods
          .firstWhere((p) => p['label'] == "Period ${row['period_number']}");
      expect(row['start_time'], period['start']);
      expect(row['end_time'], period['end']);
    }
  });
  test(
      'Preview payroll rejects draft payment and never claims real disbursement',
      () async {
    final payslips = await data('/payroll/payslips') as List;
    final slip = payslips.firstWhere((r) => r['status'] == 'draft');
    final path = '/payroll/payslips/${slip['id']}';
    expect(
        (await request('$path/pay', method: 'POST', body: {})).statusCode, 409);
    expect((await data('$path/approve', method: 'POST', body: {}))['status'],
        'approved');
    expect(
        (await request('$path/pay',
                method: 'POST',
                body: {'payment_reference': 'QA-FAKE', 'notify_staff': true}))
            .statusCode,
        403);
    final row = (await data('/payroll/payslips') as List)
        .firstWhere((r) => r['id'] == slip['id']);
    expect(row['status'], 'approved');
  });
  test(
      'Bulk CSV refuses ambiguous class names and never fabricates imported learner history',
      () async {
    const csv =
        'full_name,email,password,class_name\nAmbiguous sample,ambiguous-r28@example.invalid,Sample-Password,Grade 1\nExact sample,exact-r28@example.invalid,Sample-Password,Grade 1 A';
    final loaded = await data('/students/bulk-import',
        method: 'POST', body: {'csv_text': csv});
    expect(loaded['imported'], 1);
    expect(loaded['skipped'], 1);
    final student = (await data('/students?search=exact-r28') as List).single;
    expect(student['class_id'], 1);
    final history = await data('/attendance/student/${student['id']}/history');
    expect(history['records'], isEmpty);
    expect((await data('/exams/2/grades?student_id=${student['id']}') as List),
        isEmpty);
  });
  test(
      'Settings drafts update canonical preview state without dispatch or payment credentials',
      () async {
    final before = await data('/institution-settings');
    expect(before['attendance_mode'], 'daily');
    final bad = await request('/institution-settings',
        method: 'PATCH',
        body: {'attendance_mode': 'period', 'payments_enabled': true});
    expect(bad.statusCode, 422);
    expect((await data('/institution-settings'))['attendance_mode'], 'daily');
    await data('/institution-settings',
        method: 'PATCH',
        body: {'attendance_mode': 'period', 'marks_visibility': 'hidden'});
    expect((await data('/institution-settings'))['attendance_mode'], 'period');
    expect((await data('/institution-settings'))['marks_visibility'], 'hidden');
    await data('/notification-matrix', method: 'PATCH', body: {
      'toggles': {'attendance': false}
    });
    final matrix = await data('/notification-matrix');
    expect(
        (matrix['actions'] as List)
            .firstWhere((row) => row['key'] == 'attendance')['enabled'],
        false);
    previewStressUseRole('student');
    final denied = await request('/institution-settings',
        method: 'PATCH', body: {'attendance_mode': 'daily'});
    expect(denied.statusCode, 403);
    previewStressReset();
    expect((await data('/institution-settings'))['attendance_mode'], 'daily');
  });
  test('Promotion preview derives actual class members and never moves them',
      () async {
    final members = await data('/students?class_id=1') as List;
    final preview = await data('/promotions/preview',
        method: 'POST', body: {'from_class_id': 1, 'to_class_id': 11});
    expect(preview['student_count'], members.length);
    expect(preview['students'], hasLength(members.length));
    expect(preview['can_commit'], false);
    final after = await data('/students?class_id=1') as List;
    expect(after.map((s) => s['id']), members.map((s) => s['id']));
    final invalid = await request('/promotions/preview',
        method: 'POST', body: {'from_class_id': 1, 'to_class_id': 1});
    expect(invalid.statusCode, 422);
  });
}
