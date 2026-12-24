import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/holidays_events_screen.dart';
import 'package:eduflow_app/screens/inter_school_events_screen.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String _) => true;
}

Future<void> _mount(WidgetTester t, Widget screen) async {
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(), child: MaterialApp(home: screen)));
  await t.pumpAndSettle();
}

http.Response _json(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});
void main() {
  for (final width in [320.0, 390.0, 430.0, 1200.0]) {
    testWidgets('holiday date controls stay in bounds mobile/desktop $width',
        (t) async {
      t.view.physicalSize = Size(width, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await _mount(t, const HolidaysEventsScreen());
        await t.tap(find.text('Add holiday'));
        await t.pumpAndSettle();
        expect(find.byType(EduFlowFormSheet), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);
        if (width < 640) expect(find.byType(BottomSheet), findsOneWidget);
        final from = find.byKey(const ValueKey('holiday-from-date')),
            to = find.byKey(const ValueKey('holiday-to-date'));
        await t.ensureVisible(to);
        await t.pumpAndSettle();
        final fr = t.getRect(from), tr = t.getRect(to);
        expect(fr.left, greaterThanOrEqualTo(0));
        expect(tr.right, lessThanOrEqualTo(width));
        if (width < 640) {
          expect(tr.top - fr.bottom, greaterThanOrEqualTo(9));
          expect(fr.width, greaterThan(200));
        }
        expect(t.takeException(), isNull);
        await t.tap(to);
        await t.pumpAndSettle();
        expect(find.text('Choose a date'), findsOneWidget);
        await t.tap(find.text('Choose date'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }, () => MockClient((_) async => _json([])));
    });
    testWidgets('invite FAB, adapted form and stable event selection $width',
        (t) async {
      t.view.physicalSize = Size(width, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await _mount(t, const InterSchoolEventsScreen());
        expect(find.byType(FloatingActionButton), findsOneWidget);
        await t.tap(find.text('Invite school'));
        await t.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(EduFlowFormSheet), findsOneWidget);
        if (width < 640) expect(find.byType(BottomSheet), findsOneWidget);
        final field = find.widgetWithText(TextField, 'EduFlow subdomain');
        final dropdown = find.byWidgetPredicate((w) =>
            w is EduFlowSearchSelect<String> &&
            w.decoration.label is StudentFormLabel &&
            (w.decoration.label as StudentFormLabel).text == 'Event');
        expect(t.getRect(field).top - t.getRect(dropdown).bottom,
            greaterThanOrEqualTo(12));
        await t.tap(dropdown);
        await t.pumpAndSettle();
        await t.tap(find.textContaining('Sports meeting').last);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.enterText(field, 'test-school');
        await t.pumpAndSettle();
        final invite = find.widgetWithText(FilledButton, 'Invite');
        expect(t.widget<FilledButton>(invite).onPressed, isNotNull);
        if (width < 640) {
          t.view.viewInsets = const FakeViewPadding(bottom: 350);
          await t.pumpAndSettle();
          expect(t.getRect(field).bottom, lessThanOrEqualTo(430));
          t.view.resetViewInsets();
          await t.pumpAndSettle();
        }
        await t.tap(find.text('Cancel'));
        await t.pumpAndSettle();
        expect(find.text('Unsaved changes'), findsOneWidget);
        await t.tap(find.text('Discard changes'));
        await t.pumpAndSettle();
        expect(find.byType(FloatingActionButton), findsOneWidget);
        expect(t.takeException(), isNull);
      },
          () => MockClient((req) async => _json(req.url.path.endsWith('/events')
              ? [
                  {
                    'id': 7,
                    'title': 'Sports meeting',
                    'event_type': 'sports',
                    'start_date': '2026-12-23'
                  }
                ]
              : [])));
    });
  }
}
