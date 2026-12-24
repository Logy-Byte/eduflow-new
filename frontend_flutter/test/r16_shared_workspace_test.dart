import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/widgets/attendance_month_calendar.dart';
import 'package:eduflow_app/widgets/eduflow_edit_guard.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets(
        'attendance calendar actual dates, direct year picker and responsive $width',
        (t) async {
      await t.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(MaterialApp(
          theme:
              width == 390 ? AppConstants.darkTheme : AppConstants.lightTheme,
          home: Scaffold(
              body: MediaQuery(
                  data: MediaQueryData(
                      size: Size(width, 800),
                      textScaler: TextScaler.linear(1.2),
                      disableAnimations: true),
                  child: SingleChildScrollView(
                      child: AttendanceMonthCalendar(approvedLeaves: const [
                    {
                      'status': 'approved',
                      'start_date': '2026-12-07',
                      'end_date': '2026-12-08'
                    },
                    {
                      'status': 'pending',
                      'start_date': '2026-12-09',
                      'end_date': '2026-12-10'
                    }
                  ], records: const [
                    {'date': '2026-12-03', 'status': 'present'},
                    {'date': '2026-12-04', 'status': 'absent'},
                    {'date': '2026-12-05', 'status': 'leave'},
                  ]))))));
      await t.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      await t.tap(find.text('4'));
      await t.pumpAndSettle();
      expect(find.textContaining('Absent'), findsWidgets);
      await t.tap(find.text('8'));
      await t.pumpAndSettle();
      expect(find.textContaining('Dec 8, 2026 · Leave'), findsOneWidget);
      await t.tap(find.text('9'));
      await t.pumpAndSettle();
      expect(find.textContaining('Dec 9, 2026 · No record'), findsOneWidget);
      await t.tap(find.byTooltip('Previous month'));
      await t.pumpAndSettle();
      expect(find.text('November 2026'), findsOneWidget);
      await t.tap(find.text('November 2026'));
      await t.pumpAndSettle();
      expect(find.text('Choose year, month and date'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets(
      'unsaved sheet: safe back, keep editing, discard and return result',
      (t) async {
    t.view.physicalSize = const Size(320, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    String? result;
    await t.pumpWidget(MaterialApp(
        theme: AppConstants.lightTheme,
        home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    child: const Text('Open'),
                    onPressed: () async {
                      result = await showEduFlowForm<String>(
                          context: context,
                          builder: (ctx) => EduFlowDirtyGuard(
                              dirty: true,
                              child: EduFlowFormSheet(
                                  title: 'Edit record',
                                  body: const Text('Draft content'),
                                  actions: [
                                    TextButton(
                                        onPressed: () => Navigator.maybePop(
                                            ctx, 'discarded'),
                                        child: const Text('Cancel draft'))
                                  ])));
                    })))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await t.tap(find.text('Cancel draft'));
    await t.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await t.tap(find.text('Keep editing'));
    await t.pumpAndSettle();
    expect(find.text('Draft content'), findsOneWidget);
    await t.tap(find.text('Cancel draft'));
    await t.pumpAndSettle();
    await t.tap(find.text('Discard changes'));
    await t.pumpAndSettle();
    expect(result, 'discarded');
    expect(find.text('Open'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'paginator clamps invalid jump, changes page and size on compact display',
      (t) async {
    await t.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    var page = 0, size = 20;
    await t.pumpWidget(MaterialApp(
        theme: AppConstants.darkTheme,
        home: Scaffold(
            body: StatefulBuilder(
                builder: (_, update) => Padding(
                    padding: const EdgeInsets.all(16),
                    child: EduFlowPaginator(
                        totalItems: 57,
                        page: page,
                        pageSize: size,
                        onPageChanged: (p) => update(() => page = p),
                        onPageSizeChanged: (s) => update(() {
                              size = s;
                              page = 0;
                            })))))));
    expect(find.text('1–20 of 57'), findsOneWidget);
    await t.tap(find.byTooltip('Go to page'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('pagination-page-input')), '3');
    await t.tap(find.text('Go'));
    await t.pumpAndSettle();
    expect(page, 2);
    expect(find.text('41–57 of 57'), findsOneWidget);
    await t.tap(find.byTooltip('Go to page'));
    await t.pumpAndSettle();
    await t.enterText(
        find.byKey(const ValueKey('pagination-page-input')), '999');
    await t.pumpAndSettle();
    expect(
        t
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Go'))
            .onPressed,
        isNull);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(page, 2);
    expect(t.takeException(), isNull);
  });
}
