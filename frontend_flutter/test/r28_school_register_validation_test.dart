import 'dart:convert';

import 'package:eduflow_app/screens/login_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder _field(String name) => find.byKey(ValueKey('school-register-$name'));
Finder _submit() =>
    find.widgetWithText(EduFlowPillButton, 'Register Institution  ›');

Future<void> _enter(WidgetTester t, String name, String text) async {
  final field = _field(name);
  await t.ensureVisible(field);
  await t.pumpAndSettle();
  await t.enterText(field, text);
  await t.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final width in [320.0, 1200.0]) {
    testWidgets(
        'school confirmation gates the real registration payload at $width',
        (t) async {
      t.view.physicalSize = Size(width, 840);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final requests = <Map<String, dynamic>>[];
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
          child: const MaterialApp(home: LoginScreen(startAtForm: true)),
        ));
        await t.pumpAndSettle();
        await t.tap(find.text('Register School'));
        await t.pumpAndSettle();
        expect(_field('confirm-password'), findsOneWidget);
        expect(t.widget<EduFlowPillButton>(_submit()).onPressed, isNull);

        await _enter(t, 'name', 'Fictional Academy');
        await _enter(t, 'admin-name', 'Sample Admin');
        await _enter(t, 'email', 'sample@school.example');
        await _enter(t, 'phone', '+91 90000 00000');
        await _enter(t, 'password', 'short');
        expect(find.text('Password must be at least 6 characters'),
            findsOneWidget);
        await _enter(t, 'password', 'Sample123!');
        expect(t.widget<EduFlowPillButton>(_submit()).onPressed, isNull);
        await _enter(t, 'confirm-password', 'NotSame123!');
        expect(find.text('Passwords do not match'), findsOneWidget);
        expect(t.widget<EduFlowPillButton>(_submit()).onPressed, isNull);
        expect(requests, isEmpty);

        // Each eye controls only the corresponding secret input.
        final eye = find.descendant(
            of: _field('confirm-password'),
            matching: find.byType(StudentPasswordEye));
        await t.ensureVisible(eye);
        await t.tap(eye);
        await t.pumpAndSettle();
        expect(
            t
                .widget<TextField>(find.descendant(
                    of: _field('confirm-password'),
                    matching: find.byType(TextField)))
                .obscureText,
            isFalse);
        expect(
            t
                .widget<TextField>(find.descendant(
                    of: _field('password'), matching: find.byType(TextField)))
                .obscureText,
            isTrue);
        await t.tap(eye);
        await t.pumpAndSettle();

        await _enter(t, 'confirm-password', 'Sample123!');
        expect(find.text('Passwords do not match'), findsNothing);
        expect(t.widget<EduFlowPillButton>(_submit()).onPressed, isNotNull);
        await _enter(t, 'password', 'Sample124!');
        expect(find.text('Passwords do not match'), findsOneWidget);
        expect(t.widget<EduFlowPillButton>(_submit()).onPressed, isNull);
        await _enter(t, 'confirm-password', '');
        expect(find.text('Confirm your password'), findsOneWidget);
        expect(t.widget<EduFlowPillButton>(_submit()).onPressed, isNull);
        await _enter(t, 'confirm-password', 'Sample124!');

        await t.ensureVisible(_submit());
        await t.pumpAndSettle();
        await t.tap(_submit());
        await t.pumpAndSettle();
        expect(requests, hasLength(1));
        expect(requests.single['admin_password'], 'Sample124!');
        expect(requests.single['admin_email'], 'sample@school.example');
        expect(requests.single['phone'], '+91 90000 00000');
        expect(
            requests.single.keys
                .any((key) => key.toLowerCase().contains('confirm')),
            isFalse);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
          () => MockClient((req) async {
                if (req.method == 'POST' &&
                    req.url.path.endsWith('/auth/register-school')) {
                  requests.add(
                      Map<String, dynamic>.from(jsonDecode(req.body) as Map));
                  // Reject synthetic signup after recording the contract: no account
                  // or session is created, and no network or real credential is used.
                  return http.Response(
                      '{"detail":"Synthetic registration blocked"}', 422,
                      headers: {'content-type': 'application/json'});
                }
                return http.Response('{}', 200,
                    headers: {'content-type': 'application/json'});
              }));
    });
  }
}
