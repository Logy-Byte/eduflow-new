import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:eduflow_app/widgets/student_registration_wizard.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';

void main() {
  test('email format only and optional parent blank', () {
    expect(studentEmailError(''), isNull);
    expect(studentEmailError('', required: true), isNotNull);
    expect(studentEmailError('missing@'), isNotNull);
    expect(studentEmailError('student@example.com'), isNull);
  });
  testWidgets(
      'registration validates, confirms password, submits once and enrolls separately',
      (t) async {
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final requests = <http.Request>[];
    final created = Completer<http.Response>();
    bool? result;
    await http.runWithClient(() async {
      await t.pumpWidget(MaterialApp(
          home: Builder(
              builder: (context) => Scaffold(
                  body: ElevatedButton(
                      onPressed: () async {
                        result = await showStudentRegistrationWizard(context,
                            classes: [
                              {'id': 5, 'name': 'Class A', 'section': 'X'}
                            ]);
                      },
                      child: const Text('Open'))))));
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      Finder field(String label) => find
          .byWidgetPredicate((w) => w is StudentFormField && w.label == label);
      Future<void> enter(String label, String value) async {
        final f = find.descendant(
            of: field(label), matching: find.byType(TextFormField));
        await t.ensureVisible(f);
        await t.enterText(f, value);
        await t.pumpAndSettle();
      }

      Finder save = find.widgetWithText(FilledButton, 'Save Student & Next');
      expect(t.widget<FilledButton>(save).onPressed, isNull);
      await enter('Student Full Name', ' Test Student ');
      await enter('Student Email', 'invalid');
      expect(find.text('Enter a valid email format'), findsOneWidget);
      await enter('Student Email', 'test@example.com');
      await enter('Initial Password', 'Pa55word!');
      await enter('Confirm Initial Password', 'incorrect');
      expect(find.text('Passwords must match'), findsOneWidget);
      expect(t.widget<FilledButton>(save).onPressed, isNull);
      await enter('Confirm Initial Password', 'Pa55word!');
      expect(t.widget<FilledButton>(save).onPressed, isNotNull);
      await t.tap(save);
      await t.pump();
      expect(requests.length, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final busy = find.widgetWithText(FilledButton, 'Saving...');
      expect(t.widget<FilledButton>(busy).onPressed, isNull);
      expect(jsonDecode(requests.first.body), {
        'full_name': 'Test Student',
        'email': 'test@example.com',
        'password': 'Pa55word!'
      });
      created.complete(http.Response(
          jsonEncode({'id': 12, 'full_name': 'Test Student'}), 200,
          headers: {'content-type': 'application/json'}));
      await t.pumpAndSettle();
      expect(find.text('Step 2: Class Enrollment'), findsOneWidget);
      final complete = find.widgetWithText(FilledButton, 'Complete Enrollment');
      await t.tap(complete);
      await t.pumpAndSettle();
      expect(requests.length, 2);
      expect(requests.last.url.path, endsWith('/students/12/enroll'));
      expect(jsonDecode(requests.last.body), {'class_id': 5});
      expect(result, true);
      await t.pump(const Duration(seconds: 4));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
        () => MockClient((request) async {
              requests.add(request);
              if (requests.length == 1) return created.future;
              return http.Response('{}', 200,
                  headers: {'content-type': 'application/json'});
            }));
  });
}
