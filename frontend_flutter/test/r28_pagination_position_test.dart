import 'package:eduflow_app/widgets/eduflow_paginator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    testWidgets('pagination stays at bottom right at width $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var page = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              const SizedBox(height: 100),
              const Text('Last record', key: ValueKey('last-record')),
              StatefulBuilder(
                  builder: (context, setState) => EduFlowPaginator(
                        totalItems: 45,
                        page: page,
                        pageSize: 20,
                        onPageChanged: (value) => setState(() => page = value),
                        onPageSizeChanged: (_) {},
                      )),
            ],
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final footer =
          tester.getRect(find.byKey(const ValueKey('pagination-bar')));
      final navigation =
          tester.getRect(find.byKey(const ValueKey('pagination-navigation')));
      final record = tester.getRect(find.byKey(const ValueKey('last-record')));
      expect(footer.top, greaterThanOrEqualTo(record.bottom));
      expect(navigation.right, closeTo(footer.right, 1));
      expect(find.byTooltip('Next page').hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();
      expect(find.text('Page 2 / 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
