import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/widgets/dashboard_quick_actions.dart';

const labels = [
  'Add Student',
  'Class Attendance',
  'Fee Estimates',
  'Exam',
  'Timetable',
  'Notice Board',
  'Staff Ops',
  'Student Services',
  'Platform Admin'
];
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Nunito');
    for (final weight in [400, 500, 600, 700, 800, 900]) {
      loader.addFont(rootBundle.load('assets/fonts/Nunito-$weight.ttf'));
    }
    await loader.load();
  });
  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets('actual Nunito action labels fit all nine cells at $width',
        (t) async {
      t.view.physicalSize = Size(width, 820);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final semantics = t.ensureSemantics();
      await t.pumpWidget(MaterialApp(
          theme:
              width == 390 ? AppConstants.darkTheme : AppConstants.lightTheme,
          home: Scaffold(
              bottomNavigationBar: const SizedBox(height: 56),
              floatingActionButton: DashboardQuickActions(actions: [
                for (final label in labels)
                  DashboardAction(
                      label: label, icon: Icons.school_outlined, onTap: () {})
              ]))));
      await t.tap(find.byKey(const ValueKey('dashboard-quick-actions-open')));
      await t.pumpAndSettle();
      for (final label in labels) {
        final text = find.text(label);
        expect(text, findsOneWidget);
        final paragraph = t.renderObject<RenderParagraph>(text);
        expect(paragraph.didExceedMaxLines, false,
            reason: '$label must not truncate in real Nunito');
        expect(t.widget<Text>(text).style?.fontFamily, 'Nunito');
        expect(find.bySemanticsLabel(label), findsOneWidget);
        final cell = find.byKey(ValueKey('dashboard-action-$label'));
        expect(t.getSize(cell).width, greaterThanOrEqualTo(48));
        expect(t.getSize(cell).height, greaterThanOrEqualTo(48));
        expect(t.getRect(text).right, lessThanOrEqualTo(t.getRect(cell).right));
      }
      expect(t.widget<Text>(find.text('Exam')).style?.fontSize, 11);
      expect(t.widget<Text>(find.text('Class Attendance')).style!.fontSize,
          lessThanOrEqualTo(11));
      semantics.dispose();
      expect(t.takeException(), isNull);
    });
  }
  testWidgets(
      'enlarged text keeps requested size and all semantic actions in fallback',
      (t) async {
    t.view.physicalSize = const Size(320, 420);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final semantics = t.ensureSemantics();
    await t.pumpWidget(MaterialApp(
        theme: AppConstants.lightTheme,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.8),
                disableAnimations: true),
            child: child!),
        home: Scaffold(
            bottomNavigationBar: const SizedBox(height: 56),
            floatingActionButton: DashboardQuickActions(actions: [
              for (final label in labels)
                DashboardAction(
                    label: label, icon: Icons.school_outlined, onTap: () {})
            ]))));
    await t.tap(find.byKey(const ValueKey('dashboard-quick-actions-open')));
    await t.pumpAndSettle();
    final grid = find.byType(GridView);
    expect(grid, findsOneWidget);
    for (final label in ['Add Student', 'Class Attendance']) {
      expect(t.widget<Text>(find.text(label)).style?.fontSize, 11);
      expect(
          t.renderObject<RenderParagraph>(find.text(label)).didExceedMaxLines,
          false,
          reason: 'Enlarged $label must stay readable');
      expect(find.bySemanticsLabel(label), findsOneWidget);
    }
    await t.scrollUntilVisible(find.text('Platform Admin'), 70,
        scrollable:
            find.descendant(of: grid, matching: find.byType(Scrollable)));
    expect(find.bySemanticsLabel('Platform Admin'), findsOneWidget);
    semantics.dispose();
    expect(t.takeException(), isNull);
  });
}
