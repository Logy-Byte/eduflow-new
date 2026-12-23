import 'dart:convert';
import 'package:eduflow_app/screens/notification_policy_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('120 notification policies lazy list still displays final record',
      (t) async {
    t.view.physicalSize = const Size(320, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final events = {
      for (var i = 1; i <= 120; i++)
        'event-$i': {
          'label': 'Sample policy $i',
          'enabled': true,
          'roles': ['parent'],
          'channels': ['email'],
          'severity': 'info'
        }
    };
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider(
          create: (_) => AuthProvider(),
          child: const MaterialApp(home: NotificationPolicyScreen())));
      await t.pumpAndSettle();
      expect(find.byType(ExpansionTile).evaluate().length, lessThan(20));
      await t.enterText(find.byType(TextField), 'Sample policy 120');
      await t.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byType(ExpansionTile),
              matching: find.text('Sample policy 120')),
          findsOneWidget);
      expect(find.text('Sample policy 1'), findsNothing);
      expect(t.takeException(), isNull);
    },
        () => MockClient((_) async => http.Response(
            jsonEncode({
              'events': events,
              'channels': ['email'],
              'severities': ['info'],
              'roles': ['parent']
            }),
            200)));
  });
}
