import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:eduflow_app/main.dart';
import 'package:eduflow_app/state/auth_provider.dart';

Future<void> _pumpHub(WidgetTester tester) async {
  tester.view.physicalSize = const Size(600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await http.runWithClient(() async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(),
        child: const MaterialApp(home: MainNavigationHub()),
      ),
    );
    await tester.pumpAndSettle();
  }, () {
    return MockClient((request) async {
      if (request.url.path.endsWith('/dashboard/overview')) {
        return http.Response(
          '{"kpis":{},"recent_notices":[],"upcoming_exams":[]}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('[]', 200,
          headers: {'content-type': 'application/json'});
    });
  });
}

Future<void> _tapDestination(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

String? _currentPageTitle(WidgetTester tester) {
  final appBar = tester.widget<AppBar>(find.byType(AppBar).first);
  if (appBar.title is Text) return (appBar.title! as Text).data;
  if (appBar.title is Row) {
    final title = tester.widget<Text>(find.text('EduFlow'));
    return title.data;
  }
  return null;
}

void main() {
  testWidgets('system back returns one screen at a time', (tester) async {
    await _pumpHub(tester);

    await _tapDestination(tester, 'Students');
    await _tapDestination(tester, 'Attendance');
    expect(_currentPageTitle(tester), 'Attendance');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_currentPageTitle(tester), 'Students');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_currentPageTitle(tester), 'EduFlow');

    final rootPopScope =
        tester.widget<PopScope<Object?>>(find.byType(PopScope<Object?>));
    expect(rootPopScope.canPop, isTrue);
  });

  testWidgets('back closes the root drawer without exiting Home',
      (tester) async {
    await _pumpHub(tester);

    await tester.tap(find.byIcon(Icons.menu_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    expect(_currentPageTitle(tester), 'EduFlow');

    final rootPopScope =
        tester.widget<PopScope<Object?>>(find.byType(PopScope<Object?>));
    expect(rootPopScope.canPop, isTrue);
  });

  testWidgets('drawer closes before the next back pops one screen',
      (tester) async {
    await _pumpHub(tester);
    await _tapDestination(tester, 'Students');
    await _tapDestination(tester, 'Attendance');

    await tester.tap(find.byIcon(Icons.menu_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    expect(_currentPageTitle(tester), 'Attendance');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_currentPageTitle(tester), 'Students');
  });

  testWidgets('drawer, dialog, and nested route close before app screens pop',
      (tester) async {
    await _pumpHub(tester);
    await _tapDestination(tester, 'Students');
    await _tapDestination(tester, 'Attendance');

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    expect(_currentPageTitle(tester), 'Attendance');

    showDialog<void>(
      context: tester.element(find.byType(MainNavigationHub)),
      builder: (context) => const AlertDialog(title: Text('Dialog')),
    );
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Dialog'), findsNothing);
    expect(_currentPageTitle(tester), 'Attendance');

    Navigator.of(tester.element(find.byType(MainNavigationHub))).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Nested detail')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Nested detail'), findsNothing);
    expect(_currentPageTitle(tester), 'Attendance');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_currentPageTitle(tester), 'Students');
  });

  testWidgets('back from a Home tab pushed on top returns to its predecessor',
      (tester) async {
    await _pumpHub(tester);
    await _tapDestination(tester, 'Students');
    await _tapDestination(tester, 'Home');
    expect(_currentPageTitle(tester), 'EduFlow');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_currentPageTitle(tester), 'Students');
  });
}
