import 'dart:convert';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/achievements_screen.dart';
import 'package:eduflow_app/screens/health_records_screen.dart';
import 'package:eduflow_app/screens/transport_screen.dart';
import 'package:eduflow_app/widgets/service_directory_controls.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String permission) => true;
}

http.Response _json(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});

Future<void> _mount(
    WidgetTester t, double width, Brightness brightness, Widget screen) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(),
      child: MaterialApp(
          theme: brightness == Brightness.dark
              ? AppConstants.darkTheme
              : AppConstants.lightTheme,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(width == 320 ? 1.15 : 1),
                  disableAnimations: true),
              child: child!),
          home: screen)));
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _search(WidgetTester t, String query) async {
  final field = find.descendant(
      of: find.byType(ServiceDirectorySearch),
      matching: find.byType(TextField));
  expect(field, findsOneWidget);
  await t.enterText(field, query);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final brightness in Brightness.values) {
      testWidgets(
          'Awards tabs, search and populated records $width $brightness',
          (t) async {
        await http.runWithClient(() async {
          await _mount(t, width, brightness, const AchievementsScreen());
          expect(find.byType(ServiceRecordTile), findsNWidgets(2));
          await _search(t, 'science');
          expect(find.text('Science medal'), findsOneWidget);
          expect(find.text('Music medal'), findsNothing);
          await _search(t, 'no such award');
          expect(find.byType(ServiceDirectoryEmpty), findsOneWidget);
          await _search(t, '');
          expect(find.byType(ServiceRecordTile), findsNWidgets(2));
          await t.tap(find.text('Matches'));
          await t.pumpAndSettle();
          await _search(t, 'cricket');
          expect(find.text('Cricket vs Riverside school'), findsOneWidget);
          // A directory row opens details and all current mutations are
          // grouped in its right-aligned action menu.
          await t.tap(find.text('Cricket vs Riverside school'));
          await t.pumpAndSettle();
          expect(find.text('Match details'), findsOneWidget);
          expect(find.text('Senior team'), findsOneWidget);
          await t.pageBack();
          await t.pumpAndSettle();
          final menu = find.byTooltip('Match actions');
          expect(menu, findsOneWidget);
          expect(
              t.getCenter(menu).dx,
              greaterThan(
                  t.getCenter(find.text('Cricket vs Riverside school')).dx));
          await t.tap(menu);
          await t.pumpAndSettle();
          expect(find.text('Squad'), findsOneWidget);
          expect(find.text('Delete match'), findsOneWidget);
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        },
            () => MockClient((request) async {
                  if (request.url.path.endsWith('/achievements/awards'))
                    return _json([
                      {
                        'id': 1,
                        'title': 'Science medal',
                        'student_name': 'Sample pupil A',
                        'category': 'academic',
                        'level': 'school'
                      },
                      {
                        'id': 2,
                        'title': 'Music medal',
                        'student_name': 'Sample pupil B',
                        'category': 'cultural',
                        'level': 'district'
                      }
                    ]);
                  if (request.url.path.endsWith('/achievements/matches'))
                    return _json([
                      {
                        'id': 3,
                        'sport': 'Cricket',
                        'opponent': 'Riverside school',
                        'result': 'won',
                        'team': 'Senior team'
                      }
                    ]);
                  return _json([]);
                }));
      });
      testWidgets(
          'Health populated selected preview, kind filter and search $width $brightness',
          (t) async {
        final queries = <String?>[];
        await http.runWithClient(() async {
          await _mount(t, width, brightness,
              const HealthRecordsScreen(selectFirstStudent: true));
          expect(find.text('Immunisation record'), findsOneWidget);
          expect(find.text('Confidential'), findsOneWidget);
          await _search(t, 'counsel');
          expect(find.text('Immunisation record'), findsNothing);
          expect(find.text('Counselling record'), findsOneWidget);
          await _search(t, '');
          expect(find.byType(ServiceRecordTile), findsNWidgets(2));
          await t.tap(find.byType(EduFlowFilterMenu<String>));
          await t.pumpAndSettle();
          await t.tap(find.text('Immunisation').last);
          await t.pumpAndSettle();
          expect(queries.last, 'immunisation');
          expect(find.text('Immunisation record'), findsOneWidget);
          expect(find.text('Counselling record'), findsNothing);
          expect(t.takeException(), isNull);
        },
            () => MockClient((request) async {
                  if (request.url.path.endsWith('/students'))
                    return _json([
                      {
                        'id': 1,
                        'full_name': 'Sample pupil',
                        'class_name': 'Class 8'
                      }
                    ]);
                  if (request.url.path.endsWith('/health/students/1')) {
                    final filter = request.url.queryParameters['kind'];
                    queries.add(filter);
                    return _json([
                      if (filter == null || filter == 'immunisation')
                        {
                          'id': 1,
                          'title': 'Immunisation record',
                          'kind': 'immunisation',
                          'recorded_on': '2026-05-12'
                        },
                      if (filter == null || filter == 'counselling')
                        {
                          'id': 2,
                          'title': 'Counselling record',
                          'kind': 'counselling',
                          'confidential': true,
                          'details': 'Sample preview note'
                        }
                    ]);
                  }
                  return _json([]);
                }));
      });
      testWidgets(
          'Transport tabs preserve each dataset and search $width $brightness',
          (t) async {
        await http.runWithClient(() async {
          await _mount(t, width, brightness, const TransportScreen());
          expect(find.text('Northern route'), findsOneWidget);
          await _search(t, 'south');
          expect(find.text('Northern route'), findsNothing);
          expect(find.text('Southern route'), findsOneWidget);
          await t.tap(find.text('Buses'));
          await t.pumpAndSettle();
          expect(find.text('BUS 42'), findsOneWidget);
          await _search(t, 'not a bus');
          expect(find.byType(ServiceDirectoryEmpty), findsOneWidget);
          await t.ensureVisible(find.text('Riders'));
          await t.pumpAndSettle();
          await t.tap(find.text('Riders'));
          await t.pumpAndSettle();
          await _search(t, 'sample');
          expect(find.text('Sample rider'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
            () => MockClient((request) async {
                  if (request.url.path.endsWith('/transport/routes'))
                    return _json([
                      {'id': 1, 'name': 'Northern route'},
                      {'id': 2, 'name': 'Southern route'}
                    ]);
                  if (request.url.path.endsWith('/transport/vehicles'))
                    return _json([
                      {
                        'id': 1,
                        'registration': 'BUS 42',
                        'route_name': 'Northern route'
                      }
                    ]);
                  if (request.url.path.endsWith('/transport/assignments'))
                    return _json([
                      {
                        'id': 1,
                        'student_name': 'Sample rider',
                        'route_name': 'Northern route'
                      }
                    ]);
                  return _json([]);
                }));
      });
    }
  }
}
