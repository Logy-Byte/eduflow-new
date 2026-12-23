import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eduflow_app/widgets/faculty_bulk_import_sheet.dart';
import 'package:eduflow_app/widgets/student_bulk_import_sheet.dart';
import '../tool/design_preview.dart';

Future<http.Response> request(String path,
    {String method = 'GET', Object? body}) {
  final r = http.Request(
      method, Uri.parse('https://sample.example.invalid/api$path'));
  if (body != null) r.body = jsonEncode(body);
  return previewStressFixtureResponse(r);
}

Future<dynamic> get(String path) async {
  final res = await request(path);
  expect(res.statusCode, 200, reason: path);
  return jsonDecode(res.body);
}

Future<List<Map<String, dynamic>>> rows(String path) async =>
    (await get(path) as List).cast<Map<String, dynamic>>();
PlatformFile fixture(String name) {
  final bytes = File('tool/qa_csv/$name').readAsBytesSync();
  return PlatformFile(name: name, size: bytes.length, bytes: bytes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previewStressReset();
  });
  tearDown(previewStressReset);
  test('100+ seeded real-screen entities and exact cross-record totals',
      () async {
    final classes = await rows('/classes'),
        students = await rows('/students'),
        teachers = await rows('/teachers'),
        subjects = await rows('/subjects'),
        slots = await rows('/timetable');
    expect(classes.length, 120);
    expect(students.length, 480);
    expect(teachers.length, 144);
    expect(subjects.length, 360);
    expect(slots.length, 1800);
    final classIds = classes.map((r) => r['id']).toSet(),
        teacherIds = teachers.map((r) => r['user_id']).toSet(),
        studentIds = students.map((r) => r['id']).toSet(),
        subjectIds = subjects.map((r) => r['id']).toSet();
    expect(classIds.length, classes.length);
    expect(studentIds.length, students.length);
    expect(teacherIds.length, teachers.length);
    for (final s in students) {
      expect(classIds,
          s.containsKey('class_id') ? contains(s['class_id']) : isNotNull);
      expect(s['email'], endsWith('@example.invalid'));
      expect(s['parent_email'], endsWith('@example.invalid'));
      expect(s['phone'], startsWith('000'));
      expect(s['dob'], isNotEmpty);
      expect(s['address'], isNotEmpty);
    }
    for (final c in classes) {
      expect(teacherIds, contains(c['class_teacher_id']));
    }
    for (final s in slots) {
      expect(classIds, contains(s['class_id']));
      expect(teacherIds, contains(s['teacher_id']));
      expect(subjectIds, contains(s['subject_id']));
    }
    for (final s in subjects) {
      expect(classIds, contains(s['class_id']));
      expect(teacherIds, contains(s['teacher_id']));
    }
    final invoices = await rows('/fees/invoices'),
        payments = await rows('/fees/payments'),
        summary = await get('/fees/summary') as Map;
    final ids = invoices.map((v) => v['id']).toSet();
    expect(
        payments.every((p) =>
            ids.contains(p['invoice_id']) &&
            studentIds.contains(p['student_id'])),
        isTrue);
    expect(summary['total_amount'],
        invoices.fold<int>(0, (sum, v) => sum + (v['total_amount'] as int)));
    expect(summary['paid_amount'],
        payments.fold<int>(0, (sum, v) => sum + (v['amount'] as int)));
    final dash = await get('/dashboard/overview') as Map;
    expect(dash['kpis']['total_students'], students.length);
    expect(dash['kpis']['total_billed'], summary['total_amount']);
    for (final path in [
      '/classes/rooms',
      '/assignments',
      '/exams',
      '/fees/structures',
      '/library/books',
      '/library/issues',
      '/notices',
      '/events',
      '/events/invitations',
      '/chat/messages',
      '/certificates',
      '/admissions/missing',
      '/promotions',
      '/staff-attendance/directory',
      '/staff-attendance',
      '/payroll/structures',
      '/payroll/payslips',
      '/leaves/requests',
      '/communications/logs',
      '/communications/campaigns',
      '/communications/opt-out'
    ]) {
      final list = await rows(path);
      expect(list.length, greaterThanOrEqualTo(100), reason: path);
    }
    final scoped = await rows('/students?class_id=120');
    expect(scoped.length, 4);
    expect(scoped.every((s) => s['class_id'] == 120), isTrue);
    final overview = await get('/students/480/overview') as Map;
    expect((overview['attendance']['history'] as List).length,
        greaterThanOrEqualTo(100));
    expect((overview['certificates'] as List), isNotEmpty);
    expect((overview['fees']['invoices'] as List), isNotEmpty);
    expect((overview['library_issues'] as List), isNotEmpty);
    expect((overview['exams_taken'] as List).length, greaterThanOrEqualTo(100));
    expect((await get('/admissions/documents/480'))['documents'], hasLength(4));
    final inv = await rows('/events/invitations');
    expect(inv.where((v) => v['invitation_type'] == 'external').length, 60);
    expect((await request('/platform/organizations')).statusCode, 403);
    previewStressUseRole('platform');
    expect((await get('/platform/organizations'))['items'], hasLength(120));
    final hierarchy = previewStressHierarchyProvider();
    expect(hierarchy.sportsRosters, hasLength(120));
    expect(hierarchy.reimbursements, hasLength(120));
    expect(hierarchy.clubEnrollments, hasLength(120));
    hierarchy.dispose();
  });
  test('synthetic learner/guardian permissions and linked records are scoped',
      () async {
    previewStressUseRole('student');
    final student = await rows('/students');
    expect(student, hasLength(1));
    expect(await rows('/fees/invoices'), hasLength(1));
    expect((await request('/students/480/overview')).statusCode, 404);
    expect((await request('/teachers')).statusCode, 403);
    previewStressUseRole('parent');
    expect(await rows('/students'), hasLength(2));
    expect(await rows('/fees/invoices'), hasLength(2));
    expect((await request('/attendance/student/480/history')).statusCode, 403);
  });
  test(
      'actual CSV frontend parsers and isolated preview import with duplicates',
      () async {
    final csv = decodeStudentCsv(fixture('students-120.csv'));
    final first = await request('/students/bulk-import',
        method: 'POST', body: {'csv_text': csv});
    expect(first.statusCode, 200);
    expect(jsonDecode(first.body)['imported'], 120);
    expect(await rows('/students'), hasLength(600));
    expect(await rows('/students?search=CSV%20Sample%20Student%20120'),
        hasLength(1));
    final again = await request('/students/bulk-import',
        method: 'POST', body: {'csv_text': csv});
    expect(jsonDecode(again.body)['skipped'], 120);
    for (var i = 1; i <= 3; i++) {
      final f = fixture('faculty-40-batch-$i.csv'), parsed = parseFacultyCsv(f);
      expect(parsed, hasLength(40));
      expect(
          parsed.every((r) =>
              r['email'].toString().endsWith('@example.invalid') &&
              r.containsKey('phone') &&
              r.containsKey('qualification')),
          isTrue);
      final count = await submitFacultyRows(parsed, (v) async {
        final res = await request('/teachers', method: 'POST', body: v);
        if (res.statusCode != 201) throw StateError('import failed');
      }, (_) {});
      expect(count, 40);
    }
    expect(await rows('/teachers'), hasLength(264));
    expect(await rows('/staff-attendance/directory'), hasLength(289));
    final duplicate = await request('/teachers',
        method: 'POST',
        body: parseFacultyCsv(fixture('faculty-40-batch-1.csv')).first);
    expect(duplicate.statusCode, 409);
    final refused = await request('/teachers', method: 'POST', body: {
      'full_name': 'Real attempt',
      'email': 'real@example.com',
      'password': 'random-password'
    });
    expect(refused.statusCode, 422);
    expect(
        (await request('/communications/email/send', method: 'POST', body: {}))
            .statusCode,
        403);
  });
  test('120 class-roster CSV rows match one real fixture class', () async {
    final csv = decodeStudentCsv(fixture('students-class-roster-120.csv'));
    final before = await rows('/students?class_id=1');
    expect(before, hasLength(4));
    final response = await request('/students/bulk-import',
        method: 'POST', body: {'csv_text': csv});
    expect(response.statusCode, 200);
    expect(jsonDecode(response.body)['imported'], 120);
    expect(jsonDecode(response.body)['skipped'], 0);
    final after = await rows('/students?class_id=1');
    expect(after, hasLength(124));
    expect(after.every((s) => s['class_id'] == 1), isTrue);
    expect(after.where((s) => s['parent_email'].toString().startsWith('roster-guardian-')), hasLength(120));
    final retry = await request('/students/bulk-import',
        method: 'POST', body: {'csv_text': csv});
    expect(jsonDecode(retry.body)['skipped'], 120);
  });
  test(
      'acknowledged clock-in/out returns matching records and rejects duplicates',
      () async {
    final before = await rows('/staff-attendance');
    final a =
        await request('/staff-attendance/check-in', method: 'POST', body: {});
    expect(a.statusCode, 200);
    final punch = jsonDecode(a.body) as Map;
    expect(punch['user_id'], 1);
    expect(punch['check_in_at'], isNotNull);
    expect(punch['check_out_at'], isNull);
    expect(
        (await request('/staff-attendance/check-in', method: 'POST', body: {}))
            .statusCode,
        409);
    final after = await rows('/staff-attendance');
    expect(after.length, before.length + 1);
    expect(after.first['check_in_at'], punch['check_in_at']);
    final out =
        await request('/staff-attendance/check-out', method: 'POST', body: {});
    expect(out.statusCode, 200);
    expect(jsonDecode(out.body)['check_out_at'], isNotNull);
    expect(
        (await request('/staff-attendance/check-out', method: 'POST', body: {}))
            .statusCode,
        409);
    previewStressUseRole('student');
    expect(
        (await request('/staff-attendance/check-in', method: 'POST', body: {}))
            .statusCode,
        403);
  });
  test('clock preview reload restores prior same-user acknowledgment',
      () async {
    SharedPreferences.setMockInitialValues(
        {'eduflow_clock_v1_1_1_1': 'in|2026-12-23T09:00:00'});
    final r = await rows('/staff-attendance');
    expect(r.first['user_id'], 1);
    expect(r.first['check_out_at'], isNull);
    expect(
        (await request('/staff-attendance/check-out', method: 'POST', body: {}))
            .statusCode,
        200);
  });
}
