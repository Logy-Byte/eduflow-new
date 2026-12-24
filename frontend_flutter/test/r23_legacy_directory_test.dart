import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/assignments_screen.dart';
import 'package:eduflow_app/screens/exams_screen.dart';
import 'package:eduflow_app/screens/students_screen.dart';
import 'package:eduflow_app/screens/notices_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/state/hierarchy_provider.dart';
import 'package:eduflow_app/widgets/eduflow_pull_refresh.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';
import 'package:eduflow_app/widgets/rounded_expandable_search.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String _) => true;
}

Widget _host(Widget screen, bool dark) => MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth()),
        ChangeNotifierProvider<HierarchyProvider>(
            create: (_) => HierarchyProvider()),
      ],
      child: MaterialApp(
        key: ValueKey(screen.runtimeType),
        theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
        home: screen,
      ),
    );

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'legacy search, compact menu, details and refresh $width dark=$dark',
          (t) async {
        t.view.physicalSize = Size(width, 840);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        int studentReads = 0, assignmentReads = 0;
        await http.runWithClient(() async {
          await t.pumpWidget(_host(const StudentsScreen(), dark));
          await t.pumpAndSettle();
          expect(find.byType(EduFlowPullRefresh), findsOneWidget);
          expect(studentReads, 1);
          final refresh = find.byType(EduFlowPullRefresh);
          final rect = t.getRect(refresh);
          // Drag from the top area (not through a menu or a horizontal strip).
          await t.dragFrom(
              Offset(rect.center.dx, rect.top + 8), const Offset(0, 130));
          await t.pumpAndSettle();
          expect(studentReads, 2);

          await t.pumpWidget(_host(const AssignmentsScreen(), dark));
          await t.pumpAndSettle();
          expect(assignmentReads, 1);
          expect(t.getRect(find.byType(RoundedExpandableSearch)).bottom,
              lessThan(t.getRect(find.byType(EduFlowFilterMenu<String>)).top));
          expect(t.getRect(find.byTooltip('Assignment actions')).left,
              greaterThan(t.getRect(find.text('Read chapter')).left));
          await t.tap(find.byTooltip('Assignment actions'));
          await t.pumpAndSettle();
          expect(find.text('Edit assignment'), findsOneWidget);
          expect(find.text('Delete assignment'), findsOneWidget);
          Navigator.of(t.element(find.text('Edit assignment'))).pop();
          await t.pumpAndSettle();
          await t.tap(find.text('Read chapter'));
          await t.pumpAndSettle();
          expect(find.text('Assignment details'), findsOneWidget);

          await t.pumpWidget(_host(const ExamsScreen(), dark));
          await t.pumpAndSettle();
          expect(t.getRect(find.byType(RoundedExpandableSearch)).bottom,
              lessThan(t.getRect(find.text('1 examinations')).top));
          expect(t.getRect(find.byTooltip('Exam actions')).left,
              greaterThan(t.getRect(find.text('Term exam')).left));

          await t.pumpWidget(_host(const NoticesScreen(), dark));
          await t.pumpAndSettle();
          expect(t.getRect(find.byType(RoundedExpandableSearch)).bottom,
              lessThan(t.getRect(find.byType(EduFlowFilterMenu<String>)).top));
          expect(find.text('School will be closed on Friday'), findsNothing);
          await t.tap(find.text('Holiday notice'));
          await t.pumpAndSettle();
          expect(find.text('Notice details'), findsOneWidget);
          expect(find.text('School will be closed on Friday'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
            () => MockClient((request) async {
                  Object data = [];
                  final path = request.url.path;
                  if (path.endsWith('/students')) {
                    studentReads++;
                    data = [
                      {
                        'id': 1,
                        'full_name': 'Sample Student',
                        'class_name': 'Class 1',
                        'roll_number': '12'
                      }
                    ];
                  } else if (path.endsWith('/classes')) {
                    data = [
                      {'id': 1, 'name': 'Class 1'}
                    ];
                  } else if (path.endsWith('/assignments')) {
                    assignmentReads++;
                    data = [
                      {
                        'id': 1,
                        'title': 'Read chapter',
                        'description': 'Full assignment',
                        'max_marks': 20,
                        'subject_name': 'Math',
                        'class_name': 'Class 1'
                      }
                    ];
                  } else if (path.endsWith('/exams')) {
                    data = [
                      {
                        'id': 1,
                        'name': 'Term exam',
                        'start_date': '2026-12-01',
                        'end_date': '2026-12-03',
                        'is_published': false
                      }
                    ];
                  } else if (path.endsWith('/notices')) {
                    data = [
                      {
                        'id': 1,
                        'title': 'Holiday notice',
                        'content': 'School will be closed on Friday',
                        'priority': 'normal',
                        'created_at': '2026-12-20'
                      }
                    ];
                  }
                  return http.Response(jsonEncode(data), 200,
                      headers: {'content-type': 'application/json'});
                }));
      });
    }
  }
}
