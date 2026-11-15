import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/assignments_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

class _Auth extends AuthProvider {
  final Set<String> perms;
  _Auth(this.perms);
  @override
  bool hasPermission(String p) => perms.contains(p);
}

Future<void> _pump(WidgetTester t, Set<String> perms) async {
  final prev = FlutterError.onError;
  FlutterError.onError = (d) {
    if (!d.exceptionAsString().contains('overflowed')) prev?.call(d);
  };
  addTearDown(() => FlutterError.onError = prev);
  await t.binding.setSurfaceSize(const Size(1280, 900));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await http.runWithClient(() async {
    await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(perms),
      child: const MaterialApp(home: Scaffold(body: AssignmentsScreen())),
    ));
    await t.pump(const Duration(milliseconds: 400));
  }, () => MockClient((r) async => http.Response(
      '[{"id":1,"title":"Homework","description":"d","max_marks":20,"subject_name":"Maths","teacher_name":"T","class_name":"C","submissions_count":4}]',
      200, headers: {'content-type': 'application/json'})));
}

void main() {
  testWidgets('a student does not see the class-wide submission count', (t) async {
    await _pump(t, {'assignments.submit'});
    expect(find.text('4 Submissions'), findsNothing);
    expect(find.text('My work'), findsOneWidget);
  });

  testWidgets('a grader still sees the count', (t) async {
    await _pump(t, {'assignments.grade'});
    expect(find.text('4 Submissions'), findsOneWidget);
    expect(find.text('Submissions (4)'), findsOneWidget);
  });
}
