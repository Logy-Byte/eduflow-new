import 'dart:convert';

import 'package:eduflow_app/core/api_service.dart';
import 'package:eduflow_app/screens/teacher_detail_screen.dart';
import 'package:eduflow_app/screens/teachers_screen.dart';
import 'package:eduflow_app/screens/timetable_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/faculty_edit_form.dart';
import 'package:eduflow_app/widgets/faculty_form.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tool/design_preview.dart';

class _FacultyAuth extends AuthProvider {
  final bool timetable;
  _FacultyAuth([this.timetable = false]);
  @override
  bool hasPermission(String permission) =>
      permission == 'teachers.manage' ||
      permission == 'teachers.view' ||
      (timetable && permission == 'timetable.manage');
}

const references = FacultyReferenceChoices(
    departments: {1: 'STEM', 2: 'Humanities', 3: 'Commerce'},
    shifts: {1: 'Morning', 2: 'Afternoon'});

Future<http.Response> _req(String route,
    {String method = 'GET', Object? body}) async {
  final request = http.Request(
      method, Uri.parse('https://preview.example.invalid/api$route'));
  if (body != null) request.body = jsonEncode(body);
  return previewStressFixtureResponse(request);
}

Future<void> _open(WidgetTester t, Size size,
    Future<void> Function(BuildContext) onTap) async {
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(MaterialApp(
      home: Scaffold(
          body: Builder(
              builder: (ctx) => FilledButton(
                  onPressed: () => onTap(ctx),
                  child: const Text('Open faculty form'))))));
  await t.tap(find.text('Open faculty form'));
  await t.pumpAndSettle();
}

Finder _field(String label) => find.descendant(
    of: find
        .byWidgetPredicate((w) => w is StudentFormField && w.label == label),
    matching: find.byType(TextFormField));
Future<void> _enter(WidgetTester t, String label, String value) async {
  await t.ensureVisible(_field(label));
  await t.enterText(_field(label), value);
  await t.pumpAndSettle();
}

Future<void> _choose(WidgetTester t, String label, String choice) async {
  final select = find.byWidgetPredicate(
      (w) => w is EduFlowSearchSelect && w.searchTitle == label);
  await t.ensureVisible(select);
  await t.pumpAndSettle();
  await t.tap(select);
  await t.pumpAndSettle();
  await t.tap(find.text(choice).last);
  await t.pumpAndSettle();
}

Future<void> _save(WidgetTester t, String label) async {
  final button = find.widgetWithText(FilledButton, label);
  await t.ensureVisible(button);
  await t.pumpAndSettle();
  await t.tap(button);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previewStressReset();
  });
  tearDown(previewStressReset);

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets(
        'faculty create and edit actual supported fields at ${size.width}',
        (t) async {
      int? id;
      Map<String, dynamic>? submitted, updated;
      await http.runWithClient(() async {
        await _open(t, size, (ctx) async {
          await showFacultyForm(ctx, fallback: references,
              onSubmit: (body) async {
            submitted = body;
            final result = await ApiService().post('/teachers', body);
            id = result['id'];
          });
        });
        await _enter(t, 'Full name', 'QA Faculty Professional Fields');
        await _enter(t, 'Email', 'r28-faculty-fields@example.invalid');
        await _enter(t, 'First password', 'Sample-Only123');
        await _enter(t, 'Confirm first password', 'Sample-Only123');
        await _enter(t, 'Phone', '0000990000');
        await _enter(t, 'Employee code', 'QA-FAC-PROFILE');
        await _enter(t, 'Qualification', 'M.Ed');
        await _enter(t, 'Designation', 'Sample Lecturer');
        await _enter(t, 'Specialization', 'Mathematics');
        await _choose(t, 'Department', 'Humanities');
        await _choose(t, 'Shift', 'Afternoon');
        await _choose(t, 'Employment type', 'Visiting lecturer');
        await _enter(t, 'Maximum weekly hours', '0');
        expect(find.text('Enter hours greater than 0 and at most 168'),
            findsOneWidget);
        expect(
            t
                .widget<FilledButton>(find.widgetWithText(FilledButton, 'Add'))
                .onPressed,
            isNull);
        await _enter(t, 'Maximum weekly hours', '169');
        expect(
            t
                .widget<FilledButton>(find.widgetWithText(FilledButton, 'Add'))
                .onPressed,
            isNull);
        await _enter(t, 'Maximum weekly hours', '18.5');
        await _enter(t, 'Hourly rate', '-1');
        expect(find.text('Enter a non-negative amount'), findsOneWidget);
        await _enter(t, 'Hourly rate', '550.25');
        await _save(t, 'Add');
        expect(id, isNotNull);
        expect(submitted, containsPair('department_id', 2));
        expect(submitted, containsPair('shift_id', 2));
        expect(submitted, containsPair('employment_type', 'visiting_lecturer'));
        expect(submitted, containsPair('max_weekly_hours', 18.5));
        expect(submitted, containsPair('hourly_rate', 550.25));
        expect(submitted, containsPair('specialization', 'Mathematics'));
        expect(submitted!.containsKey('confirm_password'), false);
        final overview =
            jsonDecode((await _req('/teachers/$id/overview')).body);
        final teacher = Map<String, dynamic>.from(overview['teacher'] as Map);
        expect(teacher['department_name'], 'Humanities');
        expect(teacher['shift_name'], 'Afternoon');
        expect(teacher['hourly_rate'], 550.25);
        expect(teacher.containsKey('password'), false);

        await _open(t, size, (ctx) async {
          await showFacultyEditForm(ctx, teacher: teacher, fallback: references,
              onSubmit: (body) async {
            updated = body;
            await ApiService().put('/teachers/$id', body);
          });
        });
        expect(
            t.widget<TextFormField>(_field('Specialization')).controller?.text,
            'Mathematics');
        expect(_field('Email'), findsNothing);
        expect(_field('First password'), findsNothing);
        await _enter(t, 'Specialization', 'Applied mathematics');
        await _choose(t, 'Department', 'STEM');
        await _choose(t, 'Shift', 'Morning');
        await _choose(t, 'Employment type', 'Adjunct');
        await _enter(t, 'Maximum weekly hours', '18');
        await _enter(t, 'Hourly rate', '0');
        await _save(t, 'Save');
        expect(updated, containsPair('hourly_rate', 0.0));
        expect(updated!.containsKey('email'), false);
        expect(updated!.containsKey('password'), false);
        final updatedTeacher =
            jsonDecode((await _req('/teachers/$id/overview')).body)['teacher'];
        expect(updatedTeacher['specialization'], 'Applied mathematics');
        expect(updatedTeacher['department_name'], 'STEM');
        expect(updatedTeacher['shift_name'], 'Morning');
        expect(updatedTeacher['employment_type'], 'adjunct');
        expect(updatedTeacher['max_weekly_hours'], 18.0);
        expect(updatedTeacher['hourly_rate'], 0.0);
        expect(updatedTeacher['email'], 'r28-faculty-fields@example.invalid');
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _FacultyAuth(),
            child: MaterialApp(
                home: TeacherDetailScreen(
                    teacherId: id!,
                    title: 'QA Faculty Professional Fields',
                    canManage: true))));
        await t.pumpAndSettle();
        expect(t.getSize(find.byType(Scaffold)).width, size.width);
        expect(t.getSize(find.byType(TabBarView)).width,
            size.width < 960 ? size.width : 960);
        final vertical = find
            .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
            .first;
        await t.scrollUntilVisible(find.text('Hourly Rate'), 250,
            scrollable: vertical);
        expect(find.text('Hourly Rate'), findsOneWidget);
        expect(find.text('Max Weekly Hours'), findsOneWidget);
        expect(find.text('Applied mathematics'), findsOneWidget);
        expect(find.text('STEM'), findsOneWidget);
        expect(t.takeException(), isNull);
      }, () => MockClient(previewStressFixtureResponse));
    });
  }

  test(
      'fixture validates profile references and does not allow teacher-role mutations',
      () async {
    final body = {
      'full_name': 'QA Faculty',
      'email': 'profile-contract@example.invalid',
      'password': 'Sample123',
      'department_id': 99999
    };
    expect(
        (await _req('/teachers', method: 'POST', body: body)).statusCode, 422);
    expect(
        (await _req('/teachers/1', method: 'PUT', body: {'shift_id': 99999}))
            .statusCode,
        422);
    previewStressUseRole('faculty');
    expect(
        (await _req('/teachers/1',
                method: 'PUT', body: {'specialization': 'Changed'}))
            .statusCode,
        403);
    expect(
        (await _req('/teachers', method: 'POST', body: body)).statusCode, 403);
  });

  testWidgets('desktop faculty pagination follows directory and switches page',
      (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _FacultyAuth(),
          child: const MaterialApp(home: TeachersScreen())));
      await t.pumpAndSettle();
      expect(find.text('Import CSV').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Filter by Track').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Next page').hitTestable(), findsNothing);
      final vertical = find
          .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
          .first;
      Future<void> reveal(Finder button) async {
        await t.scrollUntilVisible(button, 300, scrollable: vertical);
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        expect(button.hitTestable(), findsOneWidget);
        expect(
            t
                .getRect(find.byKey(const ValueKey('pagination-navigation')))
                .right,
            closeTo(
                t.getRect(find.byKey(const ValueKey('pagination-bar'))).right,
                1));
      }

      await reveal(find.byTooltip('Next page'));
      expect(find.text('1–20 of 144'), findsOneWidget);
      await t.tap(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      await reveal(find.byTooltip('Previous page'));
      expect(find.text('21–40 of 144'), findsOneWidget);
      await t.tap(find.byTooltip('Previous page'));
      await t.pumpAndSettle();
      await reveal(find.byTooltip('Next page'));
      expect(find.text('1–20 of 144'), findsOneWidget);
      expect(t.takeException(), isNull);
    }, () => MockClient(previewStressFixtureResponse));
  });
  testWidgets(
      'faculty timetable management opens actual authorized class manager only',
      (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    var writes = 0;
    for (final allowed in [false, true]) {
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            key: ValueKey(allowed),
            create: (_) => _FacultyAuth(allowed),
            child: const MaterialApp(
                home: TeacherDetailScreen(
                    teacherId: 1, title: 'Sample faculty', canManage: true))));
        await t.pumpAndSettle();
        await t.tap(find.text('Timetable').first);
        await t.pumpAndSettle();
        expect(find.text('Manage timetable'),
            allowed ? findsOneWidget : findsNothing);
        if (allowed) {
          await t.tap(find.text('Manage timetable'));
          await t.pumpAndSettle();
          expect(find.byType(TimetableScreen), findsOneWidget);
        }
        expect(writes, 0);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump();
      },
          () => MockClient((r) async {
                if (r.method != 'GET') writes++;
                return previewStressFixtureResponse(r);
              }));
    }
  });
}
