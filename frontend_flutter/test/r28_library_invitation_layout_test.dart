import 'dart:convert';

import 'package:eduflow_app/screens/inter_school_events_screen.dart';
import 'package:eduflow_app/screens/library_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';
import 'package:eduflow_app/widgets/module_directory_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String key) =>
      key == 'library.manage' || key == 'library.issue';
}

http.Response _json(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});

Future<http.Response> _request(http.Request request) async {
  expect(request.method, 'GET'); // No invitations, loans, or other writes.
  if (request.url.path.endsWith('/library/books')) {
    return _json(List.generate(
        24,
        (i) => {
              'id': i + 1,
              'title': 'Book ${i + 1}',
              'author': 'Sample Writer',
              'total_copies': 8,
              'available_copies': 5,
            }));
  }
  if (request.url.path.endsWith('/library/issues')) {
    return _json(List.generate(
        24,
        (i) => {
              'id': i + 1,
              'book_title': 'Loan ${i + 1}',
              'user_name': 'Sample borrower',
              'due_date': '2030-01-01',
              'status': 'issued',
            }));
  }
  if (request.url.path.endsWith('/events/invitations')) {
    return _json(List.generate(
        24,
        (i) => {
              'id': i + 1,
              'host_school': 'Sample Academy',
              'status': 'invited',
              'event': {
                'title': 'Invite ${i + 1}',
                'start_date': '2030-01-01',
                'location': 'Sample campus'
              }
            }));
  }
  return _json([]);
}

Future<void> _mount(WidgetTester t, Widget screen) async {
  await t.pumpWidget(const SizedBox());
  await t.pumpAndSettle();
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(), child: MaterialApp(home: screen)));
  await t.pumpAndSettle();
}

Rect _card(WidgetTester t, String title, Type type) => t.getRect(
    find.ancestor(of: find.text(title), matching: find.byType(type)).first);

void _check(WidgetTester t, double width, String prefix, Type cardType) {
  final a = _card(t, '$prefix 1', cardType);
  final b = _card(t, '$prefix 2', cardType);
  expect(a.width, closeTo(b.width, 1));
  if (width < 700) {
    expect(b.top, greaterThan(a.top));
  } else {
    expect(b.top, closeTo(a.top, 1));
    expect(b.left, greaterThanOrEqualTo(a.right));
    expect(a.width, lessThan(width / 2));
  }
  expect(t.takeException(), isNull);
}

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
        'catalog, loans and invitation cards adapt at ${width.toInt()} logical px',
        (t) async {
      t.view.physicalSize = Size(width, 840);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await _mount(t, const LibraryScreen());
        _check(t, width, 'Book', EduFlowCard);
        await t.tap(find.text('Books out'));
        await t.pumpAndSettle();
        _check(t, width, 'Loan', ModuleDirectoryRow);
        await t.tap(find.text('Loan 1'));
        await t.pumpAndSettle();
        expect(find.text('Borrower'), findsOneWidget);
        expect(find.text('Return'), findsOneWidget);
        expect(t.takeException(), isNull);
        await _mount(t, const InterSchoolEventsScreen());
        _check(t, width, 'Invite', EduFlowCard);
        await t.tap(find.text('Invite 1'));
        await t.pumpAndSettle();
        expect(find.text('Invitation details'), findsOneWidget);
        await t.tap(find.text('Accept'));
        await t.pumpAndSettle();
        expect(find.text('Accept this invitation?'), findsOneWidget);
        await t.tap(find.text('Cancel'));
        await t.pumpAndSettle();
        expect(find.text('Invitation details'), findsOneWidget);
        expect(t.takeException(), isNull);
      }, () => MockClient(_request));
    });
  }
}
