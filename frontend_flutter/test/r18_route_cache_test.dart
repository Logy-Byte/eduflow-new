import 'package:eduflow_app/main.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/students_screen.dart';
import 'package:eduflow_app/screens/teachers_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('repeated tabs keep one mounted route and integer back history',
      (t) async {
    t.view.physicalSize = const Size(390, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider(
          create: (_) => AuthProvider(),
          child: MaterialApp(
              builder: (c, ch) => MediaQuery(
                  data: MediaQuery.of(c).copyWith(disableAnimations: true),
                  child: ch!),
              home: const MainNavigationHub())));
      await t.pumpAndSettle();
      for (var i = 0; i < 8; i++) {
        await t.tap(find.byKey(const ValueKey('phone-tab-Students')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('phone-tab-Faculty')));
        await t.pumpAndSettle();
      }
      expect(find.byType(StudentsScreen, skipOffstage: false), findsOneWidget);
      expect(find.byType(TeachersScreen, skipOffstage: false), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(StudentsScreen), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(TeachersScreen), findsOneWidget);
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async => http.Response(
            r.url.path.endsWith('/dashboard/overview')
                ? '{"kpis":{},"recent_notices":[],"upcoming_exams":[]}'
                : '[]',
            200,
            headers: {'content-type': 'application/json'})));
  });
}
