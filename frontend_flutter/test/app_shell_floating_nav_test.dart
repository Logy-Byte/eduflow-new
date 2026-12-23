import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _ScrollingDestination extends StatelessWidget {
  const _ScrollingDestination();
  @override
  Widget build(BuildContext context) {
    final inset = AppShell.floatingBarInset(context);
    return Scaffold(
      floatingActionButton: FloatingActionButton(
          key: const ValueKey('destination-fab'),
          onPressed: () {},
          child: const Icon(Icons.add)),
      body: ListView(
        key: const ValueKey('destination-scroll'),
        padding:
            EdgeInsets.only(bottom: AppShell.floatingBarPadding(context, 12)),
        children: [
          Text('inset: $inset', key: const ValueKey('inset-probe')),
          for (var n = 0; n < 25; n++)
            Container(
                height: 58,
                color: n.isEven ? Colors.blue.shade100 : Colors.white,
                child: Text('Row $n')),
          SizedBox(
              height: 48,
              child: TextButton(
                  key: const ValueKey('last-content'),
                  onPressed: () {},
                  child: const Text('Last action'))),
        ],
      ),
    );
  }
}

Future<void> _host(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 760);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(bottom: 20);
  tester.view.viewPadding = const FakeViewPadding(bottom: 20);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
    create: (_) => AuthProvider(),
    child: MaterialApp(
      home: AppShell(
        selectedIndex: 0,
        onDestinationSelected: (_) {},
        scaffoldKey: GlobalKey<ScaffoldState>(),
        onDrawerChanged: (_) {},
        child: const _ScrollingDestination(),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 430.0]) {
    testWidgets(
        'floating capsule overlay and last action safe at ${width.toInt()}px',
        (tester) async {
      await _host(tester, width);
      final capsule = find.byKey(const ValueKey('phone-tab-capsule'));
      final scroll = find.byKey(const ValueKey('destination-scroll'));
      final fab = find.byKey(const ValueKey('destination-fab'));
      final last = find.byKey(const ValueKey('last-content'));
      final pillRect = tester.getRect(capsule);
      final scrollRect = tester.getRect(scroll);
      expect(pillRect.left, greaterThan(scrollRect.left));
      expect(pillRect.right, lessThan(scrollRect.right));
      expect(scrollRect.bottom, greaterThan(pillRect.bottom));
      expect(tester.getRect(fab).bottom, lessThan(pillRect.top));
      await tester.scrollUntilVisible(last, 280,
          scrollable:
              find.descendant(of: scroll, matching: find.byType(Scrollable)));
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(
              find.descendant(of: scroll, matching: find.byType(Scrollable)))
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(tester.getRect(last).bottom, lessThan(pillRect.top));
      expect(tester.takeException(), isNull);
      // Keyboard does not coexist with capsule or its extra reserved inset.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      tester.view.padding = const FakeViewPadding();
      await tester.pumpAndSettle();
      expect(capsule, findsNothing);
      position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('inset: 0.0'), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding();
      tester.view.padding = const FakeViewPadding(bottom: 20);
      await tester.pumpAndSettle();
      expect(capsule, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('desktop has no phone inset and no capsule', (tester) async {
    await _host(tester, 1200);
    expect(find.byKey(const ValueKey('phone-tab-capsule')), findsNothing);
    expect(find.text('inset: 0.0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
