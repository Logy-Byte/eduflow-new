import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:eduflow_app/main.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';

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
    find.byKey(ValueKey('phone-tab-$label')),
  );
  await tester.pumpAndSettle();
}

String? _currentPageTitle(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('shell-page-title'))).data;

void main() {
  testWidgets('system back from a peer module returns Home directly',
      (tester) async {
    await _pumpHub(tester);

    await _tapDestination(tester, 'Students');
    await _tapDestination(tester, 'Faculty');
    expect(_currentPageTitle(tester), 'Faculty');
    expect(find.byType(EduFlowBackButton), findsNothing);
    expect(find.byTooltip('Open navigation menu'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_currentPageTitle(tester), 'EduFlow');
    expect(find.byType(EduFlowBackButton), findsNothing);

    final rootPopScope =
        tester.widget<PopScope<Object?>>(find.byType(PopScope<Object?>).first);
    expect(rootPopScope.canPop, isFalse);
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
        tester.widget<PopScope<Object?>>(find.byType(PopScope<Object?>).first);
    expect(rootPopScope.canPop, isFalse);
  });

  testWidgets('drawer closes before the next back pops one screen',
      (tester) async {
    await _pumpHub(tester);
    await _tapDestination(tester, 'Students');
    await _tapDestination(tester, 'Faculty');

    await tester.tap(find.byIcon(Icons.menu_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    expect(_currentPageTitle(tester), 'Faculty');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_currentPageTitle(tester), 'EduFlow');
  });

  testWidgets('drawer, dialog, and nested route close before app screens pop',
      (tester) async {
    await _pumpHub(tester);
    await _tapDestination(tester, 'Students');
    await _tapDestination(tester, 'Faculty');

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    expect(_currentPageTitle(tester), 'Faculty');

    showDialog<void>(
      context: tester.element(find.byType(MainNavigationHub)),
      builder: (context) => const AlertDialog(title: Text('Dialog')),
    );
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Dialog'), findsNothing);
    expect(_currentPageTitle(tester), 'Faculty');

    Navigator.of(tester.element(find.byType(MainNavigationHub))).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Nested detail')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Nested detail'), findsNothing);
    expect(_currentPageTitle(tester), 'Faculty');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_currentPageTitle(tester), 'EduFlow');
  });

  testWidgets('selecting Home clears module history; back stays at Home',
      (tester) async {
    await _pumpHub(tester);
    await _tapDestination(tester, 'Students');
    await _tapDestination(tester, 'Dashboard');
    expect(_currentPageTitle(tester), 'EduFlow');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_currentPageTitle(tester), 'EduFlow');
    expect(find.text('Press back again to exit'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}
