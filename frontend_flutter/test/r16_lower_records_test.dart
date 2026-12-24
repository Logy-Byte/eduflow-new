import 'package:eduflow_app/widgets/eduflow_spring_switch.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/notices_screen.dart';
import 'package:eduflow_app/screens/library_screen.dart';
import 'package:eduflow_app/screens/missing_documents_screen.dart';
import 'package:eduflow_app/screens/notification_policy_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

class _Auth extends AuthProvider {
  final bool manage;
  _Auth(this.manage);
  @override
  bool hasPermission(String _) => manage;
}

Future<void> _pump(WidgetTester t, Widget screen, Map<String, Object> fixture,
    {bool manage = false}) async {
  t.view.physicalSize = const Size(320, 820);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await http.runWithClient(() async {
    await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Auth(manage),
        child: MaterialApp(theme: ThemeData.dark(), home: screen)));
    await t.pumpAndSettle();
  },
      () => MockClient((r) async {
            Object data = [];
            for (final e in fixture.entries) {
              if (r.url.path.endsWith(e.key)) data = e.value;
            }
            return http.Response(jsonEncode(data), 200,
                headers: {'content-type': 'application/json'});
          }));
}

void main() {
  testWidgets(
      'notice reader search and details expose full content but no editing',
      (t) async {
    await _pump(t, const NoticesScreen(), {
      '/notices': [
        {
          'id': 1,
          'title': 'Annual notice',
          'content': 'A long announcement with full text.'
        },
        {'id': 2, 'title': 'Exam reminder', 'content': 'Other announcement'}
      ]
    });
    await t.enterText(find.byType(TextField).first, 'Annual');
    await t.pumpAndSettle();
    expect(find.text('Exam reminder'), findsNothing);
    await t.tap(find.text('Annual notice'));
    await t.pumpAndSettle();
    expect(find.text('Notice details'), findsOneWidget);
    expect(find.text('A long announcement with full text.'), findsOneWidget);
    expect(find.byTooltip('Edit record'), findsNothing);
    expect(find.byTooltip('Delete record'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'library book details keeps manager edit/delete explicit and dirty cancel protected',
      (t) async {
    await _pump(
        t,
        const LibraryScreen(),
        {
          '/library/books': [
            {
              'id': 1,
              'title': 'Geometry',
              'author': 'Author',
              'isbn': 'ABC',
              'total_copies': 4,
              'available_copies': 3
            }
          ]
        },
        manage: true);
    await t.tap(find.text('Geometry'));
    await t.pumpAndSettle();
    expect(find.text('Book details'), findsOneWidget);
    expect(find.byTooltip('Delete record'), findsOneWidget);
    await t.tap(find.byTooltip('Edit record'));
    await t.pumpAndSettle();
    expect(find.text('Edit book'), findsOneWidget);
    await t.enterText(
        find.widgetWithText(TextFormField, 'Title *'), 'Geometry revised');
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Cancel'));
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await t.tap(find.text('Discard changes'));
    await t.pumpAndSettle();
    expect(find.text('Geometry'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'missing documents searches loaded names and uses local pagination',
      (t) async {
    final records = List.generate(
        25,
        (i) => {
              'student_name': 'Student $i',
              'roll_number': '$i',
              'missing': ['Admission form']
            });
    await _pump(
        t, const MissingDocumentsScreen(), {'/admissions/missing': records});
    expect(find.text('1–20 of 25'), findsNothing);
    await t.scrollUntilVisible(find.text('1–20 of 25'), 250,
        scrollable: find.byType(Scrollable).last);
    await t.ensureVisible(find.byTooltip('Next page'));
    await t.pumpAndSettle();
    expect(find.text('1–20 of 25'), findsOneWidget);
    await t.tap(find.byTooltip('Next page'));
    await t.pumpAndSettle();
    expect(find.text('Student 20'), findsOneWidget);
    await t.scrollUntilVisible(find.text('21–25 of 25'), 200,
        scrollable: find.byType(Scrollable).last);
    expect(find.text('21–25 of 25'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'Student 1');
    await t.pumpAndSettle();
    expect(find.text('Student 20'), findsNothing);
    expect(
        find.byWidgetPredicate(
            (widget) => widget is Text && widget.data == 'Student 1'),
        findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'policy defaults read-only even for manager, then explicit edit enables controls',
      (t) async {
    await _pump(
        t,
        const NotificationPolicyScreen(),
        {
          '/notification-policy': {
            'events': {
              'test': {
                'label': 'Test event',
                'roles': ['parent'],
                'channels': ['email'],
                'severity': 'normal',
                'enabled': true
              }
            },
            'channels': ['email'],
            'severities': ['normal'],
            'roles': ['parent']
          }
        },
        manage: true);
    await t.tap(find.text('Test event'));
    await t.pumpAndSettle();
    final toggle = find.byType(EduFlowSpringSwitchTile);
    expect(toggle, findsNothing);
    expect(find.text('Enabled'), findsOneWidget);
    await t.tap(find.byTooltip('Edit notification policy'));
    await t.pumpAndSettle();
    expect(t.widget<EduFlowSpringSwitchTile>(toggle).onChanged, isNotNull);
    expect(t.takeException(), isNull);
  });
}
