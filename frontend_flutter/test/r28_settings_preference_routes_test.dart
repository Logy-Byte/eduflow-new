import 'dart:convert';

import 'package:eduflow_app/screens/mfa_screen.dart';
import 'package:eduflow_app/screens/push_screen.dart';
import 'package:eduflow_app/screens/settings_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends AuthProvider {
  _Auth(this.hasSettings);
  final bool hasSettings;
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String p) => hasSettings && p == 'settings.view';
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final allowed in [true, false]) {
    testWidgets(
        'Settings follows existing MFA and push route permissions: $allowed',
        (t) async {
      t.view.physicalSize = const Size(1200, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final paths = <String>[];
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _Auth(allowed),
          child: const MaterialApp(home: SettingsScreen()),
        ));
        await t.pumpAndSettle();
        expect(t.getSize(find.byKey(const ValueKey('settings-home'))).width,
            lessThanOrEqualTo(640));
        if (!allowed) {
          expect(find.text('Two-factor sign-in'), findsNothing);
          expect(find.text('Push notifications'), findsNothing);
          return;
        }
        final mfa = find.text('Two-factor sign-in');
        await t.ensureVisible(mfa);
        await t.tap(mfa);
        await t.pumpAndSettle();
        expect(find.byType(MfaScreen), findsOneWidget);
        expect(paths.any((p) => p.endsWith('/mfa/status')), isTrue);
        expect(find.byType(AppBar), findsOneWidget);
        await t.tap(find.byTooltip('Back'));
        await t.pumpAndSettle();

        final push = find.text('Push notifications');
        await t.ensureVisible(push);
        await t.tap(push);
        await t.pumpAndSettle();
        expect(find.byType(PushScreen), findsOneWidget);
        expect(paths.any((p) => p.endsWith('/push/status')), isTrue);
        expect(find.byType(AppBar), findsOneWidget);
        await t.tap(find.byTooltip('Back'));
        await t.pumpAndSettle();
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(t.takeException(), isNull);
      },
          () => MockClient((req) async {
                expect(req.method, 'GET');
                paths.add(req.url.path);
                final Object response = req.url.path.endsWith('/mfa/status')
                    ? {'enabled': false}
                    : req.url.path.endsWith('/push/status')
                        ? {'configured': false}
                        : <dynamic>[];
                return http.Response(jsonEncode(response), 200,
                    headers: {'content-type': 'application/json'});
              }));
    });
  }
}
