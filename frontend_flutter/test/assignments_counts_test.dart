import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/assignments_screen.dart';
import 'package:eduflow_app/screens/exams_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

class _Auth extends AuthProvider {
  final Set<String> perms;
  _Auth(this.perms);
  @override
  bool hasPermission(String p) => perms.contains(p);
}

Future<void> _pump(WidgetTester t, Set<String> perms,
    {double width = 390, bool dark = false, bool exam = false}) async {
  await t.binding.setSurfaceSize(Size(width, 900));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await http.runWithClient(() async {
    await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Auth(perms),
        child: MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: Scaffold(
                body:
                    exam ? const ExamsScreen() : const AssignmentsScreen()))));
    await t.pumpAndSettle();
  },
      () => MockClient((r) async => http.Response(
          exam
              ? '[{"id":1,"name":"Midterm Mathematics Exam","exam_type":"term","start_date":"2026-12-10","end_date":"2026-12-12","is_published":true}]'
              : '[{"id":1,"title":"Homework","description":"d","max_marks":20,"subject_name":"Maths","teacher_name":"T","class_name":"C","submissions_count":4}]',
          200,
          headers: {'content-type': 'application/json'})));
}

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('student detail at $width hides class-wide submission count',
        (t) async {
      await _pump(t, {'assignments.submit'}, width: width, dark: width == 320);
      expect(find.text('4 submissions'), findsNothing);
      expect(find.byTooltip('Assignment actions'), findsNothing);
      await t.tap(find.text('Homework'));
      await t.pumpAndSettle();
      expect(find.text('Assignment details'), findsOneWidget);
      expect(find.text('My work / Submit work'), findsOneWidget);
      expect(find.text('Submissions'), findsNothing);
      expect(t.takeException(), isNull);
    });
    testWidgets('grader opens read-only assignment detail at $width',
        (t) async {
      await _pump(t, {'assignments.grade'}, width: width, dark: width == 320);
      expect(find.text('4 submissions'), findsOneWidget);
      await t.tap(find.text('Homework'));
      await t.pumpAndSettle();
      expect(find.text('Submissions'), findsOneWidget);
      expect(find.text('View submissions'), findsOneWidget);
      expect(find.text('My work / Submit work'), findsNothing);
      expect(t.takeException(), isNull);
    });
    testWidgets('exam list routes to detail and protected actions at $width',
        (t) async {
      await _pump(t, {'exams.manage', 'exams.grade'},
          width: width, dark: width == 320, exam: true);
      final actions = find.byTooltip('Exam actions');
      expect(actions, findsOneWidget);
      await t.tap(actions);
      await t.pumpAndSettle();
      expect(find.text('Edit exam'), findsOneWidget);
      expect(find.text('Delete exam'), findsOneWidget);
      // Selecting the record should still open detail; close the popup first.
      Navigator.of(t.element(find.text('Edit exam'))).pop();
      await t.pumpAndSettle();
      await t.tap(find.text('Midterm Mathematics Exam'));
      await t.pumpAndSettle();
      expect(find.text('Examination details'), findsOneWidget);
      expect(find.text('Schedule & marks'), findsOneWidget);
      expect(find.text('Results'), findsOneWidget);
      expect(find.text('Report card'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
