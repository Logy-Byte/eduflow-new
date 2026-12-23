import 'package:eduflow_app/core/api_service.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/main.dart';
import 'package:eduflow_app/screens/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import '../tool/design_preview.dart' as preview;

void main() {
  testWidgets(
      'expired saved production token returns to login without mounting workspace',
      (t) async {
    SharedPreferences.setMockInitialValues({'eduflow_token': 'expired-token'});
    ApiService().clearSession();
    AppConstants.webHostOverride = 'localhost';
    addTearDown(() {
      ApiService().clearSession();
      AppConstants.webHostOverride = null;
    });
    final auth = AuthProvider();
    await http.runWithClient(() async {
      await auth.init();
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
          value: auth, child: const EduFlowApp()));
      await t.pumpAndSettle();
      expect(auth.isAuthenticated, isFalse);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(MainNavigationHub), findsNothing);
      expect((await SharedPreferences.getInstance()).getString('eduflow_token'),
          isNull);
    },
        () => MockClient((r) async {
              if (r.url.path.endsWith('/auth/me')) {
                expect(r.headers['Authorization'], 'Bearer expired-token');
                return http.Response('{"detail":"expired"}', 401);
              }
              return http.Response('[]', 200);
            }));
  });

  testWidgets(
      'actual private preview entry clears old demo session and opens login',
      (t) async {
    SharedPreferences.setMockInitialValues({
      'eduflow_token': 'visual-preview-only',
      'eduflow_slug': 'design-preview',
    });
    ApiService()
        .setSession(token: 'visual-preview-only', slug: 'design-preview');
    addTearDown(() {
      ApiService().clearSession();
      AppConstants.webHostOverride = null;
    });
    await preview.main();
    await t.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(MainNavigationHub), findsNothing);
    expect(
        find.byKey(const ValueKey('fill-preview-credentials')), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('eduflow_token'),
        isNull);
    expect(t.takeException(), isNull);
  });
}
