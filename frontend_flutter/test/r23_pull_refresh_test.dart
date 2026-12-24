import 'dart:async';
import 'dart:convert';

import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/bells_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/eduflow_pull_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

const _puck = ValueKey('eduflow-pull-refresh-indicator');
const _list = ValueKey('refresh-list');

Widget _shell(Widget body, {bool reduced = false}) => MaterialApp(
      theme: AppConstants.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: Scaffold(body: body),
    );

Future<void> _pull(WidgetTester t, Offset start,
    {double distance = 140, bool release = true}) async {
  final g = await t.startGesture(start);
  await g.moveBy(Offset(0, distance));
  await t.pump(const Duration(milliseconds: 200));
  if (release) {
    await g.up();
    await t.pump();
  } else {
    await g.cancel();
    await t.pump();
  }
}

Semantics _indicator(WidgetTester t) => t.widget<Semantics>(find.byKey(_puck));

class _Owner extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  UserProfile? get user => UserProfile(
      id: 1,
      email: 'preview@example.invalid',
      fullName: 'Alex Morgan',
      userType: 'staff',
      roleKey: 'owner',
      roleName: 'Principal',
      permissions: []);
  @override
  OrgProfile? get org => OrgProfile(
      id: 1,
      name: 'Northfield Academy',
      slug: 'design-preview',
      institutionType: 'k12_school',
      currency: 'INR',
      timezone: 'Asia/Kolkata',
      subscriptionStatus: 'trial',
      planName: 'Preview');
  @override
  bool hasPermission(String _) => true;
}

void main() {
  testWidgets('pull arms at 80px, awaits reload and coalesces repeated pulls',
      (t) async {
    var calls = 0;
    var pending = Completer<void>();
    await t.pumpWidget(_shell(EduFlowPullRefresh(
      onRefresh: () {
        calls++;
        return pending.future;
      },
      child: const Column(children: [
        EduFlowPullRefreshAction(),
        Expanded(child: Center(child: Text('Empty directory'))),
      ]),
    )));
    final start = t.getCenter(find.text('Empty directory'));
    await _pull(t, start, distance: 35);
    expect(calls, 0);
    final g = await t.startGesture(start);
    await g.moveBy(const Offset(0, 120));
    await t.pump(const Duration(milliseconds: 200));
    expect(_indicator(t).properties.label, 'Release to refresh');
    expect(calls, 0);
    await g.up();
    await t.pump();
    expect(calls, 1);
    expect(_indicator(t).properties.label, 'Refreshing');
    await _pull(t, start);
    await t.tap(find.byTooltip('Refresh'));
    await t.pump();
    expect(calls, 1, reason: 'both gestures and explicit actions coalesce');
    pending.complete();
    await t.pumpAndSettle();
    expect(_indicator(t).properties.label, 'Pull down to refresh');
    pending = Completer<void>();
    await t.tap(find.byTooltip('Refresh'));
    await t.pump();
    expect(calls, 2);
    pending.complete();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('normal long list cannot refresh mid-list or during same drag',
      (t) async {
    var calls = 0;
    final control = ScrollController(initialScrollOffset: 350);
    addTearDown(control.dispose);
    await t.pumpWidget(_shell(EduFlowPullRefresh(
      onRefresh: () async => calls++,
      child: ListView.builder(
        key: _list,
        controller: control,
        itemExtent: 60,
        itemCount: 30,
        itemBuilder: (context, i) => Text('Row $i'),
      ),
    )));
    await t.pumpAndSettle();
    expect(control.offset, 350);
    await _pull(t, const Offset(100, 50), distance: 400);
    await t.pumpAndSettle();
    expect(calls, 0, reason: 'reaching top in the same drag must not arm');
    control.jumpTo(0);
    await t.pumpAndSettle();
    await _pull(t, const Offset(100, 70), distance: 130);
    await t.pumpAndSettle();
    expect(calls, 1);
    expect(t.takeException(), isNull);
  });

  testWidgets('default-physics short list and empty body support pull gesture',
      (t) async {
    var calls = 0;
    await t.pumpWidget(_shell(EduFlowPullRefresh(
      onRefresh: () async => calls++,
      child:
          ListView(key: _list, children: const [ListTile(title: Text('One'))]),
    )));
    await t.pumpAndSettle();
    await _pull(t, const Offset(100, 75));
    await t.pumpAndSettle();
    expect(calls, 1);
    await t.pumpWidget(_shell(EduFlowPullRefresh(
      onRefresh: () async => calls++,
      child: const Center(child: Text('No items')),
    )));
    await t.pumpAndSettle();
    await _pull(t, t.getCenter(find.text('No items')));
    await t.pumpAndSettle();
    expect(calls, 2);
    expect(t.takeException(), isNull);
  });

  testWidgets('horizontal scroll works, nested owner avoids double refresh',
      (t) async {
    var parent = 0, nested = 0;
    final horizontal = ScrollController();
    addTearDown(horizontal.dispose);
    await t.pumpWidget(_shell(EduFlowPullRefresh(
      onRefresh: () async => parent++,
      child: Column(children: [
        SizedBox(
          height: 65,
          child: ListView.builder(
            controller: horizontal,
            scrollDirection: Axis.horizontal,
            itemExtent: 80,
            itemCount: 20,
            itemBuilder: (context, i) => Text('Tab $i'),
          ),
        ),
        Expanded(
          child: EduFlowPullRefresh(
            onRefresh: () async => nested++,
            child: const Center(child: Text('Inner content')),
          ),
        ),
      ]),
    )));
    await t.pumpAndSettle();
    await t.drag(find.text('Tab 2'), const Offset(-160, 3));
    await t.pumpAndSettle();
    expect(horizontal.offset, greaterThan(50));
    expect(parent, 0);
    expect(nested, 0);
    await _pull(t, t.getCenter(find.text('Inner content')));
    await t.pumpAndSettle();
    expect(parent, 1);
    expect(nested, 0);
    expect(find.byKey(_puck), findsOneWidget);
  });

  testWidgets('reduced motion settles with an unfinished asynchronous reload',
      (t) async {
    final pending = Completer<void>();
    await t.pumpWidget(_shell(
        EduFlowPullRefresh(
          onRefresh: () => pending.future,
          child: const Center(child: Text('Reduced motion')),
        ),
        reduced: true));
    await _pull(t, t.getCenter(find.text('Reduced motion')));
    await t.pumpAndSettle(const Duration(milliseconds: 30));
    expect(_indicator(t).properties.label, 'Refreshing');
    expect(t.binding.hasScheduledFrame, false,
        reason: 'reduced motion must not spin continuously');
    pending.complete();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('disabled, cancelled, short and diagonal drags cannot reload',
      (t) async {
    var calls = 0;
    Widget view(bool enabled) => _shell(EduFlowPullRefresh(
          enabled: enabled,
          onRefresh: () async => calls++,
          child: const Center(child: Text('Pending edit')),
        ));
    await t.pumpWidget(view(false));
    await _pull(t, t.getCenter(find.text('Pending edit')));
    expect(calls, 0);
    await t.pumpWidget(view(true));
    await _pull(t, t.getCenter(find.text('Pending edit')), release: false);
    expect(calls, 0);
    await t.drag(find.text('Pending edit'), const Offset(140, 110));
    await t.pumpAndSettle();
    expect(calls, 0);
    await _pull(t, t.getCenter(find.text('Pending edit')));
    expect(calls, 1);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('focused keyboard action invokes same refresh owner', (t) async {
    var calls = 0;
    await t.pumpWidget(_shell(EduFlowPullRefresh(
      onRefresh: () async => calls++,
      child: const TextField(decoration: InputDecoration(labelText: 'Search')),
    )));
    await t.tap(find.byType(TextField));
    await t.pump();
    await t.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyR);
    await t.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await t.pumpAndSettle();
    expect(calls, 1);
    expect(t.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'actual compact Bells in shell refreshes data $width dark=$dark',
          (t) async {
        t.view.physicalSize = Size(width, 840);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        var calls = 0;
        http.Response json(Object data) => http.Response(jsonEncode(data), 200,
            headers: {'content-type': 'application/json'});
        await http.runWithClient(() async {
          final bellsIndex = AppShell.destinations
              .indexWhere((e) => e.title == 'Bells and rotation');
          await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Owner(),
            child: MaterialApp(
              theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
              home: AppShell(
                selectedIndex: bellsIndex,
                onDestinationSelected: (_) {},
                scaffoldKey: GlobalKey<ScaffoldState>(),
                onDrawerChanged: (_) {},
                child: const BellsScreen(),
              ),
            ),
          ));
          await t.pumpAndSettle();
          expect(calls, 1);
          expect(find.text('Original bells'), findsOneWidget);
          expect(find.text('Daily bell schedules and school-week rotations'),
              findsNothing);
          expect(find.byTooltip('Reload'), findsNothing,
              reason: 'no extra mobile reload row above search');
          await _pull(t, t.getCenter(find.text('Original bells')));
          await t.pumpAndSettle();
          expect(calls, 2);
          expect(find.text('Updated bells'), findsOneWidget);
          expect(find.text('Original bells'), findsNothing);
          expect(t.takeException(), isNull);
        },
            () => MockClient((r) async {
                  if (r.url.path.endsWith('/bells/schedules')) {
                    calls++;
                    return json([
                      {
                        'id': 1,
                        'name': calls == 1 ? 'Original bells' : 'Updated bells',
                        'periods': [],
                        'is_default': true,
                      }
                    ]);
                  }
                  if (r.url.path.endsWith('/bells/rotations')) return json([]);
                  if (r.url.path.endsWith('/bells/for-date'))
                    return json({
                      'schedule': {'name': 'Today'},
                      'periods': [],
                      'rotation_week': 'A',
                    });
                  return json([]);
                }));
      });
    }
  }
}
