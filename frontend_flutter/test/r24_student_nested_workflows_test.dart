import 'dart:convert';

import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/attendance_corrections_screen.dart';
import 'package:eduflow_app/screens/programmes_screen.dart';
import 'package:eduflow_app/screens/revaluations_screen.dart';
import 'package:eduflow_app/screens/transcript_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  final bool editable;
  _Auth(this.editable);
  @override
  bool hasPermission(String permission) => editable;
}

http.Response _json(Object? data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});

Future<void> _show(WidgetTester t, Widget screen, bool editable, double width,
    bool dark) async {
  await t.binding.setSurfaceSize(Size(width, 850));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
    key: UniqueKey(),
    create: (_) => _Auth(editable),
    child: MaterialApp(
      theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
      home: screen,
    ),
  ));
  await t.pumpAndSettle();
}

Future<void> _nextPage(WidgetTester t) async {
  final next = find.byTooltip('Next page');
  await t.scrollUntilVisible(next, 300,
      scrollable: find.byType(Scrollable).last);
  await t.ensureVisible(next);
  await t.pumpAndSettle();
  await t.tap(next);
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, String value) async {
  final target = find.text(value).first;
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  for (final caseData in [(320.0, true), (390.0, false)]) {
    final width = caseData.$1, dark = caseData.$2;
    testWidgets(
        'transcript enters selected student and exact exam from 25 $width',
        (t) async {
      final requests = <http.Request>[];
      final students = [
        for (var i = 1; i <= 25; i++)
          {
            'id': i,
            'full_name': 'Fictional Student $i',
            'class_name': 'Grade A'
          }
      ];
      await http.runWithClient(() async {
        await _show(t, const TranscriptScreen(), true, width, dark);
        expect(
            requests.where((r) => r.url.path.endsWith('/transcript')), isEmpty);
        expect(find.text('Fictional Student 1'), findsOneWidget);
        await _nextPage(t);
        expect(find.text('Fictional Student 21'), findsOneWidget);
        await _tap(t, 'Fictional Student 21');
        expect(find.text('Transcript'), findsOneWidget);
        expect(requests.where((r) => r.url.path.endsWith('/21/transcript')),
            hasLength(1));
        await _tap(t, 'Exam for Student 21');
        expect(find.text('Exam result'), findsOneWidget);
        expect(find.text('Marks 83 / 100'), findsOneWidget);
        expect(find.text('Edit'), findsNothing);
        expect(find.text('Delete'), findsNothing);
        await t.pageBack();
        await t.pumpAndSettle();
        await t.pageBack();
        await t.pumpAndSettle();
        expect(find.text('Fictional Student 21'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                requests.add(r);
                if (r.url.path.endsWith('/students')) return _json(students);
                if (r.url.path.endsWith('/21/transcript'))
                  return _json({
                    'student': students[20],
                    'exams': [
                      {
                        'exam': 'Exam for Student 21',
                        'published': true,
                        'result': 'pass',
                        'subjects': [
                          {
                            'subject': 'Science',
                            'marks_obtained': 83,
                            'max_marks': 100
                          }
                        ]
                      }
                    ],
                  });
                return _json([]);
              }));
    });

    testWidgets('programme page 2 detail supports edit and retire $width',
        (t) async {
      final requests = <http.Request>[];
      final programmes = [
        for (var i = 1; i <= 25; i++)
          {
            'id': i,
            'name': 'Sample Programme $i',
            'code': 'P$i',
            'degree_type': 'Degree',
            'duration_semesters': 6,
            'class_count': 1
          }
      ];
      await http.runWithClient(() async {
        await _show(t, const ProgrammesScreen(), true, width, dark);
        await _nextPage(t);
        await _tap(t, 'Sample Programme 21');
        expect(find.text('Programme details'), findsOneWidget);
        expect(find.text('Edit'), findsOneWidget);
        expect(find.text('Retire'), findsOneWidget);
        expect(find.text('Semester 1'), findsOneWidget);
        await _tap(t, 'Edit');
        expect(find.text('Edit programme'), findsOneWidget);
        await t.enterText(
            find.byType(TextFormField).first, 'Renamed Programme 21');
        await _tap(t, 'Save');
        final update = requests.singleWhere((r) => r.method == 'PUT');
        expect(update.url.path, endsWith('/programmes/21'));
        expect(jsonDecode(update.body)['name'], 'Renamed Programme 21');
        await t.pump(const Duration(seconds: 4));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                requests.add(r);
                if (r.method == 'PUT') return _json({});
                if (r.url.path.endsWith('/programmes'))
                  return _json(programmes);
                return _json([
                  {
                    'semester_number': 1,
                    'is_set_up': true,
                    'classes': [
                      {'name': 'Cohort A'}
                    ]
                  }
                ]);
              }));
    });
  }

  for (final editable in [true, false]) {
    testWidgets('review queue detail preserves actual permissions $editable',
        (t) async {
      final requests = <http.Request>[];
      final rows = [
        for (var i = 1; i <= 25; i++)
          {
            'id': i,
            'student_name': 'Review Student $i',
            'subject_name': 'Science',
            'exam_name': 'Unit',
            'old_marks': 80,
            'max_marks': 100,
            'reason': 'Fictional reason',
            'old_status': 'absent',
            'new_status': 'present',
            'att_date': '2026-12-23'
          }
      ];
      await http.runWithClient(() async {
        await _show(t, const RevaluationsScreen(), editable, 390, false);
        await _nextPage(t);
        await _tap(t, 'Review Student 21');
        expect(find.text('Revaluation request'), findsOneWidget);
        expect(find.text('Correct the mark'),
            editable ? findsOneWidget : findsNothing);
        expect(find.text('Reject'), editable ? findsOneWidget : findsNothing);
        if (editable) {
          await _tap(t, 'Correct the mark');
          expect(find.byType(TextFormField), findsWidgets);
          await _tap(t, 'Cancel');
        }
        await _show(
            t, const AttendanceCorrectionsScreen(), editable, 320, true);
        await _nextPage(t);
        await _tap(t, 'Review Student 21');
        expect(find.text('Attendance correction'), findsOneWidget);
        expect(find.text('Approve the change'),
            editable ? findsOneWidget : findsNothing);
        if (editable) {
          await _tap(t, 'Approve the change');
          expect(find.text('Approve this correction?'), findsOneWidget);
          await _tap(t, 'Cancel');
        }
        expect(requests.where((r) => r.method != 'GET'), isEmpty);
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                requests.add(r);
                return _json(rows);
              }));
    });
  }
}
