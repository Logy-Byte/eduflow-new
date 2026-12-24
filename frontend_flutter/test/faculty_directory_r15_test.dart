import 'dart:convert';

import 'package:eduflow_app/screens/teachers_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/record_feedback_motion.dart';
import 'package:eduflow_app/widgets/rounded_expandable_search.dart';
import 'package:eduflow_app/widgets/attendance_month_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _FacultyAuth extends AuthProvider {
  final bool manage;
  _FacultyAuth(this.manage);
  @override
  bool hasPermission(String permission) =>
      permission == 'teachers.manage' && manage;
}

Future<void> _tab(WidgetTester t, String label) async {
  final f = find.text(label);
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  final first = {
    'id': 4,
    'user_id': 14,
    'full_name': 'Priya Rao',
    'employee_code': 'FAC-04',
    'email': 'priya-educator@example.invalid',
    'designation': 'Senior Lecturer',
    'department_name': 'Science',
    'qualification': 'M.Sc.',
    'specialization': 'Mathematics',
    'joining_date': '2024-09-01',
    'max_weekly_hours': 24,
    'is_active': true,
  };
  final second = {
    'id': 5,
    'user_id': 15,
    'full_name': 'Ravi Kumar',
    'employee_code': 'FAC-05',
    'is_active': true,
  };
  final overview = {
    'teacher': first,
    'assigned_classes': [
      {'id': 11, 'name': 'Class 8', 'section': 'A', 'capacity': 30}
    ],
    'assigned_subjects': [
      {'id': 12, 'name': 'Mathematics', 'code': 'M08', 'class_name': 'Class 8'}
    ],
    'timetable': [
      {
        'day_of_week': 0,
        'period_number': 1,
        'subject_name': 'Mathematics',
        'class_name': 'Class 8',
        'room_number': 'B2',
        'start_time': '09:00',
        'end_time': '09:45'
      }
    ],
    'attendance': {
      'present': 45,
      'logs': [
        {'date': '2026-02-02', 'status': 'present'},
        {'date': '2025-12-01', 'status': 'late'}
      ]
    },
    'leaves': [
      {
        'leave_type': 'Personal leave',
        'start_date': '2025-12-05',
        'end_date': '2025-12-06',
        'status': 'approved'
      }
    ],
    'payslips': [
      {
        'month': '2026-01',
        'gross_salary': 12000,
        'net_salary': 11000,
        'status': 'paid'
      },
      {
        'month': '2025-12',
        'gross_salary': 11800,
        'net_salary': 10800,
        'status': 'paid'
      }
    ],
    'assignments': [
      {
        'title': 'Algebra practice',
        'class_name': 'Class 8',
        'subject_name': 'Mathematics'
      }
    ],
    'activity': [
      {'action': 'Profile updated', 'created_at': '2025-12-01'}
    ],
  };
  for (final manage in [true, false]) {
    testWidgets('faculty directory and actual two-year detail manage=$manage',
        (t) async {
      t.view.physicalSize = Size(manage ? 320 : 430, 870);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var archived = false, deleteCalls = 0;
      var conflict = true;
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _FacultyAuth(manage),
            child: MaterialApp(
                theme: manage ? ThemeData.light() : ThemeData.dark(),
                builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                        textScaler: const TextScaler.linear(1.25),
                        disableAnimations: !manage),
                    child: child!),
                home: const TeachersScreen())));
        await t.pumpAndSettle();
        expect(find.text('Priya Rao'), findsOneWidget);
        expect(find.text('Ravi Kumar'), findsOneWidget);
        expect(
            find.text('Add faculty'), manage ? findsOneWidget : findsNothing);
        expect(find.byTooltip('Import CSV'),
            manage ? findsOneWidget : findsNothing);
        final search = find.descendant(
            of: find.byType(RoundedExpandableSearch),
            matching: find.byType(TextField));
        await t.enterText(search, 'FAC-04');
        await t.pumpAndSettle();
        expect(find.text('Ravi Kumar'), findsNothing);
        await t.enterText(search, '');
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Faculty actions for Priya Rao'));
        await t.pumpAndSettle();
        expect(
            find.text('Edit faculty'), manage ? findsOneWidget : findsNothing);
        expect(find.text('Delete / archive'),
            manage ? findsOneWidget : findsNothing);
        await t.tap(find.text('Weekly schedule'));
        await t.pumpAndSettle();
        expect(find.text('Weekly Lecture Slots'), findsOneWidget);
        await t.tap(find.text('Close'));
        await t.pumpAndSettle();

        await t.tap(find.text('Priya Rao'));
        await t.pumpAndSettle();
        expect(find.byKey(const ValueKey('faculty-avatar')), findsOneWidget);
        expect(find.byTooltip('Edit Faculty'),
            manage ? findsOneWidget : findsNothing);
        await _tab(t, 'Classes & Subjects');
        expect(find.text('Class 8 · A'), findsOneWidget);
        expect(find.text('Mathematics'), findsOneWidget);
        await _tab(t, 'Timetable');
        expect(find.text('Mon'), findsOneWidget);
        expect(find.byKey(const ValueKey('faculty-weekly-timetable')),
            findsOneWidget);
        expect(find.text('P1'), findsOneWidget);
        expect(find.text('Mathematics'), findsOneWidget);
        await _tab(t, 'Attendance & Leaves');
        final vertical = find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down);
        await t.scrollUntilVisible(find.byType(AttendanceMonthCalendar), 160,
            scrollable: vertical.first);
        expect(find.text('February 2026'), findsOneWidget);
        await t.scrollUntilVisible(find.text('2026-02-02'), 160,
            scrollable: vertical.first);
        expect(find.text('2026'), findsWidgets);
        expect(find.text('2026-02-02'), findsOneWidget);
        await t.scrollUntilVisible(find.text('2025-12-01'), 160,
            scrollable: vertical.first);
        expect(find.text('2025'), findsWidgets);
        expect(find.text('2025-12-01'), findsOneWidget);
        await _tab(t, 'Payroll & Activity');
        await t.scrollUntilVisible(find.text('January 2026 payslip'), 160,
            scrollable: vertical.first);
        expect(find.text('January 2026 payslip'), findsOneWidget);
        expect(find.text('Gross: ₹12,000 · Net: ₹11,000'), findsOneWidget);
        await t.scrollUntilVisible(find.text('December 2025 payslip'), 160,
            scrollable: vertical.first);
        expect(find.text('December 2025 payslip'), findsOneWidget);
        await t.pageBack();
        await t.pumpAndSettle();
        if (manage) {
          Future<void> archive() async {
            await t.tap(find.byTooltip('Faculty actions for Ravi Kumar'));
            await t.pumpAndSettle();
            await t.tap(find.text('Delete / archive'));
            await t.pumpAndSettle();
            expect(find.textContaining('records are retained'), findsOneWidget);
            await t.tap(find.widgetWithText(FilledButton, 'Archive faculty'));
            await t.pumpAndSettle();
          }

          await archive();
          expect(deleteCalls, 1);
          expect(find.text('Ravi Kumar'), findsOneWidget);
          expect(
              t
                  .widget<RecordFeedbackMotion>(
                      find.byKey(const ValueKey('faculty-5')))
                  .removing,
              false);
          conflict = false;
          await archive();
          expect(deleteCalls, 2);
          expect(find.text('Ravi Kumar'), findsNothing);
          await t.pump(const Duration(seconds: 4)); // dismiss success toast
          await t.pumpAndSettle();
        }
        expect(t.takeException(), isNull);
      },
          () => MockClient((req) async {
                final path = req.url.path;
                if (req.method == 'DELETE' && path.endsWith('/teachers/5')) {
                  deleteCalls++;
                  if (conflict)
                    return http.Response(
                        '{"detail":"Reassign class teacher first"}', 409);
                  archived = true;
                  return http.Response('{"archived":true,"id":5}', 200);
                }
                final Object response;
                if (path.endsWith('/teachers/4/overview')) {
                  response = overview;
                } else if (path.endsWith('/teachers')) {
                  response = [first, if (!archived) second];
                } else if (path.endsWith('/timetable/workload')) {
                  response = [
                    {
                      'teacher_id': 14,
                      'weekly_hours_scheduled': 3,
                      'max_weekly_hours': 24
                    }
                  ];
                } else {
                  response = [];
                }
                return http.Response(jsonEncode(response), 200,
                    headers: {'content-type': 'application/json'});
              }));
    });
  }
}
