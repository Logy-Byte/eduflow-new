import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/dashboard_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

class _Auth extends AuthProvider {
  final String type;
  final bool fees;
  _Auth(this.type, this.fees);
  @override
  UserProfile? get user => UserProfile(
      id: 1,
      email: 'a@example.com',
      fullName: 'A',
      userType: type,
      roleKey: type,
      roleName: type,
      permissions: const []);
  @override
  bool hasPermission(String p) => fees && p == 'fees.view';
}

Future<void> _pump(WidgetTester t, String type, {bool fees = false}) async {
  // The test font is wider than the real one, so cards can report layout overflow here. Ignore only that.
  final prev = FlutterError.onError;
  FlutterError.onError = (d) {
    if (!d.exceptionAsString().contains('overflowed')) prev?.call(d);
  };
  addTearDown(() => FlutterError.onError = prev);
  await t.binding.setSurfaceSize(const Size(1280, 900));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await http.runWithClient(() async {
    await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(type, fees),
      child: MaterialApp(
          home: Scaffold(body: DashboardScreen(onNavigate: (_) {}))),
    ));
    await t.pump(const Duration(milliseconds: 400));
  },
      () => MockClient((r) async => http.Response(
          '{"kpis":{"total_students":7,"total_teachers":3,"total_classes":2,"total_billed":${fees ? 100.0 : 'null'}},"recent_notices":[],"upcoming_exams":[]}',
          200,
          headers: {'content-type': 'application/json'})));
}

void main() {
  testWidgets('a student does not see school-wide totals', (t) async {
    await _pump(t, 'student');
    expect(find.text('Total Students'), findsNothing);
    expect(find.text('Faculty & Staff'), findsNothing);
    expect(find.text('Fee Collection'), findsNothing);
    expect(find.byTooltip('Quick actions'), findsOneWidget);
  });

  testWidgets('staff still see the totals', (t) async {
    await _pump(t, 'staff', fees: true);
    expect(find.text('Total Students'), findsOneWidget);
    expect(find.text('Fee Collection'), findsOneWidget);
  });

  testWidgets('staff without fee access do not see the fee card', (t) async {
    await _pump(t, 'staff');
    expect(find.text('Total Students'), findsOneWidget);
    expect(find.text('Fee Collection'), findsNothing);
  });
}
