import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eduflow_app/core/api_service.dart';
import 'package:eduflow_app/screens/login_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

void main() {
  testWidgets('expired session shows a notice on the sign-in screen',
      (tester) async {
    SharedPreferences.setMockInitialValues({'eduflow_token': 'old'});
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final auth = AuthProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: auth,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    expect(find.byKey(const Key('session-notice')), findsNothing);

    ApiService().onSessionExpired!();
    await tester.pumpAndSettle();

    expect(auth.isAuthenticated, isFalse);
    expect(find.byKey(const Key('session-notice')), findsOneWidget);
    expect(find.text(ApiService.sessionEndedMessage), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('eduflow_token'), isNull);
  });
}
