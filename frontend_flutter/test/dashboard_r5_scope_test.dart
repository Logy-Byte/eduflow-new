import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/dashboard_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

class _Parent extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  UserProfile? get user => UserProfile(
          id: 90,
          email: 'preview@example.invalid',
          fullName: 'Sample Parent',
          userType: 'parent',
          roleKey: 'parent',
          roleName: 'Parent',
          permissions: const [
            'dashboard.view',
            'students.view',
            'attendance.view',
            'assignments.view',
            'timetable.view',
            'events.view'
          ]);
  @override
  bool hasPermission(String p) => user!.permissions.contains(p);
}

void main() {
  testWidgets(
      'learner linked classes and recorded attendance are scoped at network boundary',
      (t) async {
    final requests = <Uri>[];
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _Parent(),
          child: MaterialApp(home: DashboardScreen(onNavigate: (_) {}))));
      await t.pumpAndSettle();
      final assignments =
          requests.where((u) => u.path.endsWith('/assignments')).toList();
      final timetable =
          requests.where((u) => u.path.endsWith('/timetable')).toList();
      expect(assignments.map((u) => u.queryParameters['class_id']).toSet(),
          {'1', '2'});
      expect(timetable.map((u) => u.queryParameters['class_id']).toSet(),
          {'1', '2'});
      final history = requests.where((u) => u.path.contains('/history')).single;
      expect(history.path, endsWith('/attendance/student/10/history'));
      expect(history.queryParameters['start_date'], isNotNull);
      expect(find.text('Child One · recorded rate'), findsOneWidget);
      expect(find.text('Total Students'), findsNothing);
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async {
              requests.add(r.url);
              final p = r.url.path;
              final Object result = p.endsWith('/dashboard/overview')
                  ? {
                      'kpis': {'today_attendance_percent': 99},
                      'recent_notices': [],
                      'upcoming_exams': []
                    }
                  : p.endsWith('/students')
                      ? [
                          {'id': 10, 'class_id': 1, 'full_name': 'Child One'},
                          {'id': 20, 'class_id': 2, 'full_name': 'Child Two'}
                        ]
                      : p.endsWith('/students/10/overview')
                          ? {
                              'attendance': {'rate_percent': 87}
                            }
                          : p.endsWith('/history')
                              ? {
                                  'records': [
                                    {'date': '2026-12-21', 'status': 'present'}
                                  ]
                                }
                              : <dynamic>[];
              return http.Response(jsonEncode(result), 200,
                  headers: {'content-type': 'application/json'});
            }));
  });
  for (final wide in [600.0, 900.0, 1920.0]) {
    for (final dark in [false, true]) {
      testWidgets('integrated dashboard $wide ${dark ? 'dark' : 'light'}',
          (t) async {
        t.view.physicalSize = Size(wide, 900);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await http.runWithClient(() async {
          await t.pumpWidget(ChangeNotifierProvider(
              create: (_) => AuthProvider(),
              child: MaterialApp(
                  theme: dark ? ThemeData.dark() : ThemeData.light(),
                  home: DashboardScreen(onNavigate: (_) {}))));
          await t.pumpAndSettle();
          expect(find.text('Your Campus Dashboard'), findsOneWidget);
          expect(find.text('37'), findsWidgets);
          expect(find.byTooltip('Quick actions'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
            () => MockClient((_) async => http.Response(
                jsonEncode({
                  'kpis': {
                    'total_students': 37,
                    'total_teachers': 10,
                    'total_classes': 5,
                    'today_attendance_percent': 90
                  },
                  'recent_notices': [],
                  'upcoming_exams': []
                }),
                200)));
      });
    }
  }
}
