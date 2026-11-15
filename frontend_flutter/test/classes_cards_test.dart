import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/classes_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

class _A extends AuthProvider {
  @override
  bool hasPermission(String p) => true;
}

void main() {
  testWidgets('class cards fit on a 390px phone without overflow', (t) async {
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _A(),
        child: const MaterialApp(home: ClassesScreen()),
      ));
      await t.pump(const Duration(milliseconds: 500));
    }, () => MockClient((r) async {
          final body = r.url.path.endsWith('/classes')
              ? '[{"id":1,"name":"Grade 10","section":"A","capacity":40}]'
              : '[]';
          return http.Response(body, 200, headers: {'content-type': 'application/json'});
        }));
    expect(find.text('Grade 10'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
