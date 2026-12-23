import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:eduflow_app/screens/assignments_screen.dart';
import 'package:eduflow_app/screens/attendance_screen.dart';
import 'package:eduflow_app/screens/students_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

Future<void> _pumpOffline(WidgetTester tester, Widget screen) async {
  await http.runWithClient(() async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(),
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pumpAndSettle();
  }, () => MockClient((_) async => throw http.ClientException('offline')));
}

void main() {
  testWidgets('students content is visible while its request is pending',
      (tester) async {
    final classesResponse = Completer<http.Response>();
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
          child: const MaterialApp(home: StudentsScreen()),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Search students'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      classesResponse.complete(
        http.Response('[]', 200, headers: {'content-type': 'application/json'}),
      );
      await tester.pumpAndSettle();
    }, () {
      return MockClient((request) async {
        if (request.url.path.endsWith('/classes')) {
          return classesResponse.future;
        }
        return http.Response(
          '[]',
          200,
          headers: {'content-type': 'application/json'},
        );
      });
    });
  });

  testWidgets('students stays open and offers retry when data is unavailable',
      (tester) async {
    await _pumpOffline(tester, const StudentsScreen());

    expect(find.textContaining('Search students'), findsOneWidget);
    expect(find.text('Student records unavailable.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('attendance stays open and offers retry when data is unavailable',
      (tester) async {
    await _pumpOffline(tester, const AttendanceScreen());

    expect(find.text('Class-wise attendance'), findsOneWidget);
    expect(find.text('No classes available.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('homework stays open and offers retry when data is unavailable',
      (tester) async {
    await _pumpOffline(tester, const AssignmentsScreen());

    expect(find.text('No assignments in this category.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
