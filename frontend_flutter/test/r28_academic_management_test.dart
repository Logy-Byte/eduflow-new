import 'package:shared_preferences/shared_preferences.dart';
import '../tool/design_preview.dart'
    show previewStressFixtureResponse, previewStressReset, previewStressUseRole;
import 'dart:convert';
import 'package:eduflow_app/screens/grade_scales_screen.dart';
import 'package:eduflow_app/screens/class_detail_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/crud_dialogs.dart';
import 'package:eduflow_app/core/tier_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  final Set<String> permissions;
  _Auth(this.permissions);
  @override
  bool hasPermission(String p) => permissions.contains(p);
}

http.Response _json(Object x) => http.Response(jsonEncode(x), 200,
    headers: {'content-type': 'application/json'});
Future<void> _mount(
    WidgetTester t, Widget child, Set<String> p, double width) async {
  t.view.physicalSize = Size(width, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(p), child: MaterialApp(home: child)));
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Finder _fields() => find.descendant(
    of: find.byType(EduFlowFormSheet), matching: find.byType(TextFormField));
void main() {
  for (final width in [390.0, 1280.0]) {
    testWidgets(
        'grade band add/edit/delete uses single full scale PUT at $width',
        (t) async {
      Map<String, dynamic> scale = {
        'id': 1,
        'name': 'School grades',
        'board': 'CBSE',
        'pass_percent': 35,
        'is_default': true,
        'bands': [
          {'grade': 'A', 'min_percent': 80, 'max_percent': 100, 'points': 10},
          {'grade': 'F', 'min_percent': 0, 'max_percent': 34, 'points': 0}
        ]
      };
      final writes = <Map<String, dynamic>>[];
      await http.runWithClient(() async {
        await _mount(t, const GradeScalesScreen(), {'exams.manage'}, width);
        await _tap(t, find.text('School grades'));
        await _tap(t, find.text('Add grade band'));
        final f = _fields();
        await t.enterText(f.at(0), 'C');
        await t.enterText(f.at(1), '35');
        await t.enterText(f.at(2), '79');
        await t.enterText(f.at(3), '6');
        await t.pumpAndSettle();
        await _tap(t, find.widgetWithText(FilledButton, 'Add band'));
        expect(writes.length, 1);
        expect(writes.last['is_default'], true);
        expect((writes.last['bands'] as List).length, 3);
        await _tap(t, find.text('School grades'));
        final editMenu = find.byTooltip('Band actions for C');
        await _tap(t, editMenu);
        await _tap(t, find.text('Edit band'));
        await t.enterText(_fields().at(0), 'B');
        await t.pumpAndSettle();
        await _tap(t, find.text('Save band'));
        expect(writes.length, 2);
        expect(
            (writes.last['bands'] as List).any((b) => b['grade'] == 'B'), true);
        await _tap(t, find.text('School grades'));
        await _tap(t, find.byTooltip('Band actions for B'));
        await _tap(t, find.text('Delete band'));
        expect(find.text('Delete this band?'), findsOneWidget);
        await _tap(t, find.text('Cancel'));
        expect(writes.length, 2);
        await _tap(t, find.byTooltip('Band actions for B'));
        await _tap(t, find.text('Delete band'));
        await _tap(t, find.widgetWithText(FilledButton, 'Delete band'));
        expect(writes.length, 3);
        expect((writes.last['bands'] as List).length, 2);
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                if (r.method == 'PUT') {
                  final body =
                      Map<String, dynamic>.from(jsonDecode(r.body) as Map);
                  writes.add(body);
                  scale = {...scale, ...body};
                  return _json(scale);
                }
                return _json([scale]);
              }));
    });
  }
  testWidgets('class subject add is scoped and full edit preserves syllabus',
      (t) async {
    final records = <Map<String, dynamic>>[
      {
        'id': 9,
        'class_id': 1,
        'class_name': 'Grade 1 - A',
        'name': 'Maths',
        'code': 'M',
        'credits': 3,
        'teacher_id': null,
        'syllabus_description': 'Full syllabus'
      }
    ];
    final writes = <http.Request>[];
    await http.runWithClient(() async {
      await _mount(t, const ClassDetailScreen(classId: 1, title: 'Grade 1 - A'),
          {'subjects.manage'}, 390);
      await _tap(t, find.text('Teachers & Subjects'));
      await _tap(t, find.text('Add subject'));
      expect(find.text('Subject color'), findsNothing);
      await t.enterText(_fields().first, 'Science');
      await t.pumpAndSettle();
      await _tap(t, find.widgetWithText(FilledButton, 'Add'));
      expect(writes.length, 1);
      expect(jsonDecode(writes.single.body)['class_id'], 1);
      expect((jsonDecode(writes.single.body) as Map).containsKey('color_key'),
          false);
      await _tap(t, find.byTooltip('Subject actions').first);
      await _tap(t, find.text('Edit subject'));
      expect(find.text('Full syllabus'), findsOneWidget);
      expect(find.text('Subject color'), findsNothing);
      await t.enterText(_fields().first, 'Maths revised');
      await t.pumpAndSettle();
      await _tap(t, find.text('Save'));
      expect(writes.length, 2);
      expect(jsonDecode(writes.last.body)['syllabus_description'],
          'Full syllabus');
      expect(jsonDecode(writes.last.body)['class_id'], 1);
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async {
              if (r.method == 'POST' || r.method == 'PUT') {
                writes.add(r);
                final body =
                    Map<String, dynamic>.from(jsonDecode(r.body) as Map);
                if (r.method == 'POST') {
                  records.add({'id': 10, ...body});
                  return _json(records.last);
                }
                records[0].addAll(body);
                return _json(records[0]);
              }
              if (r.url.path.endsWith('/overview'))
                return _json({
                  'class_info': {
                    'id': 1,
                    'name': 'Grade 1',
                    'section': 'A',
                    'capacity': 30
                  },
                  'students': [],
                  'teachers': [],
                  'subjects': records
                      .map((s) => {...s}..remove('syllabus_description'))
                      .toList(),
                  'timetable': [],
                  'overall_toppers': []
                });
              if (r.url.path.endsWith('/subjects')) return _json(records);
              return _json([]);
            }));
  });
  testWidgets(
      'paired color chips return selected palette key and automatic reset',
      (t) async {
    Map<String, dynamic>? result;
    await _mount(
        t,
        Builder(
            builder: (ctx) => Scaffold(
                body: Center(
                    child: FilledButton(
                        onPressed: () async {
                          result = await showSubjectForm(ctx, initial: {
                            'name': 'Maths',
                            'credits': 3,
                            'color_key': 'teal'
                          });
                        },
                        child: const Text('Open'))))),
        {},
        1280);
    await _tap(t, find.text('Open'));
    expect(find.text('Subject color'), findsOneWidget);
    await _tap(t, find.text('Rose'));
    await _tap(t, find.text('Save'));
    expect(result?['color_key'], 'rose');
    expect(EduFlowColorHelper.subjectColor(1, colorKey: 'rose'),
        EduFlowColorHelper.subjectColorChoices['rose']);
    expect(EduFlowColorHelper.subjectColor(1, colorKey: 'invalid'),
        EduFlowColorHelper.subjectColor(1));
    expect(t.takeException(), isNull);
  });
  test(
      'preview fixture subject lifecycle and grade bands match protected contracts',
      () async {
    SharedPreferences.setMockInitialValues({});
    previewStressReset();
    addTearDown(previewStressReset);
    previewStressUseRole('owner');
    Future<http.Response> request(String path,
        {String method = 'GET', Object? body}) {
      final r = http.Request(
          method, Uri.parse('https://preview.example.invalid/api$path'));
      if (body != null) r.body = jsonEncode(body);
      return previewStressFixtureResponse(r);
    }

    final rows =
        jsonDecode((await request('/subjects?class_id=1')).body) as List;
    final seed = rows.first;
    expect(
        (await request('/subjects/${seed['id']}', method: 'DELETE')).statusCode,
        409);
    final teacher = jsonDecode((await request('/teachers')).body).first;
    final payload = {
      'class_id': 1,
      'name': 'Fictional subject QA',
      'credits': 2,
      'teacher_id': teacher['user_id'],
      'syllabus_description': 'Fictional syllabus'
    };
    final created = await request('/subjects', method: 'POST', body: payload);
    expect(created.statusCode, 201);
    final subject = jsonDecode(created.body);
    expect(subject['class_name'], isNotEmpty);
    expect(subject['teacher_name'], teacher['full_name']);
    final id = subject['id'];
    final updated = await request('/subjects/$id',
        method: 'PUT', body: {'credits': 4, 'color_key': 'teal'});
    expect(updated.statusCode, 200);
    expect(jsonDecode(updated.body)['color_key'], 'teal');
    final fresh =
        jsonDecode((await request('/subjects?class_id=1')).body) as List;
    expect(fresh.firstWhere((r) => r['id'] == id)['color_key'], 'teal');
    expect(
        (await request('/subjects/$id',
                method: 'PUT', body: {'color_key': 'invalid'}))
            .statusCode,
        422);
    expect(
        jsonDecode(updated.body)['syllabus_description'], 'Fictional syllabus');
    expect((await request('/subjects/$id', method: 'DELETE')).statusCode, 200);
    final scale = {
      'name': 'Fictional QA scale',
      'pass_percent': 35,
      'bands': [
        {'grade': 'A', 'min_percent': 80, 'max_percent': 100},
        {'grade': 'F', 'min_percent': 0, 'max_percent': 79}
      ]
    };
    final response =
        await request('/grade-scales', method: 'POST', body: scale);
    expect(response.statusCode, 201);
    final gid = jsonDecode(response.body)['id'];
    expect(
        (await request('/grade-scales/$gid', method: 'PUT', body: {
          ...scale,
          'bands': [
            {'grade': 'A', 'min_percent': 60, 'max_percent': 100},
            {'grade': 'B', 'min_percent': 0, 'max_percent': 70}
          ]
        }))
            .statusCode,
        422);
    final exam = await request('/exams', method: 'POST', body: {
      'name': 'Fictional new term QA',
      'exam_type': 'term',
      'start_date': '2030-01-05',
      'end_date': '2030-01-10',
    });
    expect(exam.statusCode, 201);
    final examId = jsonDecode(exam.body)['id'];
    expect(jsonDecode((await request('/exams/$examId/grades')).body), isEmpty);
    expect(
        jsonDecode((await request('/exams/$examId/schedules')).body), isEmpty);
    previewStressUseRole('student');
    expect(
        (await request('/subjects', method: 'POST', body: payload)).statusCode,
        403);
    expect(
        (await request('/grade-scales/$gid', method: 'PUT', body: scale))
            .statusCode,
        403);
  });
}
