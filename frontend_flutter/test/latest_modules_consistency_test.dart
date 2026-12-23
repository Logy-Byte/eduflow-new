import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/transport_screen.dart';
import 'package:eduflow_app/screens/hostel_screen.dart';
import 'package:eduflow_app/screens/grade_scales_screen.dart';
import 'package:eduflow_app/screens/revaluations_screen.dart';
import 'package:eduflow_app/screens/transcript_screen.dart';
import 'package:eduflow_app/screens/attendance_corrections_screen.dart';
import 'package:eduflow_app/screens/health_records_screen.dart';
import 'package:eduflow_app/screens/achievements_screen.dart';
import 'package:eduflow_app/screens/inventory_screen.dart';
import 'package:eduflow_app/screens/saved_reports_screen.dart';
import 'package:eduflow_app/screens/programmes_screen.dart';
import 'package:eduflow_app/screens/bells_screen.dart';
import 'package:eduflow_app/widgets/eduflow_module_scaffold.dart';

class _Auth extends AuthProvider {
  _Auth(this.manage);
  final bool manage;
  @override
  bool hasPermission(String permission) =>
      manage || permission.endsWith('.view');
}

const _student = {
  'id': 1,
  'full_name': 'Sample student',
  'class_name': 'Class 10',
  'admission_number': 'A123',
};
const _responses = <String, Object>{
  '/students': [_student],
  '/bells/schedules': [
    {
      'id': 1,
      'name': 'Regular school day',
      'is_default': true,
      'periods': [
        {
          'seq': 1,
          'label': 'Morning session',
          'start': '08:00',
          'end': '08:45',
        },
      ],
    },
  ],
  '/bells/rotations': [
    {'id': 1, 'name': 'Week A', 'week': 'A'},
  ],
  '/bells/for-date': {
    'schedule': {'name': 'Regular school day'},
    'periods': [],
  },
  '/programmes': [
    {
      'id': 1,
      'name': 'Bachelor of Science',
      'code': 'BSC',
      'degree_type': 'undergraduate',
      'duration_semesters': 6,
      'class_count': 1,
    },
  ],
  '/programmes/1/semesters': [
    {'id': 1, 'semester_number': 1, 'name': 'Semester one', 'class_count': 1},
  ],
  '/saved-reports': [
    {
      'id': 1,
      'name': 'Monthly attendance overview',
      'report_type': 'attendance',
      'is_shared': true,
      'filters': {'class_id': 1},
    },
  ],
  '/transport/routes/1': {
    'id': 1,
    'name': 'North campus route',
    'monthly_fee': 1200,
    'start_point': 'North gate',
    'end_point': 'Campus',
    'stops': [
      {'id': 1, 'name': 'Central stop', 'sequence': 1, 'pickup_time': '07:30'},
    ],
    'vehicles': [],
    'riders': [],
  },
  '/hostel/blocks/1': {
    'id': 1,
    'name': 'North residence',
    'rooms': [
      {
        'id': 1,
        'room_number': '101',
        'capacity': 2,
        'floor': 'First floor',
        'beds': [
          {'id': 1, 'bed_number': '1', 'status': 'free'},
        ],
      },
    ],
  },
  '/health/students/1': [
    {
      'id': 1,
      'title': 'Routine school checkup',
      'kind': 'clinic_visit',
      'recorded_on': '2026-12-22',
      'notes': 'Example routine entry',
    },
  ],
  '/exams/students/1/transcript': {
    'student': {'name': 'Sample student', 'admission_number': 'A123'},
    'exams': [
      {
        'exam': 'Semester final',
        'published': true,
        'result': 'pass',
        'total_obtained': 90,
        'total_max': 100,
        'percentage': 90,
        'grade': 'A',
        'subjects': [
          {
            'subject': 'Mathematics',
            'marks_obtained': 90,
            'max_marks': 100,
            'passed': true,
            'grade_letter': 'A',
          },
        ],
      },
    ],
  },
  '/inventory/items': [
    {
      'id': 1,
      'name': 'Science laboratory equipment',
      'quantity': 12,
      'available': 8,
      'unit': 'units',
      'category': 'Lab',
      'location': 'Class 10',
    },
  ],
  '/inventory/issues': [],
  '/transport/routes': [
    {
      'id': 1,
      'name': 'North campus route',
      'monthly_fee': 1200,
      'start_point': 'North gate',
      'end_point': 'Campus',
      'stop_count': 2,
      'rider_count': 3,
    },
  ],
  '/transport/vehicles': [
    {
      'id': 1,
      'registration': 'TEST BUS 1',
      'capacity': 30,
      'route_name': 'North campus route',
    },
  ],
  '/transport/assignments': [
    {
      'id': 1,
      'student_name': 'Sample student',
      'route_name': 'North campus route',
    },
  ],
  '/hostel/blocks': [
    {
      'id': 1,
      'name': 'North residence',
      'room_count': 3,
      'bed_count': 12,
      'occupied_count': 5,
    },
  ],
  '/grade-scales': [
    {
      'id': 1,
      'name': 'Standard grading scale',
      'pass_percent': 35,
      'is_default': true,
      'board': 'School board',
      'bands': [
        {'grade': 'A', 'min_percent': 90, 'max_percent': 100, 'points': 10},
      ],
    },
  ],
  '/exams/revaluations': [
    {
      'id': 1,
      'student_name': 'Sample student',
      'subject_name': 'Mathematics and science',
      'exam_name': 'Semester final',
      'old_marks': 67,
      'max_marks': 100,
      'reason': 'Review requested',
    },
  ],
  '/attendance/corrections': [
    {
      'id': 1,
      'student_name': 'Sample student',
      'class_name': 'Class 10',
      'roll_number': '123',
      'att_date': '2026-12-22',
      'old_status': 'absent',
      'new_status': 'present',
      'reason': 'Correction requested',
    },
  ],
  '/achievements/awards': [
    {
      'id': 1,
      'student_name': 'Sample student',
      'title': 'Merit recognition',
      'level': 'school',
      'category': 'academic',
    },
  ],
  '/achievements/matches': [
    {
      'id': 1,
      'sport': 'Football',
      'team': 'School team',
      'opponent': 'Another team',
      'result': 'won',
    },
  ],
};
void main() {
  final screens = <String, Widget>{
    'Transport': const TransportScreen(),
    'Hostel': const HostelScreen(),
    'Grade scales': const GradeScalesScreen(),
    'Revaluations': const RevaluationsScreen(),
    'Transcripts': const TranscriptScreen(),
    'Attendance corrections': const AttendanceCorrectionsScreen(),
    'Health records': const HealthRecordsScreen(),
    'Awards and matches': const AchievementsScreen(),
    'Inventory': const InventoryScreen(),
    'Saved reports': const SavedReportsScreen(),
    'Programmes': const ProgrammesScreen(),
    'Bells and rotation': const BellsScreen(),
  };
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final entry in screens.entries) {
      testWidgets('${entry.key} populated layout at $width', (t) async {
        t.view.physicalSize = Size(width, 900);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await http.runWithClient(
          () async {
            await t.pumpWidget(
              ChangeNotifierProvider<AuthProvider>(
                create: (_) => _Auth(true),
                child: MaterialApp(
                  theme: width == 390 ? ThemeData.dark() : ThemeData.light(),
                  builder: (c, child) => MediaQuery(
                    data: MediaQuery.of(c).copyWith(
                      textScaler: TextScaler.linear(width == 320 ? 1.2 : 1),
                      disableAnimations: true,
                    ),
                    child: child!,
                  ),
                  home: entry.value,
                ),
              ),
            );
            await t.pumpAndSettle();
            expect(find.byType(EduFlowModuleScaffold), findsOneWidget);
            expect(find.text(entry.key), findsOneWidget);
            expect(t.takeException(), isNull);
            final expected = <String, String>{
              'Transport': 'North campus route',
              'Hostel': 'North residence',
              'Grade scales': 'Standard grading scale',
              'Revaluations': 'Sample student',
              'Attendance corrections': 'Sample student',
              'Awards and matches': 'Merit recognition',
              'Inventory': 'Science laboratory equipment',
              'Saved reports': 'Monthly attendance overview',
              'Programmes': 'Bachelor of Science',
              'Bells and rotation': 'Regular school day',
            }[entry.key];
            if (expected != null) expect(find.text(expected), findsOneWidget);
            if (entry.key == 'Transport' || entry.key == 'Hostel') {
              await t.tap(
                find.text(
                  entry.key == 'Transport'
                      ? 'North campus route'
                      : 'North residence',
                ),
              );
              await t.pumpAndSettle();
              expect(
                find.text(
                  entry.key == 'Transport' ? 'Central stop' : 'Room 101',
                ),
                findsOneWidget,
              );
              expect(t.takeException(), isNull);
              await t.pageBack();
              await t.pumpAndSettle();
            }
            if (entry.key == 'Transport' || entry.key == 'Awards and matches') {
              final tab = entry.key == 'Transport' ? 'Buses' : 'Matches';
              await t.tap(find.text(tab));
              await t.pumpAndSettle();
              expect(t.takeException(), isNull);
            }
            if (entry.key == 'Transcripts' || entry.key == 'Health records') {
              await t.enterText(find.byType(TextField).first, 'Sample');
              await t.pumpAndSettle();
              await t.tap(find.text('Sample student · Class 10').last);
              await t.pumpAndSettle();
              expect(
                find.text(
                  entry.key == 'Transcripts'
                      ? 'Semester final'
                      : 'Routine school checkup',
                ),
                findsOneWidget,
              );
              expect(t.takeException(), isNull);
            }
          },
          () => MockClient((request) async {
            Object data = [];
            for (final e in _responses.entries) {
              if (request.url.path.endsWith(e.key)) data = e.value;
            }
            return http.Response(
              jsonEncode(data),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        );
      });
    }
  }
}
