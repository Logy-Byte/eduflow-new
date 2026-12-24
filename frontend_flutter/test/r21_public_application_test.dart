import 'dart:convert';
import 'package:eduflow_app/screens/public_application_screen.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets('public application stays accessible at $width dark=$dark',
          (t) async {
        t.view.physicalSize = Size(width, 850);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        Map<String, dynamic>? posted;
        await http.runWithClient(() async {
          await t.pumpWidget(MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(
                textScaler: TextScaler.linear(width == 320 ? 1.2 : 1),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: const PublicApplicationScreen(slug: 'fictional-school'),
          ));
          await t.pumpAndSettle();
          expect(find.text('Fictional school'), findsOneWidget);
          expect(find.byType(EduFlowSearchSelect<int>), findsOneWidget);
          expect(t.takeException(), isNull);
          await t.enterText(
              find.widgetWithText(TextFormField, 'Student name *'),
              'Sample student');
          final phone = find.widgetWithText(TextFormField, 'Phone number *');
          await t.ensureVisible(phone);
          await t.enterText(phone, '5551234567');
          final submit = find.text('Submit application');
          await t.ensureVisible(submit);
          await t.tap(submit);
          await t.pumpAndSettle();
          expect(posted,
              {'student_name': 'Sample student', 'phone': '5551234567'});
          expect(find.text('Application submitted'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
            () => MockClient((request) async {
                  expect(
                      request.url.path
                          .endsWith('/public/admissions/fictional-school'),
                      isTrue);
                  final Object result;
                  if (request.method == 'POST') {
                    posted = jsonDecode(request.body) as Map<String, dynamic>;
                    result = {'application_number': 'QA-001'};
                  } else {
                    result = {
                      'school': 'Fictional school',
                      'classes': [
                        {'id': 1, 'name': 'Class 8', 'section': 'A'}
                      ]
                    };
                  }
                  return http.Response(jsonEncode(result), 200,
                      headers: {'content-type': 'application/json'});
                }));
      });
    }
  }
}
