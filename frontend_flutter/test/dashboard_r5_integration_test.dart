import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/dashboard_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/dashboard_class_trend.dart';
import 'package:eduflow_app/widgets/dashboard_network_map.dart';
import 'package:eduflow_app/core/tier_theme.dart';

void main() {
  test('class trend ignores missing or malformed observations', () {
    final result = AttendanceTrendPoint.parse({
      'attendance': {
        'recent_dates': [
          {'date': '2026-12-20', 'present': 3, 'absent': 2, 'late': 1},
          {'date': '2026-12-18', 'present': 4, 'absent': 1, 'late': 0},
          {'date': '2026-12-19', 'present': 4, 'absent': null, 'late': 0},
        ]
      }
    });
    expect(result.length, 2);
    expect(result.first.date.day, 18);
    expect(result.last.present, 3);
  });
  testWidgets('class trend auto-loads first class and renders actual counts',
      (t) async {
    t.view.physicalSize = const Size(320, 820);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final paths = <String>[];
    await http.runWithClient(() async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: DashboardClassTrend(classes: [
        {'id': 4, 'name': 'Grade 4', 'section': 'A'}
      ])))));
      await t.pumpAndSettle();
      expect(paths.single, endsWith('/classes/4/overview'));
      expect(find.text('3 present'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async {
              paths.add(r.url.path);
              return http.Response(
                  jsonEncode({
                    'attendance': {
                      'recent_dates': [
                        {
                          'date': '2026-12-20',
                          'present': 3,
                          'absent': 2,
                          'late': 1
                        }
                      ]
                    }
                  }),
                  200);
            }));
  });
  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    testWidgets('network schematic fits and dispatches at $width', (t) async {
      t.view.physicalSize = Size(width, 820);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      TierLevel? selected;
      await t.pumpWidget(MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
                child: DashboardNetworkMap(
              activeTier: TierLevel.organization,
              canSelect: (_) => true,
              onTierSelected: (tier) => selected = tier,
              onDetails: () {},
            )),
          )));
      await t.pumpAndSettle();
      await t.tap(find.text('Organization'));
      expect(selected, TierLevel.organization);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('guest dashboard retains real data and quick action FAB',
      (t) async {
    t.view.physicalSize = const Size(320, 820);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final nav = <int>[];
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider(
          create: (_) => AuthProvider(),
          child: MaterialApp(home: DashboardScreen(onNavigate: nav.add))));
      await t.pumpAndSettle();
      expect(find.text('37'), findsOneWidget);
      expect(find.byTooltip('Quick actions'), findsOneWidget);
      await t.tap(find.byTooltip('Quick actions'));
      await t.pumpAndSettle();
      expect(find.text('Student Directory'), findsOneWidget);
      await t.tap(find.text('Student Directory'));
      await t.pumpAndSettle();
      expect(nav, contains(1));
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async => http.Response(
            jsonEncode({
              'kpis': {
                'total_students': 37,
                'total_teachers': 9,
                'total_classes': 4,
                'today_attendance_percent': 92
              },
              'recent_notices': [],
              'upcoming_exams': []
            }),
            200)));
  });
}
