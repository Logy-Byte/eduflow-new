import 'package:eduflow_app/screens/chat_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

void main() {
  for (final width in [320.0, 430.0]) {
    testWidgets('actual chat composer clears capsule at $width and keyboard',
        (t) async {
      t.view.physicalSize = Size(width, 760);
      t.view.devicePixelRatio = 1;
      t.view.padding = const FakeViewPadding(bottom: 20);
      t.view.viewPadding = const FakeViewPadding(bottom: 20);
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => AuthProvider(),
            child: MaterialApp(
                home: AppShell(
                    selectedIndex: 11,
                    onDestinationSelected: (_) {},
                    scaffoldKey: GlobalKey<ScaffoldState>(),
                    onDrawerChanged: (_) {},
                    child: const ChatScreen()))));
        await t.pumpAndSettle();
        final capsule = find.byKey(const ValueKey('phone-tab-capsule'));
        final composer = find.byKey(const ValueKey('campus-chat-composer'));
        final send = find.byTooltip('Send message');
        expect(capsule, findsOneWidget);
        expect(t.getRect(composer).bottom, lessThan(t.getRect(capsule).top));
        expect(t.getRect(send).bottom, lessThan(t.getRect(capsule).top));
        t.view.viewInsets = const FakeViewPadding(bottom: 300);
        t.view.padding = const FakeViewPadding();
        await t.pumpAndSettle();
        expect(capsule, findsNothing);
        expect(t.getRect(composer).bottom, lessThan(460));
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async => http.Response('[]', 200,
              headers: {'content-type': 'application/json'})));
    });
  }
}
