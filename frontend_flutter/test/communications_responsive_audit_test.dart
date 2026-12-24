import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/communications_screen.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/rounded_expandable_search.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';

class _Auth extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String permission) => true;
}

class _Viewer extends _Auth {
  @override
  bool hasPermission(String permission) => permission != 'communications.send';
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
          expect(find.text('Delivery Logs'), findsOneWidget);
          expect(find.text('Communications hub'), findsNothing);
          expect(find.byTooltip('Refresh logs'), findsNothing);
          expect(find.text('Message channel'), findsNothing);
          expect(find.byType(TextFormField), findsNothing);
          expect(find.byType(RoundedExpandableSearch), findsOneWidget);
          expect(find.text('Parent 1@school.edu'), findsOneWidget);
          expect(find.text('Parent 11@school.edu'), findsNothing);
          await tester.tap(find.text('Parent 1@school.edu'));
          await tester.pumpAndSettle();
          expect(find.text('Dispatch details'), findsOneWidget);
          expect(find.text('Dispatch record 1'), findsOneWidget);
          expect(find.byTooltip('Edit record'), findsNothing);
          expect(find.byTooltip('Delete record'), findsNothing);
          await tester.pageBack();
          await tester.pumpAndSettle();
          await _reveal(tester, find.byType(EduFlowPaginator));
          final next = find.byTooltip('Next page');
          await _reveal(tester, next);
          expect(tester.takeException(), isNull);
          await tester.tap(next);
          await tester.pumpAndSettle();
          expect(find.text('Parent 11@school.edu'), findsOneWidget);
          await _reveal(tester, find.text('New message'));
          await tester.tap(find.text('New message'));
          await tester.pumpAndSettle();
          expect(find.text('Message channel'), findsOneWidget);
          final voice = find.text('Voice call');
          await _reveal(tester, voice);
          await tester.tap(voice);
          await tester.pumpAndSettle();
          final message =
              find.byKey(const ValueKey('communication-message-input'));
          await _reveal(tester, message);
          await tester.enterText(message, 'Please attend tomorrow.');
          expect(tester.takeException(), isNull);
          final callMode = find.byWidgetPredicate(
              (w) => w is StudentFormLabel && w.text == 'Voice Call Mode');
          await _reveal(tester, callMode);
          expect(tester.takeException(), isNull);
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(find.text('Unsaved changes'), findsOneWidget);
          await tester.tap(find.text('Discard changes'));
          await tester.pumpAndSettle();
          await _reveal(tester, find.text('Campaigns'));
          await tester.tap(find.text('Campaigns'));
          await tester.pumpAndSettle();
          expect(find.text('Attendance reminders'), findsOneWidget);
          await tester.tap(find.text('Attendance reminders'));
          await tester.pumpAndSettle();
          expect(find.text('Campaign details'), findsOneWidget);
          expect(find.text('Pause'), findsOneWidget);
          await tester.pageBack();
          await tester.pumpAndSettle();
          await _reveal(tester, find.text('Opt-outs'));
          await tester.tap(find.text('Opt-outs'));
          await tester.pumpAndSettle();
          expect(find.text('parent@example.edu'), findsOneWidget);
          await _reveal(tester, find.text('Add DND'));
          expect(find.byKey(const ValueKey('communication-opt-out-target')),
              findsNothing);
          await tester.tap(find.text('parent@example.edu'));
          await tester.pumpAndSettle();
          expect(find.text('Opt-out details'), findsOneWidget);
          expect(find.byTooltip('Delete record'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
            () => MockClient((req) async => http.Response(
                jsonEncode(_fixture(req.url.path)), 200,
                headers: {'content-type': 'application/json'})));
      });
    }
  }

  testWidgets('compact actual shell shows one header and pulls to refresh',
      (t) async {
    await t.binding.setSurfaceSize(const Size(390, 840));
    addTearDown(() => t.binding.setSurfaceSize(null));
    var reads = 0;
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Auth(),
        child: MaterialApp(
            home: AppShell(
          selectedIndex: AppShell.destinations
              .indexWhere((d) => d.title == 'Communications'),
          onDestinationSelected: (_) {},
          scaffoldKey: GlobalKey<ScaffoldState>(),
          onDrawerChanged: (_) {},
          child: const CommunicationsScreen(),
        )),
      ));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('shell-page-title')), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(CommunicationsScreen),
              matching: find.byType(AppBar)),
          findsNothing);
      expect(find.text('Communications hub'), findsNothing);
      expect(reads, 1);
      await t.dragFrom(const Offset(160, 205), const Offset(0, 200));
      await t.pumpAndSettle();
      expect(reads, 2);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
        () => MockClient((req) async {
              if (req.url.path.endsWith('/communications/logs')) reads++;
              return http.Response(jsonEncode(_fixture(req.url.path)), 200,
                  headers: {'content-type': 'application/json'});
            }));
  });

  testWidgets(
      'real nested actions, explicit create form, and mock API payloads',
      (t) async {
    await t.binding.setSurfaceSize(const Size(390, 840));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final campaigns = [
      Map<String, dynamic>.from(
          (_fixture('/communications/campaigns') as List).first as Map)
    ];
    final optOuts = [
      Map<String, dynamic>.from(
          (_fixture('/communications/opt-out') as List).first as Map)
    ];
    final writes = <String>[];
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Auth(),
        child: const MaterialApp(home: CommunicationsScreen()),
      ));
      await t.pumpAndSettle();
      expect(writes, isEmpty);
      await t.tap(find.text('Campaigns'));
      await t.pumpAndSettle();
      await t.tap(find.text('Attendance reminders'));
      await t.pumpAndSettle();
      await t.tap(find.text('Pause'));
      await t.pumpAndSettle();
      expect(campaigns.first['status'], 'paused');
      expect(writes.single, 'POST /communications/campaigns/1/status');
      await t.tap(find.byTooltip('Campaign actions'));
      await t.pumpAndSettle();
      await t.tap(find.text('Resume'));
      await t.pumpAndSettle();
      expect(campaigns.first['status'], 'active');
      await t.tap(find.text('New campaign'));
      await t.pumpAndSettle();
      final name = find.byKey(const ValueKey('communication-campaign-name'));
      expect(name, findsOneWidget);
      await _reveal(t, find.text('Save campaign'));
      expect(
          t
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Save campaign'))
              .onPressed,
          isNull);
      expect(writes, hasLength(2));
      await _reveal(t, name);
      await t.enterText(name, 'Sample parent meeting');
      final message = find.byKey(const ValueKey('communication-message-input'));
      await _reveal(t, message);
      await t.enterText(message, 'A fictional parent meeting notice.');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await _reveal(t, find.text('Save campaign'));
      expect(find.text('Save campaign').hitTestable(), findsOneWidget);
      await t.tap(find.text('Save campaign'));
      await t.pumpAndSettle();
      expect(campaigns.last['name'], 'Sample parent meeting');
      expect(find.text('Sample parent meeting'), findsOneWidget);
      await _reveal(t, find.text('Opt-outs'));
      await t.tap(find.text('Opt-outs'));
      await t.pumpAndSettle();
      await t.tap(find.text('parent@example.edu'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Delete record'));
      await t.pumpAndSettle();
      expect(find.text('Remove opt-out?'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(optOuts, hasLength(1));
      await t.tap(find.byTooltip('Opt-out actions'));
      await t.pumpAndSettle();
      await t.tap(find.text('Remove opt-out'));
      await t.pumpAndSettle();
      await t.tap(find.text('Remove'));
      await t.pumpAndSettle();
      expect(optOuts, isEmpty);
      await t.tap(find.text('Add DND'));
      await t.pumpAndSettle();
      final submit = find.widgetWithText(FilledButton, 'Add DND');
      expect(t.widget<FilledButton>(submit).onPressed, isNull);
      await t.enterText(
          find.byKey(const ValueKey('communication-opt-out-target')),
          'sample@example.invalid');
      await t.pumpAndSettle();
      await t.tap(submit);
      await t.pumpAndSettle();
      expect(optOuts.single['target'], 'sample@example.invalid');
      expect(find.text('sample@example.invalid'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
        () => MockClient((req) async {
              final path = req.url.path;
              Object response = _fixture(path);
              if (req.method != 'GET')
                writes.add(
                    '${req.method} ${path.replaceFirst(RegExp(r'^.*(?=/communications/)'), '')}');
              if (path.endsWith('/communications/campaigns/1/status')) {
                campaigns.first['status'] =
                    (jsonDecode(req.body) as Map)['status'];
                response = campaigns.first;
              } else if (path.endsWith('/communications/campaigns')) {
                if (req.method == 'POST') {
                  campaigns.add({
                    'id': 2,
                    'status': 'active',
                    ...Map<String, dynamic>.from(jsonDecode(req.body) as Map)
                  });
                }
                response = campaigns;
              } else if (path.endsWith('/communications/opt-out/1') &&
                  req.method == 'DELETE') {
                optOuts.clear();
                response = {'ok': true};
              } else if (path.endsWith('/communications/opt-out')) {
                if (req.method == 'POST') {
                  optOuts.add({
                    'id': 2,
                    ...Map<String, dynamic>.from(jsonDecode(req.body) as Map)
                  });
                }
                response = optOuts;
              }
              return http.Response(jsonEncode(response), 200,
                  headers: {'content-type': 'application/json'});
            }));
  });

  testWidgets('view-only users see directories, not mutating actions',
      (t) async {
    await t.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Viewer(),
        child: const MaterialApp(home: CommunicationsScreen()),
      ));
      await t.pumpAndSettle();
      expect(find.text('New message'), findsNothing);
      await _reveal(t, find.text('Campaigns'));
      await t.tap(find.text('Campaigns'));
      await t.pumpAndSettle();
      expect(find.text('New campaign'), findsNothing);
      await t.tap(find.byTooltip('Campaign actions'));
      await t.pumpAndSettle();
      expect(find.text('View details'), findsOneWidget);
      expect(find.text('Pause'), findsNothing);
      await t.tap(find.text('View details'));
      await t.pumpAndSettle();
      expect(find.text('Campaign details'), findsOneWidget);
      expect(find.text('Pause'), findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
      await _reveal(t, find.text('Opt-outs'));
      await t.tap(find.text('Opt-outs'));
      await t.pumpAndSettle();
      expect(find.text('Add DND'), findsNothing);
      await t.tap(find.text('parent@example.edu'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Delete record'), findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
        () => MockClient((req) async {
              expect(req.method, 'GET');
              return http.Response(jsonEncode(_fixture(req.url.path)), 200,
                  headers: {'content-type': 'application/json'});
            }));
  });
}
