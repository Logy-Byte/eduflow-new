import 'dart:convert';

import 'package:eduflow_app/screens/accounting_screen.dart';
import 'package:eduflow_app/screens/achievements_screen.dart';
import 'package:eduflow_app/screens/notices_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/eduflow_module_scaffold.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';
import 'package:eduflow_app/widgets/module_directory_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Owner extends AuthProvider {
  @override
  bool hasPermission(String _) => true;
  @override
  bool get isAuthenticated => true;
}

http.Response _json(Object value) => http.Response(jsonEncode(value), 200,
    headers: {'content-type': 'application/json'});

void _size(WidgetTester t, double width) {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
}

Widget _shell(String title, Widget screen, {bool largeText = false}) {
  final index =
      AppShell.destinations.indexWhere((entry) => entry.title == title);
  return ChangeNotifierProvider<AuthProvider>(
    create: (_) => _Owner(),
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(largeText ? 1.5 : 1),
        ),
        child: child!,
      ),
      home: AppShell(
        selectedIndex: index,
        scaffoldKey: GlobalKey<ScaffoldState>(),
        onDestinationSelected: (_) {},
        onDrawerChanged: (_) {},
        child: screen,
      ),
    ),
  );
}

Widget _sampleDirectory({int count = 5}) => EduFlowModuleScaffold(
      title: 'Awards and matches',
      subtitle: '',
      icon: Icons.emoji_events_outlined,
      maxContentWidth: 1240,
      body: EduFlowModuleListView.separated(
        adaptiveDirectory: true,
        fullWidthTrailingItems: 1,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: count + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          if (index == count) {
            return EduFlowPaginator(
              key: const ValueKey('directory-footer'),
              totalItems: 24,
              page: 0,
              pageSize: 5,
              onPageChanged: (_) {},
              onPageSizeChanged: (_) {},
            );
          }
          return SizedBox(
            key: ValueKey('record-$index'),
            height: 64,
            child: Card(child: Text('Record $index')),
          );
        },
      ),
    );

void main() {
  for (final (width, columns) in [
    (390.0, 1),
    (768.0, 2),
    (1024.0, 2),
    (1280.0, 2),
    (1920.0, 3),
  ]) {
    testWidgets(
        'actual constrained directory reflows $width to $columns column(s), pager stays full',
        (t) async {
      _size(t, width);
      addTearDown(t.view.reset);
      await t.pumpWidget(_shell('Awards and matches', _sampleDirectory()));
      await t.pumpAndSettle();
      Rect record(int i) => t.getRect(find.byKey(ValueKey('record-$i')));
      final first = record(0), second = record(1), last = record(4);
      final footer = t.getRect(find.byKey(const ValueKey('directory-footer')));
      if (columns == 1) {
        expect(second.top, greaterThan(first.bottom));
        expect(second.left, closeTo(first.left, 1));
        expect(footer.width, greaterThanOrEqualTo(first.width - 1));
      } else {
        expect(second.top, closeTo(first.top, 1));
        expect(second.left - first.right, closeTo(12, 1));
        expect(first.width, greaterThanOrEqualTo(330));
        expect(first.width, closeTo(second.width, 1));
        expect(footer.width, greaterThan(first.width * 1.8));
        if (columns == 2) {
          // Odd final card sits symmetrically between the actual content
          // edges rather than leaving all unused width at the right.
          expect(last.center.dx, closeTo(footer.center.dx, 1));
        } else {
          final third = record(2);
          expect(third.top, closeTo(first.top, 1));
          expect(third.left - second.right, closeTo(12, 1));
          final fourth = record(3);
          expect((fourth.left + last.right) / 2, closeTo(footer.center.dx, 1));
        }
      }
      expect(t.takeException(), isNull);
    });
  }

  for (final count in [1, 2]) {
    testWidgets('sparse initial $count cards start in first desktop column',
        (t) async {
      _size(t, 1920);
      addTearDown(t.view.reset);
      await t.pumpWidget(
          _shell('Awards and matches', _sampleDirectory(count: count)));
      await t.pumpAndSettle();
      final first = t.getRect(find.byKey(const ValueKey('record-0')));
      final footer = t.getRect(find.byKey(const ValueKey('directory-footer')));
      expect(first.left, closeTo(footer.left, 1));
      expect(first.width, lessThan(footer.width / 2));
      if (count == 2) {
        final next = t.getRect(find.byKey(const ValueKey('record-1')));
        expect(next.left - first.right, closeTo(12, 1));
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('large text deliberately keeps one readable directory column',
      (t) async {
    _size(t, 1280);
    addTearDown(t.view.reset);
    await t.pumpWidget(
        _shell('Awards and matches', _sampleDirectory(), largeText: true));
    await t.pumpAndSettle();
    expect(t.getRect(find.byKey(const ValueKey('record-1'))).top,
        greaterThan(t.getRect(find.byKey(const ValueKey('record-0'))).bottom));
    expect(t.takeException(), isNull);
  });

  for (final width in [768.0, 1024.0, 1920.0]) {
    testWidgets('real awards records and menu remain usable across $width',
        (t) async {
      _size(t, width);
      addTearDown(t.view.reset);
      final awards = List.generate(
          5,
          (i) => {
                'id': i + 1,
                'title': 'Synthetic award ${i + 1}',
                'student_name': 'Sample student ${i + 1}',
                'class_name': 'Grade 1 A',
                'category': 'academic',
                'level': 'school',
              });
      await http.runWithClient(() async {
        await t.pumpWidget(
            _shell('Awards and matches', const AchievementsScreen()));
        await t.pumpAndSettle();
        final rows = find.byType(ModuleDirectoryRow);
        expect(rows, findsNWidgets(5));
        final a = t.getRect(rows.at(0)), b = t.getRect(rows.at(1));
        expect(a.top, closeTo(b.top, 1));
        expect(b.left, greaterThan(a.right));
        await t.tap(find.text('Synthetic award 2'));
        await t.pumpAndSettle();
        expect(find.text('Award details'), findsOneWidget);
        expect(find.text('Sample student 2'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
          () => MockClient((request) async {
                return _json(request.url.path.endsWith('/achievements/awards')
                    ? awards
                    : []);
              }));
    });
  }

  testWidgets('real notices use desktop columns and open attached details',
      (t) async {
    _size(t, 1280);
    addTearDown(t.view.reset);
    await http.runWithClient(() async {
      await t.pumpWidget(_shell('Notice Board', const NoticesScreen()));
      await t.pumpAndSettle();
      final a = t.getRect(find.text('Sample notice 1'));
      final b = t.getRect(find.text('Sample notice 2'));
      expect(a.top, closeTo(b.top, 1));
      expect(b.left, greaterThan(a.right));
      await t.tap(find.text('Sample notice 2'));
      await t.pumpAndSettle();
      expect(find.text('Notice details'), findsOneWidget);
      expect(find.text('Notice body 2'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
        () => MockClient((request) async => _json(List.generate(
            5,
            (i) => {
                  'id': i + 1,
                  'title': 'Sample notice ${i + 1}',
                  'content': 'Notice body ${i + 1}',
                  'priority': 'normal',
                  'created_at': '2026-12-20',
                }))));
  });

  testWidgets('accounting wide breakdown uses right area for actual amounts',
      (t) async {
    _size(t, 1280);
    addTearDown(t.view.reset);
    await http.runWithClient(() async {
      await t.pumpWidget(_shell('Accounting export', const AccountingScreen()));
      await t.pumpAndSettle();
      final cash = t.getRect(find.text('cash'));
      final bank = t.getRect(find.text('bank'));
      expect(cash.top, closeTo(bank.top, 1));
      expect(bank.left - cash.left, greaterThan(200));
      final a = t.getRect(find.text('2026-12-21'));
      final b = t.getRect(find.text('2026-12-22'));
      expect(a.top, closeTo(b.top, 1));
      expect(b.left - a.left, greaterThan(200));
      expect(find.text('Download day book'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
        () => MockClient((request) async => _json({
              'receipts': 4,
              'total': 8700,
              'voided': 0,
              'voided_total': 0,
              'by_mode': {'cash': 3200, 'bank': 5500},
              'by_day': {'2026-12-21': 3200, '2026-12-22': 5500},
            })));
  });
}
