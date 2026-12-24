import 'package:eduflow_app/widgets/read_only_record_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets('semantic bus detail $width dark=$dark', (t) async {
        t.view.physicalSize = Size(width, 850);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        String? clipboard;
        t.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData')
            clipboard = (call.arguments as Map)['text'] as String;
          return null;
        });
        addTearDown(() => t.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null));
        RecordPageAction? result;
        await t.pumpWidget(MaterialApp(
          theme: dark
              ? ThemeData.dark(useMaterial3: true)
              : ThemeData.light(useMaterial3: true),
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.3),
                disableAnimations: dark,
              ),
              child: child!),
          home: Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                        onPressed: () async {
                          result = await showReadOnlyRecord(
                            context,
                            heading: 'Bus details',
                            title: 'QA-BUS-009',
                            icon: Icons.directions_bus_rounded,
                            metricLabel: 'Seat capacity',
                            fields: {
                              'Seat capacity': 32,
                              'Route': 'Sample East Loop',
                              'Driver': 'Sample Driver 009',
                              'Phone': '0000000009',
                            },
                            canEdit: true,
                            canDelete: true,
                          );
                        },
                        child: const Text('Open'),
                      ))),
        ));
        await t.tap(find.text('Open'));
        await t.pumpAndSettle();
        // At normal desktop text size the heading and small action set share
        // one line. Enlarged text deliberately keeps the full wrapping layout.
        final metric = find.byKey(const ValueKey('record-key-metric'));
        expect(
            find.descendant(of: metric, matching: find.text('Seat capacity')),
            findsOneWidget);
        expect(find.descendant(of: metric, matching: find.text('32')),
            findsOneWidget);
        expect(find.text('Sample Driver 009'), findsOneWidget);
        expect(find.text('Sample East Loop'), findsOneWidget);
        expect(find.byKey(const ValueKey('eduflow-vector-Info')), findsNothing);
        final phone = find.byTooltip('Copy phone');
        await t.ensureVisible(phone);
        await t.tap(phone);
        await t.pumpAndSettle();
        expect(clipboard, '0000000009');
        expect(find.text('Phone copied'), findsOneWidget);
        await t.ensureVisible(find.text('Edit'));
        await t.tap(find.text('Edit'));
        await t.pumpAndSettle();
        expect(result, RecordPageAction.edit);
        expect(t.takeException(), isNull);
      });
    }
  }
}
