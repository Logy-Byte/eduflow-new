import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
  await tester.binding.setSurfaceSize(const Size(400, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(canMark),
      child: const MaterialApp(home: AttendanceScreen()),
    ),
  );
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  testWidgets('Save Attendance is hidden without attendance.mark', (tester) async {
    await _pump(tester, false);
    expect(find.text('Save Attendance'), findsNothing);
    expect(find.text('Attendance Hub'), findsOneWidget);
  });

  testWidgets('Save Attendance is shown with attendance.mark', (tester) async {
    await _pump(tester, true);
    expect(find.text('Save Attendance'), findsOneWidget);
  });
}
