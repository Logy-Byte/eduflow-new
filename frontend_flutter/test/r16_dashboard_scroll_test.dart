import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/dashboard_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/dashboard_campus_environment.dart';
import 'package:eduflow_app/widgets/tier_architecture_widgets.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('dashboard fast swipe keeps momentum after release $width',
        (t) async {
      t.view.physicalSize = Size(width, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider(
            create: (_) => AuthProvider(),
            child: MaterialApp(
                theme: AppConstants.lightTheme,
                home: DashboardScreen(onNavigate: (_) {}))));
        await t.pump(const Duration(milliseconds: 1500));
        final scroll = find.byKey(const PageStorageKey('dashboard-scroll'));
        final scroller = find
            .descendant(of: scroll, matching: find.byType(Scrollable))
            .first;
        final position = t.state<ScrollableState>(scroller).position;
        expect(position.maxScrollExtent, greaterThan(600));
        expect(find.byType(DashboardCampusEnvironment), findsOneWidget);
        expect(find.byType(LivePeriodAlertBanner), findsNothing);
        await t.flingFrom(Offset(width / 2, 650), const Offset(0, -310), 2200);
        final release = position.pixels;
        await t.pump(); // start ballistic simulation clock
        await t.pump(const Duration(milliseconds: 200));
        final moving = position.pixels;
        expect(moving, greaterThan(release + 5));
        await t.pump(const Duration(seconds: 2));
        expect(position.pixels, greaterThanOrEqualTo(moving));
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
          () => MockClient((r) async => http.Response(
              jsonEncode({
                'kpis': {
                  'total_students': 50,
                  'total_teachers': 6,
                  'total_classes': 7,
                  'today_attendance_percent': 94
                },
                'recent_notices': [],
                'upcoming_exams': []
              }),
              200)));
    });
  }
}
