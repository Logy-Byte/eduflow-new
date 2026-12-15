import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:eduflow_app/screens/login_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/domain_dns_card.dart';

class _FakeAuthProvider extends AuthProvider {
  final OrgProfile? _customOrg;
  final bool _canManageSettings;

  _FakeAuthProvider({OrgProfile? org, bool canManageSettings = true})
      : _customOrg = org,
        _canManageSettings = canManageSettings;

  @override
  OrgProfile? get org => _customOrg;

  @override
  bool hasPermission(String key) =>
      _canManageSettings && key == 'settings.manage';
}

void main() {
  testWidgets('registration tab shows subdomain check and optional custom DNS field',
      (tester) async {
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
          child: const MaterialApp(home: LoginScreen(startAtForm: true)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Register School'));
      await tester.pumpAndSettle();

      expect(find.text('Custom Subdomain (Optional)'), findsOneWidget);
      expect(find.text('Check'), findsOneWidget);
      expect(find.text('Use your own custom domain (DNS)'), findsOneWidget);

      await tester.ensureVisible(find.text('Use your own custom domain (DNS)'));
      await tester.tap(find.text('Use your own custom domain (DNS)'));
      await tester.pumpAndSettle();

      expect(find.text('Custom Domain (Optional)'), findsOneWidget);
    }, () => MockClient((_) async => http.Response('{}', 200)));
  });

  testWidgets('DomainDnsCard displays custom domain DNS records and verify button',
      (tester) async {
    final fakeOrg = OrgProfile(
      id: 1,
      name: 'Oakridge Academy',
      slug: 'oakridge',
      customDomain: 'portal.oakridge.edu',
      dnsVerified: false,
      dnsVerificationToken: 'eduflow-verify=abc123',
      institutionType: 'k12_school',
      currency: 'INR',
      timezone: 'Asia/Kolkata',
      subscriptionStatus: 'trial',
      planName: 'Academy',
    );

    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _FakeAuthProvider(org: fakeOrg),
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: DomainDnsCard()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Domain & DNS Settings'), findsOneWidget);
      expect(find.text('oakridge.eduflow.logybyte.in'), findsOneWidget);
      expect(find.text('portal.oakridge.edu'), findsOneWidget);
      expect(find.text('PENDING DNS'), findsOneWidget);
      expect(find.text('Required DNS Records'), findsOneWidget);
      expect(find.text('CNAME'), findsOneWidget);
      expect(find.text('TXT'), findsOneWidget);
      expect(find.text('Verify DNS'), findsOneWidget);
    }, () {
      return MockClient((req) async {
        if (req.url.path.endsWith('/organization/dns')) {
          return http.Response(
            jsonEncode({
              'subdomain': 'oakridge',
              'subdomain_host': 'oakridge.eduflow.logybyte.in',
              'custom_domain': 'portal.oakridge.edu',
              'dns_verified': false,
              'cname_target': 'oakridge.eduflow.logybyte.in',
              'txt_host': '_eduflow-verify.portal.oakridge.edu',
              'txt_value': 'eduflow-verify=abc123',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 200);
      });
    });
  });
}
