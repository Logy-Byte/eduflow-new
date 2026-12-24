import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/students_screen.dart';
import 'package:eduflow_app/screens/teachers_screen.dart';
import 'package:eduflow_app/screens/holidays_events_screen.dart';
import 'package:eduflow_app/screens/timetable_screen.dart';
import 'package:eduflow_app/screens/notification_policy_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/state/hierarchy_provider.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';
import 'package:eduflow_app/widgets/rounded_expandable_search.dart';
import '../tool/design_preview.dart' show previewFixtureResponse;

class _Auth extends AuthProvider {
  _Auth({this.manage = false});
  final bool manage;
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String _) => manage;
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
}

http.Response _json(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});

Widget _host(Widget screen,
        {bool dark = false, bool reduced = false, bool manage = false}) =>
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Auth(manage: manage)),
        ChangeNotifierProvider(create: (_) => HierarchyProvider()),
      ],
      child: MaterialApp(
        key: ValueKey(screen.runtimeType),
        theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(
              disableAnimations: reduced, accessibleNavigation: reduced),
          child: child!,
        ),
        home: screen,
      ),
    );

Finder _searchBox(Finder search) =>
    find.descendant(of: search, matching: find.byType(AnimatedContainer)).first;

void main() {
  for (final width in [320.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'Events query matches directory controls at $width dark=$dark',
          (t) async {
        t.view.physicalSize = Size(width, 840);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final queries = <String>[];
        await http.runWithClient(() async {
          final reference = find.byType(RoundedExpandableSearch);
          await t.pumpWidget(
              _host(const StudentsScreen(), dark: dark, reduced: dark));
          await t.pumpAndSettle();
          final student = t.getRect(_searchBox(reference));
          final style =
              t.widget<AnimatedContainer>(_searchBox(reference)).decoration;
          expect(student.height, 48);
          await t.pumpWidget(
              _host(const TeachersScreen(), dark: dark, reduced: dark));
          await t.pumpAndSettle();
          if (width < 900) {
            expect(t.getRect(_searchBox(reference)).width,
                closeTo(student.width, .01));
          } else {
            expect(t.getRect(_searchBox(reference)).width, greaterThan(280));
            expect(t.getRect(_searchBox(reference)).width,
                lessThanOrEqualTo(student.width));
          }
          expect(t.getRect(_searchBox(reference)).height, student.height);
          expect(t.widget<AnimatedContainer>(_searchBox(reference)).decoration,
              style);

          await t.pumpWidget(_host(const HolidaysEventsScreen(mode: 'events'),
              dark: dark, reduced: dark));
          await t.pumpAndSettle();
          await t.tap(find.text('List'));
          await t.pumpAndSettle();
          final event = find.byKey(const ValueKey('event-search'));
          final field =
              find.descendant(of: event, matching: find.byType(TextField));
          final box = _searchBox(event);
          if (width < 900) {
            expect(t.getRect(box).width, closeTo(student.width, .01));
          } else {
            expect(t.getRect(box).width, greaterThan(280));
            expect(t.getRect(box).right, lessThanOrEqualTo(width));
          }
          expect(t.getRect(box).height, student.height);
          if (width < 900)
            expect(t.getRect(box).left, closeTo(student.left, .01));
          expect(t.widget<AnimatedContainer>(box).decoration, style);

          await t.enterText(field, 'Science');
          await t.pumpAndSettle();
          expect(find.text('Science fair'), findsOneWidget);
          expect(find.text('Exam workshop'), findsNothing);
          final pinned = t.getTopLeft(box);
          // Refresh the month, which previously unmounted the private
          // search controller but retained the query in its parent.
          await t.tap(find.byTooltip('Next month'));
          await t.pumpAndSettle();
          expect(queries.length, greaterThanOrEqualTo(2));
          expect(t.widget<TextField>(field).controller!.text, 'Science');
          expect(find.text('Science fair'), findsOneWidget);
          expect(t.getTopLeft(box), pinned);
          await t.tap(find.byTooltip('Clear search'));
          await t.pumpAndSettle();
          expect(find.text('Exam workshop'), findsOneWidget);
          // Type filter retains meaning: the shared face still applies the
          // original event type, and the same search remains visible.
          await t.tap(find.text('All types'));
          await t.pumpAndSettle();
          await t.tap(find.text('Sports event').last);
          await t.pumpAndSettle();
          expect(find.text('Science fair'), findsOneWidget);
          expect(find.text('Exam workshop'), findsNothing);
          await t.tap(find.text('Sports event').first);
          await t.pumpAndSettle();
          await t.tap(find.text('All types').last);
          await t.pumpAndSettle();
          expect(find.text('Exam workshop'), findsOneWidget);
          await t.tap(find.text('Month'));
          await t.pumpAndSettle();
          expect(event, findsNothing);
          await t.tap(find.text('List'));
          await t.pumpAndSettle();
          expect(t.widget<TextField>(field).controller!.text, isEmpty);
          expect(t.takeException(), isNull);
        },
            () => MockClient((request) async {
                  if (request.url.path.endsWith('/events')) {
                    final month = request.url.queryParameters['month'] ??
                        DateTime.now().toIso8601String().substring(0, 7);
                    queries.add(month);
                    return _json([
                      {
                        'id': 1,
                        'title': 'Science fair',
                        'event_type': 'sports',
                        'start_date': '$month-02',
                        'all_day': true,
                        'is_published': true
                      },
                      {
                        'id': 2,
                        'title': 'Exam workshop',
                        'event_type': 'exam',
                        'start_date': '$month-03',
                        'all_day': true,
                        'is_published': true
                      },
                    ]);
                  }
                  return previewFixtureResponse(request);
                }));
      });
    }
  }

  testWidgets('Timetable searchable shift preserves real query including all',
      (t) async {
    t.view.physicalSize = const Size(390, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final queries = <Map<String, String>>[];
    await http.runWithClient(() async {
      await t.pumpWidget(
          _host(const TimetableScreen(), dark: true, reduced: true));
      await t.pumpAndSettle();
      expect(find.byType(EduFlowFilterTabs<bool>), findsOneWidget);
      await t.tap(find.text('Day'));
      await t.pumpAndSettle();
      final all = find.text('All Shifts');
      await t.ensureVisible(all);
      await t.tap(all);
      await t.pumpAndSettle();
      await t.tap(find.text('Evening shift').last);
      await t.pumpAndSettle();
      expect(queries.last['shift_id'], '2');
      await t.ensureVisible(find.text('Evening shift'));
      await t.tap(find.text('Evening shift'));
      await t.pumpAndSettle();
      await t.tap(find.text('All Shifts').last);
      await t.pumpAndSettle();
      expect(queries.last.containsKey('shift_id'), isFalse);
      expect(t.takeException(), isNull);
    },
        () => MockClient((request) async {
              if (request.url.path.endsWith('/classes'))
                return _json([
                  {'id': 1, 'name': 'Grade 10', 'section': 'A'},
                ]);
              if (request.url.path.endsWith('/shifts'))
                return _json([
                  {'id': 1, 'name': 'Morning shift'},
                  {'id': 2, 'name': 'Evening shift'},
                ]);
              if (request.url.path.endsWith('/timetable')) {
                queries.add(request.url.queryParameters);
                return _json([]);
              }
              return _json([]);
            }));
  });

  testWidgets('shared selection chips and tabs honor reduced motion',
      (t) async {
    bool selected = false;
    int tab = 1;
    for (final reduced in [false, true]) {
      await t.pumpWidget(MaterialApp(
        key: ValueKey(reduced),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(accessibleNavigation: reduced),
          child: child!,
        ),
        home: Scaffold(
            body: StatefulBuilder(
                builder: (_, set) => Column(children: [
                      EduFlowFilterTabs<int>(
                        items: const [1, 2],
                        selectedItem: tab,
                        labelBuilder: (v) => 'View $v',
                        iconBuilder: (_) => Icons.list_rounded,
                        onSelected: (v) => set(() => tab = v),
                      ),
                      EduFlowChoiceChip(
                          label: 'Choice',
                          selected: selected,
                          onSelected: (v) => set(() => selected = v)),
                      EduFlowMultiChoiceChip(
                          label: 'Multi',
                          selected: selected,
                          onSelected: (v) => set(() => selected = v)),
                      EduFlowFilterMenu<String>(
                        items: const ['All', 'Specific'],
                        selectedItem: 'All',
                        labelBuilder: (v) => v,
                        onSelected: (_) {},
                      ),
                    ]))),
      ));
      final tabs = find.byType(EduFlowFilterTabs<int>);
      final tabBar = find.descendant(of: tabs, matching: find.byType(TabBar));
      final expected =
          reduced ? Duration.zero : const Duration(milliseconds: 180);
      expect(t.widget<TabBar>(tabBar).controller!.animationDuration, expected);
      expect(t.widget<TabBar>(tabBar).indicator, isA<UnderlineTabIndicator>());
      expect(
          t
              .widget<ChoiceChip>(find.byType(ChoiceChip))
              .chipAnimationStyle!
              .selectAnimation!
              .duration,
          expected);
      expect(
          t
              .widget<FilterChip>(find.byType(FilterChip))
              .chipAnimationStyle!
              .selectAnimation!
              .duration,
          expected);
      expect(
          t
              .widget<PopupMenuButton<String>>(
                  find.byType(PopupMenuButton<String>))
              .popUpAnimationStyle!
              .duration,
          expected);
      await t.tap(find.text(tab == 1 ? 'View 2' : 'View 1'));
      await t.pumpAndSettle();
      await t.tap(find.text('Choice'));
      await t.pumpAndSettle();
      expect(t.widget<ChoiceChip>(find.byType(ChoiceChip)).selected, selected);
      expect(t.takeException(), isNull);
    }
  });
}
