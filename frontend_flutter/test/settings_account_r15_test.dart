import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/settings_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';

class _Auth extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  UserProfile? get user => UserProfile(
      id: 1,
      email: 'preview@example.invalid',
      fullName: 'Sample Principal',
      userType: 'staff',
      roleKey: 'owner',
      roleName: 'Principal',
      permissions: const []);
  @override
  bool hasPermission(String permission) => true;
}

void main() {
  test('light and dark share a two-pixel scrollbar and flat sheet', () {
    for (final theme in [AppConstants.lightTheme, AppConstants.darkTheme]) {
      expect(theme.scrollbarTheme.thickness!.resolve({}), 2.0);
      final shape = theme.bottomSheetTheme.shape as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.zero);
    }
  });

  for (final dark in [false, true]) {
    testWidgets(
        'Settings owns password change with disabled invalid action, dark=$dark',
        (t) async {
      await t.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => t.binding.setSurfaceSize(null));
      var writes = 0;
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _Auth(),
          child: MaterialApp(
              theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
              home: const SettingsScreen()),
        ));
        await t.pumpAndSettle();
        expect(find.text('Account'), findsOneWidget);
        await t.tap(find.text('Change password').first);
        await t.pumpAndSettle();
        expect(
            find.byWidgetPredicate(
                (w) => w is StudentFormField && w.label == 'Current password'),
            findsOneWidget);
        expect(
            find.byWidgetPredicate(
                (w) => w is StudentFormField && w.label == 'New password'),
            findsNothing);
        final save = find.widgetWithText(FilledButton, 'Continue');
        expect(t.widget<FilledButton>(save).onPressed, isNull);
        await t.tap(find.text('Cancel'));
        await t.pumpAndSettle();
        expect(writes, 0);
        expect(t.takeException(), isNull);
      },
          () => MockClient((req) async {
                if (req.method != 'GET') writes++;
                return http.Response(
                    jsonEncode(req.url.path.endsWith('/users/roles') ? [] : {}),
                    200,
                    headers: {'content-type': 'application/json'});
              }));
    });
  }
}
