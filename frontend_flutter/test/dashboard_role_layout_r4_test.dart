import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/dashboard_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

class _RoleAuth extends AuthProvider {
  final String type;
  _RoleAuth(this.type);
  @override
  UserProfile? get user => UserProfile(
      id: 1,
      email: 'a@example.com',
      fullName: 'A long student and parent display name',
      userType: type,
      roleKey: type,
      roleName: type,
      permissions: const []);
  @override
  bool hasPermission(String p) => false;
}

void main() {
  for (final role in ['student', 'parent']) {
    testWidgets('$role dashboard stays scoped at 320px and enlarged text',
        (t) async {
      await t.binding.setSurfaceSize(const Size(320, 1000));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final destinations = <int>[];
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _RoleAuth(role),
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.5)),
                child: child!),
            home: DashboardScreen(onNavigate: destinations.add),
          ),
        ));
        await t.pumpAndSettle();
        expect(
            find.text(role == 'parent'
                ? 'Your Family Dashboard'
                : 'Your Learning Dashboard'),
            findsOneWidget);
        expect(find.text('Total Students'), findsNothing);
        expect(find.text('Collected fees'), findsNothing);
        expect(find.text('Campus analytics'), findsNothing);
        await t.ensureVisible(find.text('Active Homework'));
        await t.tap(find.text('Active Homework'));
        await t.pumpAndSettle();
        expect(destinations, contains(6));
        if (role == 'parent') {
          expect(find.text('Child Attendance Rate'), findsOneWidget);
          expect(find.text('No linked child'), findsOneWidget);
          expect(find.text('98%'), findsNothing);
        }
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async => http.Response(
              r.url.path.endsWith('/dashboard/overview')
                  ? '{"kpis":{"total_students":200,"today_attendance_percent":98},"recent_notices":[],"upcoming_exams":[]}'
                  : '[]',
              200,
              headers: {'content-type': 'application/json'})));
    });
  }
}
