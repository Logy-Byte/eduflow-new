import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/assignments_screen.dart';
import 'package:eduflow_app/screens/exams_screen.dart';
import 'package:eduflow_app/screens/fees_screen.dart';
import 'package:eduflow_app/screens/library_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

class _AcademicAuth extends AuthProvider {
  @override
  bool hasPermission(String permission) => true;
}

Future<void> _pumpScreen(
    WidgetTester tester, Widget screen, Map<String, Object> responses,
    {bool dark = false}) async {
  tester.view.physicalSize = const Size(320, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await http.runWithClient(() async {
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _AcademicAuth(),
      child: MaterialApp(
        theme: dark
            ? ThemeData.dark(useMaterial3: true)
            : ThemeData.light(useMaterial3: true),
        home: screen,
      ),
    ));
    await tester.pumpAndSettle();
  },
      () => MockClient((request) async {
            Object data = [];
            for (final item in responses.entries) {
              if (request.url.path.endsWith(item.key)) data = item.value;
            }
            return http.Response(jsonEncode(data), 200,
                headers: {'content-type': 'application/json'});
          }));
}

void main() {
  testWidgets('320px exam actions retain schedule, results and publish',
      (t) async {
    await _pumpScreen(t, const ExamsScreen(), {
      '/exams': [
        {
          'id': 1,
          'name': 'Semester examination',
          'start_date': '2030-01-01',
          'end_date': '2030-01-10',
          'is_published': false
        }
      ]
    });
    final actions = find.byTooltip('Exam actions');
    expect(actions, findsOneWidget);
    await t.tap(actions);
    await t.pumpAndSettle();
    expect(find.text('Edit exam'), findsOneWidget);
    expect(find.text('Delete exam'), findsOneWidget);
    Navigator.of(t.element(find.text('Edit exam'))).pop();
    await t.pumpAndSettle();
    await t.tap(find.text('Semester examination'));
    await t.pumpAndSettle();
    expect(find.text('Examination details'), findsOneWidget);
    expect(find.text('Schedule & marks'), findsOneWidget);
    expect(find.text('Results'), findsOneWidget);
    expect(find.text('Publish results'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('320px dark library issue and catalog actions fit', (t) async {
    await _pumpScreen(
        t,
        const LibraryScreen(),
        {
          '/library/books': [
            {
              'id': 1,
              'title': 'Mathematics handbook',
              'author': 'A teacher',
              'available_copies': 3,
              'total_copies': 5
            }
          ]
        },
        dark: true);
    expect(find.text('Mathematics handbook'), findsOneWidget);
    expect(find.text('1 catalog entries'), findsOneWidget);
    expect(find.byTooltip('Book actions'), findsOneWidget);
    await t.tap(find.byTooltip('Book actions'));
    await t.pumpAndSettle();
    expect(find.text('Issue this book'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    Navigator.of(t.element(find.text('Issue this book'))).pop();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
  testWidgets(
      '320px fees missing summary shows unavailable, not invented balance',
      (t) async {
    await _pumpScreen(t, const FeesScreen(), {
      '/fees/summary': <String, dynamic>{},
      '/fees/invoices': <Object>[],
      '/payments/status': {'enabled': false}
    });
    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.textContaining('45000'), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('320px assignment grading retains true count and action',
      (t) async {
    await _pumpScreen(t, const AssignmentsScreen(), {
      '/assignments': [
        {
          'id': 1,
          'title': 'Mathematics homework',
          'class_name': 'Class A',
          'submissions_count': 4
        }
      ]
    });
    expect(find.text('4 submissions'), findsOneWidget);
    await t.tap(find.text('Mathematics homework'));
    await t.pumpAndSettle();
    expect(find.text('Assignment details'), findsOneWidget);
    expect(find.text('Submissions'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('View submissions'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
