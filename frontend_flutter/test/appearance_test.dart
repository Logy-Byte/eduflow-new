import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/appearance_card.dart';
import 'package:eduflow_app/widgets/eduflow_logo.dart';

Widget _app(AuthProvider auth) => ChangeNotifierProvider<AuthProvider>.value(
      value: auth,
      child: Consumer<AuthProvider>(
        builder: (_, a, __) => MaterialApp(
          theme: AppConstants.themeFor(a.accent, Brightness.light),
          home: const Scaffold(body: SingleChildScrollView(child: AppearanceCard())),
        ),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('choosing an accent updates the provider and the theme', (tester) async {
    final auth = AuthProvider();
    await tester.pumpWidget(_app(auth));
    final target = AppConstants.accentChoices[2];
    await tester.tap(find.byKey(ValueKey('accent-${target.toARGB32()}')));
    await tester.pumpAndSettle();
    expect(auth.accent.toARGB32(), target.toARGB32());
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('eduflow_accent'), target.toARGB32());
    final ctx = tester.element(find.byType(AppearanceCard));
    expect(Theme.of(ctx).colorScheme.primary, isNot(AppConstants.primaryIndigo));
  });

  testWidgets('a color outside the choices is ignored', (tester) async {
    final auth = AuthProvider();
    await auth.setAccent(const Color(0xFF123456));
    expect(auth.accent.toARGB32(), AppConstants.primaryIndigo.toARGB32());
  });

  testWidgets('the dark mode switch toggles the provider', (tester) async {
    final auth = AuthProvider();
    await tester.pumpWidget(_app(auth));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(auth.isDarkMode, isTrue);
  });

  testWidgets('logo renders at a given size', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Center(child: EduFlowLogo(size: 60))));
    expect(tester.getSize(find.byType(EduFlowLogo)), const Size(60, 60));
  });
}
