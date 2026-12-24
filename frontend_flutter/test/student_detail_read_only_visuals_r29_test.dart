import 'dart:convert';
import 'package:eduflow_app/screens/student_detail_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

void main() {
  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    for (final reduced in [true, false]) {
      testWidgets(
          'read-only exam and attendance visuals $width reduced=$reduced',
          (t) async {
        t.view.physicalSize = Size(width, 870);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final data = {
          'student': {
            'id': 4,
            'full_name': 'Ananya Rao',
            'class_id': 2,
            'dob': '2015-12-24'
          },
          'attendance': {'rate_percent': 88, 'history': [], 'total_days': 8},
          'exams_taken': [
            {
              'exam_name': 'Term test',
              'subject_name': 'Mathematics',
              'marks_obtained': 42,
              'max_marks': 50,
              'passing_marks': 20
            },
            {
              'exam_name': 'Awaiting score',
              'subject_name': 'English',
              'marks_obtained': null,
              'max_marks': 50,
            },
          ],
          'exams_missed': [],
        };
        await http.runWithClient(() async {
          await t.pumpWidget(ChangeNotifierProvider(
              create: (_) => AuthProvider(),
              child: MaterialApp(
                  theme: reduced ? ThemeData.dark() : ThemeData.light(),
                  builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                          textScaler: const TextScaler.linear(1.3),
                          disableAnimations: reduced),
                      child: child!),
                  home: const StudentDetailScreen(
                      studentId: 4, title: 'Student', initialTab: 1))));
          await t.pumpAndSettle();
          expect(find.text('42 / 50'), findsOneWidget);
          expect(
              find.byWidgetPredicate((w) =>
                  w is Semantics &&
                  w.properties.label == 'Marks obtained' &&
                  w.properties.value == '84.0%'),
              findsOneWidget);
          expect(find.byType(LinearProgressIndicator), findsNothing);
          final examTab = find.text('Attendance');
          await t.ensureVisible(examTab);
          await t.tap(examTab);
          await t.pumpAndSettle();
          expect(find.text('88%'), findsOneWidget);
          final ring = t.widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator));
          expect(ring.value, closeTo(.88, .0001));
          expect(find.byType(LinearProgressIndicator), findsNothing);
          // The persistent desktop workspace uses a full-pane header and
          // a separately centered, width-capped read-only content body.
          final frame = t.getRect(find.byType(AppBar));
          final body = t.getRect(find.byType(TabBarView));
          expect(frame.width, width);
          if (width > 960) {
            expect(body.width, 960);
            expect(body.left, (width - 960) / 2);
          } else {
            expect(body.width, width);
          }
          final profileTab = find.text('Profile & Parent');
          await t.ensureVisible(profileTab);
          await t.tap(profileTab);
          await t.pumpAndSettle();
          final dob = find.text('Dec 24, 2015');
          await t.scrollUntilVisible(dob, 180,
              scrollable: find
                  .descendant(
                      of: find.byType(TabBarView),
                      matching: find.byType(Scrollable))
                  .last,
              maxScrolls: 15);
          await t.pumpAndSettle();
          expect(dob, findsOneWidget);
          expect(t.takeException(), isNull);
        },
            () => MockClient((req) async => http.Response(
                jsonEncode(
                    req.url.path.endsWith('/students/4/overview') ? data : []),
                200,
                headers: {'content-type': 'application/json'})));
      });
    }
  }
}
