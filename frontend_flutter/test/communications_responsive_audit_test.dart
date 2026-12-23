import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/communications_screen.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String permission) => true;
}

Object _fixture(String path) {
  if (path.endsWith('/communications/categories'))
    return {
      'categories': {
        'general': {'label': 'General Notices'},
        'fees': {'label': 'Fees, Invoices & Receipts'}
      },
      'presets': [
        {
          'label': 'Parent meeting',
          'category': 'general',
          'subject': 'PTM',
          'text': 'Meeting tomorrow'
        }
      ],
    };
  if (path.endsWith('/classes'))
    return [
      {'id': 1, 'name': 'Grade 8', 'section': 'A'}
    ];
  if (path.endsWith('/communications/logs'))
    return List.generate(
        23,
        (i) => {
              'id': i + 1,
              'channel': 'email',
              'category': 'fees',
              'recipient_target': 'Parent ${i + 1}@school.edu',
              'message_preview': 'Dispatch record ${i + 1}',
              'status': 'sent',
            });
  if (path.endsWith('/communications/campaigns'))
    return [
      {
        'id': 1,
        'name': 'Attendance reminders',
        'status': 'active',
        'channel': 'sms',
        'calling_hours_start': '08:00',
        'calling_hours_end': '16:00',
        'max_retries': 2
      }
    ];
  if (path.endsWith('/communications/opt-out'))
    return [
      {
        'id': 1,
        'target': 'parent@example.edu',
        'channel': 'all',
        'reason': 'Opted out'
      }
    ];
  return [];
}

Future<void> _reveal(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 390.0, 430.0, 1200.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('communications at $width / ${brightness.name}',
          (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await http.runWithClient(() async {
          await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Auth(),
            child: MaterialApp(
                theme: ThemeData(brightness: brightness, useMaterial3: true),
                home: const CommunicationsScreen()),
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final voice = find.text('Voice call');
          await _reveal(tester, voice);
          await tester.tap(voice);
          await tester.pumpAndSettle();
          final message = find.widgetWithText(TextField, 'Message Content');
          await _reveal(tester, message);
          await tester.enterText(message, 'Please attend tomorrow.');
          expect(tester.takeException(), isNull);
          await _reveal(tester, find.text('Voice Call Mode'));
          expect(tester.takeException(), isNull);
          await _reveal(tester, find.text('Delivery Logs'));
          await tester.tap(find.text('Delivery Logs'));
          await tester.pumpAndSettle();
          expect(find.text('Dispatch record 1'), findsOneWidget);
          expect(find.text('Dispatch record 11'), findsNothing);
          await _reveal(tester, find.byType(EduFlowPaginator));
          expect(tester.takeException(), isNull);
          await tester.tap(find.byTooltip('Next page'));
          await tester.pumpAndSettle();
          expect(find.text('Dispatch record 11'), findsOneWidget);
          await _reveal(tester, find.text('Campaigns'));
          await tester.tap(find.text('Campaigns'));
          await tester.pumpAndSettle();
          expect(find.text('Attendance reminders'), findsOneWidget);
          await _reveal(tester, find.text('Add DND'));
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
            () => MockClient((req) async => http.Response(
                jsonEncode(_fixture(req.url.path)), 200,
                headers: {'content-type': 'application/json'})));
      });
    }
  }
}
