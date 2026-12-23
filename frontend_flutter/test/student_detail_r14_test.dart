import 'package:eduflow_app/widgets/attendance_month_calendar.dart';
import 'dart:convert';

import 'package:eduflow_app/screens/student_detail_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:vector_graphics/vector_graphics.dart';

Future<void> _tab(WidgetTester t, String label) async {
  final tab = find.text(label);
  await t.ensureVisible(tab);
  await t.tap(tab);
  await t.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 430.0]) {
    for (final filled in [false, true]) {
      testWidgets('student actual detail at $width populated=$filled',
          (t) async {
        t.view.physicalSize = Size(width, 870);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final student = {
          'id': 4,
          'full_name': 'Ananya Rao',
          'class_id': 2,
          'class_name': 'Class 5',
          'admission_number': '2026-44',
          'parent_name': 'S. Rao',
          'parent_phone': '1234567890',
          'email': 'very-long-personal-school-email-address@example.invalid',
          'status': 'active',
        };
        final overview = {
          'student': student,
          'attendance': filled
              ? {
                  'rate_percent': 88,
                  'total_days': 8,
                  'present': 7,
                  'absent': 1,
                  'history': [
                    {'date': '2026-12-01', 'status': 'present'}
                  ]
                }
              : {},
          'fees': filled ? {'balance_due': 230} : {},
          'exams_taken': filled
              ? [
                  {
                    'exam_name': 'Term test',
                    'subject_name': 'Mathematics',
                    'marks_obtained': 42,
                    'max_marks': 50,
                    'passing_marks': 20
                  }
                ]
              : [],
          'exams_missed': filled
              ? [
                  {
                    'exam_name': 'Science quiz',
                    'subject_name': 'Science',
                    'exam_date': '2026-12-03'
                  }
                ]
              : [],
          'activity': filled
              ? [
                  {
                    'action': 'Student profile updated',
                    'created_at': '2026-12-01'
                  }
                ]
              : [],
        };
        await http.runWithClient(() async {
          await t.pumpWidget(ChangeNotifierProvider(
              create: (_) => AuthProvider(),
              child: MaterialApp(
                  theme: filled ? ThemeData.dark() : ThemeData.light(),
                  builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                          textScaler: const TextScaler.linear(1.25),
                          disableAnimations: true),
                      child: child!),
                  home: StudentDetailScreen(
                      studentId: 4,
                      title: 'Student',
                      canManage: filled,
                      classes: const [
                        {'id': 2, 'name': 'Class 5'}
                      ]))));
          await t.pumpAndSettle();
          expect(find.byKey(const ValueKey('student-profile-avatar')),
              findsOneWidget);
          expect(find.text('Ananya Rao'), findsWidgets);
          expect(find.byTooltip('Edit Student'),
              filled ? findsOneWidget : findsNothing);
          final profileScroll = find.descendant(
              of: find.byKey(const PageStorageKey('student-profile')),
              matching: find.byType(Scrollable));
          await t.scrollUntilVisible(
              find.text(
                  'very-long-personal-school-email-address@example.invalid'),
              260,
              scrollable: profileScroll);
          expect(
              find.text(
                  'very-long-personal-school-email-address@example.invalid'),
              findsOneWidget);
          await t.scrollUntilVisible(
              find.text('Parent / Guardian Contact'), 200,
              scrollable: profileScroll);
          expect(find.text('S. Rao'), findsOneWidget);
          expect(find.text('1234567890'), findsOneWidget);
          await _tab(t, 'Exams & Missed');
          if (filled) {
            expect(find.text('Science quiz · Science'), findsOneWidget);
            expect(find.text('Term test · Mathematics'), findsOneWidget);
            expect(find.text('PASS'), findsOneWidget);
          } else {
            expect(find.text('No missed exams found.'), findsOneWidget);
            expect(find.text('No exam marks recorded yet.'), findsOneWidget);
            expect(
                find.byWidgetPredicate((w) =>
                    w is VectorGraphic &&
                    w.loader is AssetBytesLoader &&
                    (w.loader as AssetBytesLoader)
                        .assetName
                        .startsWith('assets/illustrations/student/')),
                findsNWidgets(2));
          }
          await _tab(t, 'Attendance');
          expect(find.text('Attendance Summary'), findsOneWidget);
          if (filled) {
            expect(find.text('88%'), findsOneWidget);
            expect(find.byType(AttendanceMonthCalendar), findsOneWidget);
          } else {
            expect(find.text('No attendance records yet.'), findsOneWidget);
            expect(find.text('0%'), findsNothing);
          }
          await _tab(t, 'Fees & Docs');
          await t.ensureVisible(find.text('Fee Summary'));
          expect(find.text('Fee Summary'), findsOneWidget);
          await _tab(t, 'Activity');
          expect(
              find.text(filled
                  ? 'Student profile updated'
                  : 'No activity logs recorded yet.'),
              findsOneWidget);
          expect(t.takeException(), isNull);
        },
            () => MockClient((req) async => http.Response(
                jsonEncode(req.url.path.endsWith('/students/4/overview')
                    ? overview
                    : const []),
                200,
                headers: {'content-type': 'application/json'})));
      });
    }
  }
}
