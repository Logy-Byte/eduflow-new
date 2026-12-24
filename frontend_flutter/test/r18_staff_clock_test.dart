import 'package:eduflow_app/widgets/eduflow_pull_refresh.dart';
import 'dart:async';
import 'dart:convert';

import 'package:eduflow_app/screens/staff_operations_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ClockAuth extends AuthProvider {
  _ClockAuth(this.uid);
  final int uid;

  @override
  bool get isAuthenticated => true;

  @override
  UserProfile? get user => UserProfile(
        id: uid,
        email: 'clock@example.test',
        fullName: 'Same Staff Name',
        userType: 'staff',
        roleKey: 'teacher',
        roleName: 'Teacher',
        campusId: 1,
        permissions: const ['teachers.view'],
      );

  @override
  OrgProfile? get org => OrgProfile(
        id: 700,
        name: 'Clock Test',
        slug: 'clock-test',
        institutionType: 'k12_school',
        currency: 'INR',
        timezone: 'Asia/Kolkata',
        subscriptionStatus: 'active',
        planName: 'Test',
      );

  @override
  bool hasPermission(String permission) => permission == 'teachers.view';
}

const _buttonKey = ValueKey('staff-clock-action');
const _statusKey = ValueKey('staff-clock-status');

Future<void> _mount(WidgetTester t, _ClockAuth auth,
    {int generation = 0}) async {
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
    value: auth,
    child: MaterialApp(
      home: StaffOperationsScreen(key: ValueKey(generation)),
    ),
  ));
  await t.pump();
}

String _status(WidgetTester t) => t.widget<Text>(find.byKey(_statusKey)).data!;
FilledButton _clockButton(WidgetTester t) =>
    t.widget<FilledButton>(find.byKey(_buttonKey));
Future<void> _finish(WidgetTester t) async {
  EduFlowToast.dismiss(immediate: true);
  await t.pumpWidget(const SizedBox.shrink());
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final width in [320.0, 1200.0]) {
    testWidgets('clock responds once, persists and toggles at ${width.toInt()}',
        (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final uid = width.toInt();
      final auth = _ClockAuth(uid);
      var inCount = 0;
      var outCount = 0;
      Object? checkInBody;
      Object? checkOutBody;
      var attendanceReads = 0;
      final delayed = Completer<http.Response>();
      bool denyCheckout = false;
      bool offline = false;
      final records = <Map<String, Object?>>[];
      final scopeKey = 'eduflow_clock_v1_700_${uid}_1';

      await http.runWithClient(() async {
        await _mount(t, auth);
        await t.pumpAndSettle();
        expect(find.text('Check In Now'), findsOneWidget);
        expect(find.text('Check Out'), findsNothing);
        expect(find.text('Add Support Staff'), findsNothing);
        expect(_clockButton(t).onPressed, isNotNull);
        // Same-frame taps must not create two requests, even before rebuild.
        final firstCallback = _clockButton(t).onPressed!;
        firstCallback();
        firstCallback();
        await t.pump();
        expect(inCount, 1);
        expect(checkInBody, {'shift_name': 'Morning Regular'});
        expect(find.text('Checking in…'), findsOneWidget);
        expect(_clockButton(t).onPressed, isNull);
        expect(_status(t), 'No confirmed check-in yet');

        delayed.complete(http.Response('{}', 200));
        await t.pump();
        await t.pumpAndSettle();
        expect(find.text('Check Out'), findsOneWidget);
        expect(_status(t), startsWith('Checked in ·'));
        expect(inCount, 1);
        // Only an attendance GET should be needed to reconcile the action.
        expect(attendanceReads, greaterThanOrEqualTo(2));
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(scopeKey), startsWith('in|'));
        EduFlowToast.dismiss(immediate: true);
        await t.pumpAndSettle();

        // Remount route with an empty server list: last acknowledged state
        // still appears unless a newer actual server clock record overrides it.
        await _mount(t, auth, generation: 1);
        await t.pumpAndSettle();
        expect(find.text('Check Out'), findsOneWidget);
        await t
            .widget<EduFlowPullRefresh>(find.byType(EduFlowPullRefresh))
            .onRefresh();
        await t.pumpAndSettle();
        expect(find.text('Check Out'), findsOneWidget);

        // The backend rejects check-out: UI does not fake success, and state
        // and stored acknowledgement don't flip.
        denyCheckout = true;
        await t.ensureVisible(find.byKey(_buttonKey));
        await t.tap(find.byKey(_buttonKey));
        await t.pumpAndSettle();
        expect(outCount, 1);
        expect(checkOutBody, isEmpty);
        expect(find.text('Check Out'), findsOneWidget);
        expect(find.text('Clock denied'), findsOneWidget);
        expect(prefs.getString(scopeKey), startsWith('in|'));
        EduFlowToast.dismiss(immediate: true);
        await t.pumpAndSettle();

        denyCheckout = false;
        await t.tap(find.byKey(_buttonKey));
        await t.pumpAndSettle();
        expect(outCount, 2);
        expect(find.text('Check In Now'), findsOneWidget);
        expect(_status(t), startsWith('Checked out ·'));
        expect(prefs.getString(scopeKey), startsWith('out|'));
        EduFlowToast.dismiss(immediate: true);
        offline = true;
        await t
            .widget<EduFlowPullRefresh>(find.byType(EduFlowPullRefresh))
            .onRefresh();
        await t.pumpAndSettle();
        expect(find.text('Check In Now'), findsOneWidget);
        expect(_status(t), startsWith('Checked out ·'));
        expect(t.takeException(), isNull);
        await _finish(t);
      },
          () => MockClient((request) async {
                if (request.url.path.endsWith('/staff-attendance/check-in')) {
                  checkInBody = jsonDecode(request.body);
                  inCount++;
                  return delayed.future;
                }
                if (request.url.path.endsWith('/staff-attendance/check-out')) {
                  checkOutBody = jsonDecode(request.body);
                  outCount++;
                  return denyCheckout
                      ? http.Response('{"detail":"Clock denied"}', 403)
                      : http.Response('{}', 200);
                }
                if (request.url.path.endsWith('/staff-attendance')) {
                  attendanceReads++;
                  return offline
                      ? http.Response('{"detail":"Offline"}', 503)
                      : http.Response(jsonEncode(records), 200);
                }
                return http.Response('[]', 200);
              }));
    });
  }

  testWidgets('a remounted Staff route waits for the same in-flight punch',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final auth = _ClockAuth(906);
    final delayed = Completer<http.Response>();
    var posts = 0;
    var attendanceReads = 0;
    await http.runWithClient(() async {
      await _mount(t, auth);
      await t.pumpAndSettle();
      _clockButton(t).onPressed!();
      await t.pump();
      expect(posts, 1);
      await _mount(t, auth, generation: 9);
      await t.pump(const Duration(milliseconds: 100));
      expect(_clockButton(t).onPressed, isNull);
      expect(posts, 1);
      delayed.complete(http.Response('{}', 200));
      await t.pumpAndSettle();
      expect(find.text('Check Out'), findsOneWidget);
      expect(posts, 1);
      // One original GET and one newly mounted route reconciliation; the
      // disposed route does not start another request after its POST returns.
      expect(attendanceReads, 2);
      expect(t.takeException(), isNull);
      await _finish(t);
    },
        () => MockClient((request) async {
              if (request.url.path.endsWith('/staff-attendance/check-in')) {
                posts++;
                return delayed.future;
              }
              if (request.url.path.endsWith('/staff-attendance')) {
                attendanceReads++;
              }
              return http.Response('[]', 200);
            }));
  });

  testWidgets(
      'authoritative same-user clock timestamps, not other staff status',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final now = DateTime.now().toUtc();
    final day = now.toIso8601String().split('T').first;
    final uid = 903;
    final own = <String, dynamic>{
      'user_id': uid,
      'staff_name': 'Same Staff Name',
      'date': day,
      'status': 'present',
      'check_in_at': now.subtract(const Duration(hours: 1)).toIso8601String(),
      'check_out_at': null,
    };
    final other = <String, dynamic>{
      'user_id': 904,
      'staff_name': 'Same Staff Name',
      'date': day,
      'status': 'present',
      'check_in_at': now.toIso8601String(),
      'check_out_at': now.add(const Duration(minutes: 1)).toIso8601String(),
    };
    await http.runWithClient(() async {
      await _mount(t, _ClockAuth(uid));
      await t.pumpAndSettle();
      expect(find.text('Check Out'), findsOneWidget);
      expect(_status(t), startsWith('Checked in ·'));
      own['check_out_at'] = now.toIso8601String();
      await t
          .widget<EduFlowPullRefresh>(find.byType(EduFlowPullRefresh))
          .onRefresh();
      await t.pumpAndSettle();
      expect(find.text('Check In Now'), findsOneWidget);
      expect(_status(t), startsWith('Checked out ·'));
      // Different signed-in user, same name; bare daily status is not a punch.
      final another = _ClockAuth(905);
      await _mount(t, another, generation: 2);
      await t.pumpAndSettle();
      expect(find.text('Check In Now'), findsOneWidget);
      expect(_status(t), 'No confirmed check-in yet');
      expect(t.takeException(), isNull);
      await _finish(t);
    },
        () => MockClient((request) async => http.Response(
            request.url.path.endsWith('/staff-attendance')
                ? jsonEncode([
                    other,
                    own,
                    {'user_id': 905, 'date': day, 'status': 'present'}
                  ])
                : '[]',
            200)));
  });
}
