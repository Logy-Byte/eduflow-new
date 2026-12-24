import 'dart:convert';
import 'package:eduflow_app/widgets/student_edit_form.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'package:eduflow_app/widgets/student_registration_wizard.dart';
import 'package:eduflow_app/widgets/student_personal_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import '../tool/design_preview.dart'
    show previewStressFixtureResponse, previewStressReset, previewStressUseRole;

Finder _field(String name) => find.descendant(
    of: find.byWidgetPredicate((w) => w is StudentFormField && w.label == name),
    matching: find.byType(TextFormField));

Future<void> _show(
    WidgetTester t, Future<void> Function(BuildContext) action) async {
  await t.pumpWidget(MaterialApp(
      home: Builder(
          builder: (ctx) => Scaffold(
              body: TextButton(
                  onPressed: () => action(ctx), child: const Text('Open'))))));
  await t.tap(find.text('Open'));
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _type(WidgetTester t, String name, String value) async {
  await t.ensureVisible(_field(name));
  await t.enterText(_field(name), value);
  await t.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 1280.0]) {
    testWidgets('registration and edit save personal fields at $width',
        (t) async {
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      previewStressReset();
      previewStressUseRole('owner');
      addTearDown(previewStressReset);
      final requests = <http.Request>[];
      await http.runWithClient(() async {
        await _show(t, (ctx) async {
          await showStudentRegistrationWizard(ctx, classes: []);
        });
        await _type(t, 'Student Full Name', 'Personal fields QA');
        await _type(t, 'Student Email', 'personal-fields@example.invalid');
        await _type(t, 'Initial Password', 'QAOnly-12345');
        await _type(t, 'Confirm Initial Password', 'QAOnly-12345');
        final date = find.byKey(const ValueKey('student-date-of-birth'));
        await _tap(t, date);
        expect(find.text('Choose date of birth'), findsOneWidget);
        final now = DateTime.now();
        final birth = DateTime(now.year - 12, now.month, now.day);
        await _tap(t, find.text('Choose date'));
        await _tap(t, find.byKey(const ValueKey('student-gender')));
        await _tap(t, find.text('Female').last);
        await _tap(t, find.byKey(const ValueKey('student-blood-group')));
        await _tap(t, find.text('B+').last);
        await _type(t, 'Address (optional)', 'Practice Address');
        await _tap(t, find.widgetWithText(FilledButton, 'Save Student & Next'));
        final create = requests
            .where(
                (r) => r.method == 'POST' && r.url.path.endsWith('/students'))
            .single;
        final body = jsonDecode(create.body);
        expect(body['dob'], studentDateValue(birth));
        expect(body['gender'], 'female');
        expect(body['blood_group'], 'B+');
        expect(body['address'], 'Practice Address');
        expect(body.containsKey('confirm_password'), false);
        final rowsResponse = await previewStressFixtureResponse(http.Request(
            'GET', Uri.parse('https://preview.example.invalid/api/students')));
        final rows = jsonDecode(rowsResponse.body) as List;
        final stored = Map<String, dynamic>.from(rows.firstWhere(
            (row) => row['email'] == 'personal-fields@example.invalid'));
        expect(stored['dob'], body['dob']);
        expect(stored['address'], 'Practice Address');
        // Finish the modal; a saved registration can be enrolled later.
        await _tap(t, find.text('Skip & Enroll Later'));
        Map<String, dynamic>? saved;
        await _show(t, (ctx) async {
          saved = await showStudentEditForm(ctx, student: stored, classes: [],
              onSubmit: (v) async {
            final uri = Uri.parse(
                "https://preview.example.invalid/api/students/${stored['id']}");
            final req = http.Request('PUT', uri)
              ..headers['content-type'] = 'application/json'
              ..body = jsonEncode(v);
            final res = await previewStressFixtureResponse(req);
            expect(res.statusCode, 200);
            verifyStudentAddressUpdate(v, jsonDecode(res.body));
          });
        });
        await _tap(t, date);
        final otherDay = birth.day == 1 ? 2 : 1;
        await _tap(t, find.text('$otherDay').first);
        await _tap(t, find.text('Choose date'));
        await _tap(t, find.byKey(const ValueKey('student-gender')));
        await _tap(t, find.text('Other').last);
        await _tap(t, find.byKey(const ValueKey('student-blood-group')));
        await _tap(t, find.text('O+').last);
        await _type(t, 'Address (optional)', 'Updated Practice Address');
        await _tap(t, find.widgetWithText(FilledButton, 'Save'));
        expect(saved?['dob'],
            studentDateValue(DateTime(birth.year, birth.month, otherDay)));
        expect(saved?['gender'], 'other');
        expect(saved?['blood_group'], 'O+');
        expect(saved?['address'], 'Updated Practice Address');
        final detailResponse = await previewStressFixtureResponse(http.Request(
            'GET',
            Uri.parse(
                "https://preview.example.invalid/api/students/${stored['id']}/overview")));
        final detail = jsonDecode(detailResponse.body)['student'];
        expect(detail['dob'], saved?['dob']);
        expect(detail['blood_group'], 'O+');
        expect(detail['address'], 'Updated Practice Address');
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                requests.add(r);
                return previewStressFixtureResponse(r);
              }));
    });
  }
}
