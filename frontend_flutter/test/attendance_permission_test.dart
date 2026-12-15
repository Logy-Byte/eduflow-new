import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/attendance_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

class _Auth extends AuthProvider {
  final bool canMark;
  _Auth(this.canMark);
  @override
  bool hasPermission(String perm) => perm == 'attendance.mark' && canMark;
}

Future<void> _pump(WidgetTester tester, bool canMark) async {
  final prev = FlutterError.onError;
  FlutterError.onError = (d) {
    if (!d.exceptionAsString().contains('overflowed')) prev?.call(d);
  };
  addTearDown(() => FlutterError.onError = prev);
  await tester.binding.setSurfaceSize(const Size(600, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await http.runWithClient(() async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Auth(canMark),
        child: const MaterialApp(home: AttendanceScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }, () {
    return MockClient((req) async {
      if (req.url.path.endsWith('/classes')) {
        return http.Response(
          '[{"id":1,"name":"Grade 10","section":"A"}]',
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (req.url.path.endsWith('/students')) {
        return http.Response(
          '[{"id":1,"full_name":"Student A","roll_number":"101"}]',
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('[]', 200, headers: {'content-type': 'application/json'});
    });
  });
}

void main() {
  testWidgets('Save Attendance is hidden without attendance.mark', (tester) async {
    await _pump(tester, false);
    expect(find.text('Attendance Rate'), findsOneWidget);
    await tester.tap(find.text('Grade 10 - A'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Save Sheet'), findsNothing);
  });

  testWidgets('Save Attendance is shown with attendance.mark', (tester) async {
    await _pump(tester, true);
    await tester.tap(find.text('Grade 10 - A'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Save Sheet'), findsOneWidget);
  });
}
