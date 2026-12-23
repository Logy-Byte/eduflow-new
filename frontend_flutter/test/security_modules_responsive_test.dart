import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/mfa_screen.dart';
import 'package:eduflow_app/screens/api_keys_screen.dart';
import 'package:eduflow_app/screens/push_screen.dart';
import 'package:eduflow_app/core/constants.dart';

class _Owner extends AuthProvider {
  @override
  bool hasPermission(String _) => true;
}

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final enabled in [false, true]) {
      testWidgets('MFA $enabled at $width remains readable and actionable',
          (t) async {
        t.view.physicalSize = Size(width, 880);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await http.runWithClient(() async {
          await t.pumpWidget(MaterialApp(
            theme: enabled ? AppConstants.darkTheme : AppConstants.lightTheme,
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(
                  textScaler: TextScaler.linear(width == 320 ? 1.3 : 1),
                  disableAnimations: true),
              child: child!,
            ),
            home: const MfaScreen(),
          ));
          await t.pumpAndSettle();
          expect(find.text('Two-factor sign-in is ${enabled ? 'on' : 'off'}'),
              findsOneWidget);
          expect(find.text(enabled ? 'New recovery codes' : 'Set it up'),
              findsOneWidget);
          expect(t.takeException(), isNull);
          if (enabled) {
            await t.tap(find.text('New recovery codes'));
            await t.pumpAndSettle();
            expect(find.text('Create codes'), findsOneWidget);
            expect(t.takeException(), isNull);
          }
        },
            () => MockClient((request) async => http.Response(
                jsonEncode({'enabled': enabled, 'recovery_codes_left': 8}), 200,
                headers: {'content-type': 'application/json'})));
      });
    }
    testWidgets('Integration cards and push devices at $width', (t) async {
      t.view.physicalSize = Size(width, 880);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        Widget shell(Widget child) => ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Owner(),
            child: MaterialApp(theme: AppConstants.lightTheme, home: child));
        await t.pumpWidget(shell(const ApiKeysScreen()));
        await t.pumpAndSettle();
        expect(find.text('Test integration key'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.text('Webhooks'));
        await t.pumpAndSettle();
        expect(find.text('https://example.invalid/webhook'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(shell(const PushScreen()));
        await t.pumpAndSettle();
        expect(find.textContaining('android'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.text('Send'));
        await t.pumpAndSettle();
        expect(find.text('Send a test to my devices'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
          () => MockClient((request) async {
                Object data = [];
                if (request.url.path.endsWith('/api-keys'))
                  data = [
                    {
                      'id': 1,
                      'name': 'Test integration key',
                      'key_prefix': 'TEST',
                      'revoked': false
                    }
                  ];
                if (request.url.path.endsWith('/webhooks'))
                  data = [
                    {
                      'id': 1,
                      'url': 'https://example.invalid/webhook',
                      'events': ['fees.payment_recorded']
                    }
                  ];
                if (request.url.path.endsWith('/push/status'))
                  data = {'configured': false, 'devices': 1};
                if (request.url.path.endsWith('/push/devices'))
                  data = [
                    {'id': 1, 'platform': 'android', 'token_tail': 'DEMO'}
                  ];
                return http.Response(jsonEncode(data), 200,
                    headers: {'content-type': 'application/json'});
              }));
    });
  }
}
