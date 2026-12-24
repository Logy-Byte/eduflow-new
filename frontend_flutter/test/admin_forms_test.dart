import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/faculty_edit_form.dart';
import 'package:eduflow_app/widgets/room_forms.dart';
import 'package:eduflow_app/widgets/campus_forms.dart';
import 'package:eduflow_app/widgets/change_password_form.dart';

Future<void> _open(
    WidgetTester tester, Future<void> Function(BuildContext) go) async {
  tester.view.physicalSize = const Size(500, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
              onPressed: () => go(context), child: const Text('open')),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  group('faculty edit', () {
    final teacher = {
      'full_name': 'Old Teacher',
      'phone': '',
      'designation': 'Head',
      'employee_code': 'EMP-1',
      'qualification': null,
      'specialization': null,
    };

    testWidgets('opens filled and has no email or password field',
        (tester) async {
      await _open(tester, (c) async {
        await showFacultyEditForm(c, teacher: teacher);
      });
      expect(find.widgetWithText(TextFormField, 'Old Teacher'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Head'), findsOneWidget);
      expect(find.text('Email'), findsNothing);
      expect(find.textContaining('assword'), findsNothing);
    });

    testWidgets('empty name is refused, a valid save returns the values',
        (tester) async {
      Map<String, dynamic>? result;
      await _open(tester, (c) async {
        result = await showFacultyEditForm(c, teacher: teacher);
      });
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Old Teacher'), '  ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter the full name'), findsOneWidget);
      await tester.enterText(
          find.widgetWithText(TextFormField, '  '), 'New Name');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(result!['full_name'], 'New Name');
      expect(result!['designation'], 'Head');
      expect(result!.containsKey('email'), false);
    });
  });

  group('rooms and campuses', () {
    testWidgets('room form refuses empty number and bad seats', (tester) async {
      Map<String, dynamic>? result;
      await _open(tester, (c) async {
        result = await showRoomForm(c);
      });
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a room number'), findsOneWidget);
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Room number or name *'), '101');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Seats *'), '0');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter 1 to 5000'), findsOneWidget);
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Seats *'), '30');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(result,
          {'room_number': '101', 'capacity': 30, 'room_type': 'classroom'});
    });

    testWidgets('rooms list shows Add room only with permission',
        (tester) async {
      await _open(tester, (c) async {
        await showRoomsPage(c,
            rooms: [], canManage: false, onAdd: (_) async => null);
      });
      expect(find.text('Add room'), findsNothing);
      expect(find.text('No rooms found.'), findsOneWidget);
    });

    testWidgets('campus form needs a name and never sends is_main true',
        (tester) async {
      Map<String, dynamic>? result;
      await _open(tester, (c) async {
        result = await showCampusForm(c);
      });
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      await tester.enterText(find.byType(TextFormField).first, 'North');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(result!['name'], 'North');
      expect(result!['is_main'], false);
    });
  });

  group('change password', () {
    test('checks', () {
      expect(checkNewPassword('', 'abcdefgh', 'abcdefgh'), isNotNull);
      expect(checkNewPassword('old-pass', 'short', 'short'), isNotNull);
      expect(
          checkNewPassword('old-pass1', 'old-pass1', 'old-pass1'), isNotNull);
      expect(checkNewPassword('old-pass1', 'new-pass-22', 'new-pass-23'),
          isNotNull);
      expect(
          checkNewPassword('old-pass1', 'new-pass-22', 'new-pass-22'), isNull);
    });

    testWidgets('dialog hides the text and shows a mismatch before any request',
        (tester) async {
      await _open(tester, (c) async {
        await showChangePassword(c);
      });
      for (final f in tester.widgetList<TextField>(find.byType(TextField))) {
        expect(f.obscureText, true);
      }
      final fields = find.byType(TextField);
      expect(fields, findsOneWidget);
      await tester.enterText(fields.at(0), 'old-pass-1');
      await tester.pumpAndSettle();
      final next = find.widgetWithText(FilledButton, 'Continue');
      expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.at(0), 'new-pass-22');
      await tester.enterText(fields.at(1), 'new-pass-23');
      await tester.pumpAndSettle();
      expect(find.text('The two new passwords do not match'), findsOneWidget);
      final save = find.widgetWithText(FilledButton, 'Change password');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
    });
  });
}
