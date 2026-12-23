import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/teachers_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

// No records: the list load fails in the test binding, so the screen is empty.
class _Auth extends AuthProvider {
  final bool canManage;
  _Auth(this.canManage);
  @override
  bool hasPermission(String perm) => perm == 'teachers.manage' && canManage;
}

Future<void> _pump(WidgetTester tester, bool canManage) async {
  await tester.binding.setSurfaceSize(const Size(400, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(canManage),
      child: const MaterialApp(home: TeachersScreen()),
    ),
  );
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  testWidgets('Add faculty is hidden without teachers.manage', (tester) async {
    await _pump(tester, false);
    expect(find.text('Add faculty'), findsNothing);
  });

  testWidgets('Add faculty is shown with teachers.manage and opens the form',
      (tester) async {
    await _pump(tester, true);
    expect(find.text('Add faculty'), findsOneWidget);
    await tester.tap(find.text('Add faculty'));
    await tester.pumpAndSettle();
    expect(find.textContaining('First password', findRichText: true),
        findsOneWidget);
  });
}
