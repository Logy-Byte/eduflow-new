import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/students_screen.dart';
import 'package:eduflow_app/screens/teachers_screen.dart';
import 'package:eduflow_app/screens/notices_screen.dart';
import 'package:eduflow_app/screens/communications_screen.dart';
import 'package:eduflow_app/screens/holidays_events_screen.dart';
import 'package:eduflow_app/screens/inter_school_events_screen.dart';
import 'package:eduflow_app/screens/chat_screen.dart';
import 'package:eduflow_app/screens/notification_policy_screen.dart';
import 'package:eduflow_app/screens/missing_documents_screen.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/rounded_expandable_search.dart';

class _ReadOnlyAuth extends AuthProvider {
  @override
  bool hasPermission(String _) => false;
}

Object _fixture(String path) {
  if (path.endsWith('/events/invitations'))
    return [
      {
        'host_school': 'Example school',
        'status': 'invited',
        'event': {
          'title': 'Inter-campus quiz',
          'start_date': '2026-12-23',
          'location': 'Auditorium'
        }
      }
    ];
  if (path.endsWith('/admissions/missing'))
    return [
      {
        'student_name': 'Example student',
        'roll_number': '7',
        'missing': ['Admission form']
      }
    ];
  if (path.endsWith('/notification-policy'))
    return {
      'events': {
        'event1': {
          'label': 'Example notice',
          'roles': ['parent'],
          'channels': ['email'],
          'severity': 'normal',
          'enabled': true
        }
      },
      'channels': ['email'],
      'severities': ['normal'],
      'roles': ['parent']
    };
  if (path.endsWith('/notices'))
    return [
      {'id': 1, 'title': 'Example notice', 'content': 'Parent meeting'}
    ];
  if (path.endsWith('/chat/messages'))
    return [
      {
        'sender_id': 1,
        'sender_name': 'Faculty',
        'message': 'Campus announcement'
      }
    ];
  if (path.endsWith('/classes'))
    return [
      {'id': 1, 'name': 'Class 1'}
    ];
  return [];
}

void main() {
  final cases = <(Widget, String)>[
    (const StudentsScreen(), 'Search students…'),
    (const TeachersScreen(), 'No faculty'),
    (const NoticesScreen(), 'Example notice'),
    (const CommunicationsScreen(), 'Delivery Logs'),
    (const HolidaysEventsScreen(), 'Month'),
    (const InterSchoolEventsScreen(), 'Inter-campus quiz'),
    (const ChatScreen(), 'general-announcements'),
    (const NotificationPolicyScreen(), '1 delivery rule'),
    (const MissingDocumentsScreen(), 'Missing documents'),
  ];
  for (final brightness in [Brightness.light, Brightness.dark]) {
    for (final entry in cases) {
      testWidgets('${entry.$1.runtimeType} at 320 px ${brightness.name}',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await http.runWithClient(() async {
          await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
              create: (_) => _ReadOnlyAuth(),
              child: MaterialApp(
                  theme: ThemeData(brightness: brightness, useMaterial3: true),
                  home: entry.$1)));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (entry.$1 is TeachersScreen) {
            expect(find.byType(TeachersScreen), findsOneWidget);
          } else {
            expect(find.text(entry.$2), findsOneWidget);
          }
          if (entry.$1 is StudentsScreen) {
            expect(find.text('Add student'), findsNothing);
          }
          if (entry.$1 is MissingDocumentsScreen) {
            expect(find.byType(RoundedExpandableSearch), findsOneWidget);
            expect(find.byType(EduFlowSearchSelect<int>), findsOneWidget);
            expect(find.text('1 record missing documents'), findsOneWidget);
            expect(find.text('Example student'), findsOneWidget);
            expect(find.textContaining('Admission form'), findsNothing);
            await tester.tap(find.text('Example student'));
            await tester.pumpAndSettle();
            expect(find.text('Document requirements'), findsOneWidget);
            expect(find.textContaining('Admission form'), findsOneWidget);
          }
          if (entry.$1 is InterSchoolEventsScreen) {
            expect(find.text('Accept'), findsOneWidget);
            expect(find.text('Decline'), findsOneWidget);
          }
          await tester.pumpWidget(const SizedBox());
        },
            () => MockClient((req) async => http.Response(
                jsonEncode(_fixture(req.url.path)), 200,
                headers: {'content-type': 'application/json'})));
      });
    }
  }
}
