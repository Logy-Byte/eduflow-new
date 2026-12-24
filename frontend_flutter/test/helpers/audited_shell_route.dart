import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Traverse the visible sidebar when a destination is listed, or the actual
/// authorized Home search for the two retained settings routes. Exhaustive
/// route audits continue exercising every stable ID, rather than skipping
/// security screens merely because duplicate sidebar discovery moved.
Future<void> openAuditedShellRoute(WidgetTester t, int index) async {
  Future<void> sidebar(int destination) async {
    final target = find.byKey(ValueKey('sidebar-destination-$destination'));
    if (target.evaluate().isEmpty) {
      await t.tap(find.byTooltip('Open navigation menu'));
      await t.pumpAndSettle();
    }
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget,
        reason: 'Visible sidebar item $destination');
    await t.tap(target);
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
  }

  if (!AppShell.settingsNestedDestinations.contains(index)) {
    await sidebar(index);
    return;
  }

  await sidebar(0);
  await t.pumpAndSettle();
  await t.tap(find.byTooltip('Search pages'));
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const ValueKey('home-search-input')),
      AppShell.destinations[index].title);
  await t.pumpAndSettle();
  final target = find.byKey(ValueKey('home-search-result-$index'));
  expect(target.hitTestable(), findsOneWidget,
      reason: 'Retained authorized Home-search destination $index');
  await t.tap(target);
  await t.pump(const Duration(milliseconds: 500));
  await t.pump(const Duration(milliseconds: 500));
}
