import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/assignments_screen.dart';
import 'package:eduflow_app/screens/exams_screen.dart';
import 'package:eduflow_app/screens/holidays_events_screen.dart';
import 'package:eduflow_app/screens/promotions_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

class _AcademicAuth extends AuthProvider {
  @override
  bool hasPermission(String permission) => true;
}

Future<void> _pump(
    WidgetTester t, Widget screen, Map<String, Object> fixture) async {
  t.view.physicalSize = const Size(320, 820);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await http.runWithClient(() async {
    await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _AcademicAuth(),
        child: MaterialApp(theme: ThemeData.dark(), home: screen)));
    await t.pumpAndSettle();
  },
      () => MockClient((r) async {
            Object data = [];
            for (final e in fixture.entries) {
              if (r.url.path.endsWith(e.key)) data = e.value;
            }
            return http.Response(jsonEncode(data), 200,
                headers: {'content-type': 'application/json'});
          }));
}

void main() {
  testWidgets(
      'assignment search intersects category and keeps submission action',
      (t) async {
    await _pump(t, const AssignmentsScreen(), {
      '/assignments': [
        {
          'id': 1,
          'title': 'English reading',
          'class_name': 'Class A',
          'submissions_count': 1
        },
        {
          'id': 2,
          'title': 'Math practice',
          'class_name': 'Class B',
          'submissions_count': 0
        },
      ]
    });
    await t.enterText(find.byType(TextField).first, 'English');
    await t.pumpAndSettle();
    expect(find.text('English reading'), findsOneWidget);
    expect(find.text('Math practice'), findsNothing);
    expect(find.text('1 submissions'), findsOneWidget);
    await t.tap(find.text('English reading'));
    await t.pumpAndSettle();
    expect(find.text('View submissions'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('examination search retains results and publish for manager',
      (t) async {
    await _pump(t, const ExamsScreen(), {
      '/exams': [
        {
          'id': 1,
          'name': 'Winter exam',
          'exam_type': 'term',
          'is_published': false,
          'start_date': '2026-12-01',
          'end_date': '2026-12-02'
        },
        {
          'id': 2,
          'name': 'Summer exam',
          'exam_type': 'final',
          'is_published': true,
          'start_date': '2026-06-01',
          'end_date': '2026-06-02'
        }
      ]
    });
    await t.enterText(find.byType(TextField).first, 'winter');
    await t.pumpAndSettle();
    expect(find.text('Winter exam'), findsOneWidget);
    expect(find.text('Summer exam'), findsNothing);
    await t.tap(find.text('Winter exam'));
    await t.pumpAndSettle();
    expect(find.text('Results'), findsOneWidget);
    expect(find.text('Publish results'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('holidays list search does not change calendar mode', (t) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    await _pump(t, const HolidaysEventsScreen(), {
      '/events': [
        {
          'id': 1,
          'title': 'Founders holiday',
          'event_type': 'holiday',
          'start_date': today,
          'all_day': true,
          'is_holiday': true
        },
        {
          'id': 2,
          'title': 'Spring holiday',
          'event_type': 'holiday',
          'start_date': today,
          'all_day': true,
          'is_holiday': true
        }
      ]
    });
    await t.tap(find.text('List'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Founders');
    await t.pumpAndSettle();
    expect(find.text('Founders holiday'), findsOneWidget);
    expect(find.text('Spring holiday'), findsNothing);
    await t.tap(find.text('Month'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('event-search')), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('promotion history filters actual student names', (t) async {
    await _pump(t, const PromotionsScreen(), {
      '/promotions': [
        {
          'student_name': 'Asha Rao',
          'promotion_type': 'transfer',
          'from_class_name': 'Grade 1',
          'to_class_name': 'Grade 2'
        },
        {
          'student_name': 'John Doe',
          'promotion_type': 'rollover',
          'from_class_name': 'Grade 2',
          'to_class_name': 'Grade 3'
        },
      ],
      '/promotions/summary': {'total_promotions': 2}
    });
    await t.ensureVisible(find.text('History'));
    await t.tap(find.text('History'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Asha');
    await t.pumpAndSettle();
    expect(find.textContaining('Asha Rao'), findsOneWidget);
    expect(find.textContaining('John Doe'), findsNothing);
    await t.tap(find.textContaining('Asha Rao'));
    await t.pumpAndSettle();
    expect(find.text('Promotion record'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
