import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/core/hierarchy_adapter.dart';
import 'package:eduflow_app/core/tier_theme.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/tier_architecture_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
      'dark search results are readable and enabled, and choose real route',
      (tester) async {
    tester.view.physicalSize = const Size(390, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chosen = <int>[];
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => AuthProvider(),
      child: MaterialApp(
        theme: AppConstants.darkTheme,
        home: AppShell(
            selectedIndex: 0,
            onDestinationSelected: chosen.add,
            scaffoldKey: GlobalKey<ScaffoldState>(),
            onDrawerChanged: (_) {},
            child: const SizedBox.expand()),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search pages'));
    await tester.pumpAndSettle();
    final popup = find.byKey(const ValueKey('home-search-header-popup'));
    expect(popup, findsOneWidget);
    // The interactive popup is no longer beneath a disabled PopupMenuItem.
    expect(find.ancestor(of: popup, matching: find.byType(PopupMenuItem<int>)),
        findsNothing);
    await tester.enterText(
        find.byKey(const ValueKey('home-search-input')), 'Attendance');
    await tester.pumpAndSettle();
    final result = find.byKey(const ValueKey('home-search-result-5'));
    final tile = tester.widget<ListTile>(result);
    expect(tile.enabled, isTrue);
    expect(tile.onTap, isNotNull);
    final cs = AppConstants.darkTheme.colorScheme;
    final titleColor = (tile.title as Text).style!.color!;
    final subtitleColor = (tile.subtitle as Text).style!.color!;
    final iconColor = (tile.leading as Icon).color!;
    expect(titleColor, cs.onSurface);
    expect(subtitleColor, cs.onSurfaceVariant);
    expect(iconColor, cs.primary);
    for (final ink in [titleColor, subtitleColor, iconColor]) {
      expect(AppConstants.contrastRatio(ink, cs.surfaceContainer),
          greaterThanOrEqualTo(4.5));
    }
    final semantics = tester.ensureSemantics();
    try {
      final node = tester.getSemantics(result);
      expect(node.getSemanticsData().label, contains('Attendance'));
      await tester.tap(result);
      await tester.pumpAndSettle();
      expect(chosen, [5]);
    } finally {
      semantics.dispose();
    }
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    for (final live in [false, true]) {
      testWidgets(
          '${dark ? 'dark' : 'light'} ${live ? 'live' : 'next'} banner headline and icon contrast',
          (tester) async {
        final theme = dark ? AppConstants.darkTheme : AppConstants.lightTheme;
        final alert = PeriodAlertStatus(
            slot: const {'id': 1},
            isLiveNow: live,
            minutesDelta: 15,
            headline: live ? 'LIVE NOW · Period 2' : 'NEXT · Period 3',
            detail: 'Mathematics · Room 102');
        var opened = false;
        await tester.pumpWidget(MaterialApp(
            theme: theme,
            home: Scaffold(
              body: LivePeriodAlertBanner(
                  alert: alert, onTap: () => opened = true),
            )));
        final title = tester.widget<Text>(find.text(alert.headline));
        final icon = tester.widget<Icon>(find.byIcon(
            live ? Icons.sensors_rounded : Icons.notifications_active_rounded));
        final accent = title.style!.color!;
        final background = Color.alphaBlend(
            TierPalette.softTint(accent, dark), theme.scaffoldBackgroundColor);
        expect(AppConstants.contrastRatio(accent, background),
            greaterThanOrEqualTo(4.5),
            reason: 'actual headline over tinted banner');
        expect(AppConstants.contrastRatio(icon.color!, accent),
            greaterThanOrEqualTo(4.5));
        await tester.tap(find.byType(LivePeriodAlertBanner));
        expect(opened, true);
      });
    }
  }
}
