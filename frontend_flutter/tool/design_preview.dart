// Private preview only. Actual EduFlow widgets and routes; no production API.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eduflow_app/main.dart';
import 'package:eduflow_app/screens/dashboard_screen.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/core/api_service.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/state/hierarchy_provider.dart';

part 'stress_preview_fixtures.dart';

bool _stressPreview = false;
const previewCredentials =
    (email: 'preview@example.invalid', password: 'not-a-real-password');
bool _validPreviewLogin(http.Request request) {
  try {
    final data = jsonDecode(request.body);
    return data is Map &&
        data['email'] == previewCredentials.email &&
        data['password'] == previewCredentials.password;
  } catch (_) {
    return false;
  }
}

http.Response _invalidPreviewLogin() => _json({
      'detail':
          'Private QA preview: use the sample credentials shown on the sign-in screen.'
    }, 401);

const _org = {
  'id': 1,
  'name': 'Northfield Academy (Sample)',
  'slug': 'design-preview',
  'institution_type': 'k12_school',
  'currency': 'INR',
  'timezone': 'Asia/Kolkata',
  'subscription_status': 'trial',
  'plan_name': 'Preview',
};
const _owner = {
  'id': 1,
  'email': 'preview@example.invalid',
  'full_name': 'Alex Morgan',
  'user_type': 'staff',
  'role_key': 'owner',
  'role_name': 'Principal',
  'campus_id': 1,
  'permissions': <String>[],
};

const _familyPermissions = [
  'dashboard.view',
  'students.view',
  'classes.view',
  'timetable.view',
  'attendance.view',
  'assignments.view',
  'exams.view',
  'fees.view',
  'library.view',
  'notices.view',
  'chat.use',
  'settings.view',
  'events.view',
];
const _facultyPermissions = [
  'dashboard.view',
  'students.view',
  'teachers.view',
  'classes.view',
  'timetable.view',
  'attendance.view',
  'attendance.mark',
  'assignments.view',
  'assignments.create',
  'assignments.grade',
  'exams.view',
  'exams.grade',
  'library.view',
  'notices.view',
  'chat.use',
  'settings.view',
  'events.view',
  'communications.view',
];
String _role = 'owner';
Map<String, dynamic> get _user {
  switch (_role) {
    case 'faculty':
      return {
        ..._owner,
        'id': 12,
        'full_name': 'Samira Khan',
        'role_key': 'teacher',
        'role_name': 'Faculty',
        'permissions': _facultyPermissions
      };
    case 'student':
      return {
        ..._owner,
        'id': 1,
        'full_name': 'Aarav Sharma',
        'user_type': 'student',
        'role_key': 'student',
        'role_name': 'Student',
        'permissions': [..._familyPermissions, 'assignments.submit']
      };
    case 'parent':
      return {
        ..._owner,
        'id': 51,
        'full_name': 'Nisha Sharma',
        'user_type': 'parent',
        'role_key': 'parent',
        'role_name': 'Parent',
        'permissions': _familyPermissions
      };
    case 'platform':
      return {
        ..._owner,
        'full_name': 'Jordan Lee',
        'role_name': 'Platform administrator'
      };
    default:
      return _owner;
  }
}

bool get _family => _role == 'student' || _role == 'parent';

const _campuses = [
  {'id': 1, 'name': 'Main Campus', 'is_main': true},
];
final _classes = <Map<String, dynamic>>[
  {
    'id': 1,
    'class_teacher_id': 12,
    'shift_id': 1,
    'name': 'Grade 2',
    'section': 'A',
    'capacity': 32
  },
  {
    'id': 2,
    'class_teacher_id': 13,
    'shift_id': 1,
    'name': 'Grade 4',
    'section': 'A',
    'capacity': 36
  },
  {
    'id': 3,
    'class_teacher_id': 14,
    'shift_id': 1,
    'name': 'Grade 6',
    'section': 'A',
    'capacity': 40
  },
  {
    'id': 4,
    'class_teacher_id': 15,
    'shift_id': 1,
    'name': 'Grade 8',
    'section': 'A',
    'capacity': 36
  },
  {
    'id': 5,
    'class_teacher_id': 16,
    'shift_id': 1,
    'name': 'Grade 10',
    'section': 'B',
    'capacity': 40
  },
  {
    'id': 6,
    'class_teacher_id': 17,
    'shift_id': 1,
    'name': 'Grade 11',
    'section': 'A',
    'capacity': 36
  },
  {
    'id': 7,
    'class_teacher_id': 12,
    'shift_id': 1,
    'name': 'Grade 12',
    'section': 'B',
    'capacity': 40
  },
];
// Fictional preview records with consistent counts; never shipped to production.
const _classCounts = [6, 9, 5, 11, 7, 4, 8];
const _firstNames = [
  'Aarav',
  'Maya',
  'Riya',
  'Ishaan',
  'Noah',
  'Priya',
  'Kavya',
  'Arjun',
  'Tara',
  'Diya'
];
const _lastNames = ['Sharma', 'Patel', 'Mehta', 'Rao', 'Singh'];
final _students = <Map<String, dynamic>>[
  for (var classIndex = 0; classIndex < _classes.length; classIndex++)
    for (var n = 0; n < _classCounts[classIndex]; n++)
      {
        'id': classIndex * 100 + n + 1,
        'full_name':
            '${_firstNames[(classIndex + n) % _firstNames.length]} ${_lastNames[(classIndex * 2 + n) % _lastNames.length]}',
        'class_id': _classes[classIndex]['id'],
        'class_name':
            '${_classes[classIndex]['name']} ${_classes[classIndex]['section']}',
        'roll_number': '${(classIndex + 1) * 100 + n + 1}',
        'status': 'active',
        'admission_number': 'DEMO-${classIndex + 1}-${n + 1}',
        if (n == 0) ...{
          'email': 'student-${classIndex + 1}@example.invalid',
          'parent_name': 'Sample Guardian',
          'parent_email': 'guardian-${classIndex + 1}@example.invalid',
          'admission_date': _date(-120),
          'shift_name': 'Morning',
        },
      },
];
const _facultyNames = [
  'Samira Khan',
  'Daniel Thomas',
  'Anika Joshi',
  'Aditi Verma',
  'Neel Shah',
  'Meera Das'
];
const _facultySubjects = [
  'Mathematics',
  'Science',
  'English',
  'History',
  'Geography',
  'Commerce'
];
final _teachers = <Map<String, dynamic>>[
  for (var i = 0; i < _facultyNames.length; i++)
    {
      'id': i + 1,
      'user_id': i + 12,
      'full_name': _facultyNames[i],
      'employee_code': 'DEMO-F0${i + 1}',
      'email': 'faculty-${i + 1}@example.invalid',
      'status': 'active',
      'is_active': true,
      'designation': 'Faculty · ${_facultySubjects[i]}',
      'department_id': i < 2
          ? 1
          : i < 5
              ? 2
              : 3,
      'department_name': i < 2
          ? 'STEM'
          : i < 5
              ? 'Humanities'
              : 'Commerce',
      'shift_id': 1,
      'shift_name': 'Morning',
      'qualification': i < 2 ? 'M.Sc., B.Ed.' : 'M.A., B.Ed.',
      'specialization': _facultySubjects[i],
      'employment_type': i == 5 ? 'visiting_lecturer' : 'permanent',
      'joining_date': _date(-730 - i * 30),
      'max_weekly_hours': 24.0,
      'hourly_rate': i == 5 ? 600.0 : 0.0,
    },
];
final _departments = [
  {'id': 1, 'name': 'STEM'},
  {'id': 2, 'name': 'Humanities'},
  {'id': 3, 'name': 'Commerce'}
];
final _shifts = [
  {
    'id': 1,
    'name': 'Morning',
    'shift_type': 'morning',
    'start_time': '09:00',
    'end_time': '15:00',
    'is_active': true
  },
  {
    'id': 2,
    'name': 'Afternoon',
    'shift_type': 'afternoon',
    'start_time': '12:00',
    'end_time': '18:00',
    'is_active': true
  }
];
String _monthAgo(int months) {
  final n = DateTime.now();
  return DateTime(n.year, n.month - months, 1)
      .toIso8601String()
      .substring(0, 7);
}

String _monthDay(int months, int day) =>
    '${_monthAgo(months)}-${day.toString().padLeft(2, '0')}';
final _academicYears = <Map<String, dynamic>>[
  for (var i = 0; i < 2; i++)
    {
      'id': i + 1,
      'name':
          '${DateTime.now().month >= 6 ? DateTime.now().year - i : DateTime.now().year - i - 1}–${DateTime.now().month >= 6 ? DateTime.now().year + 1 - i : DateTime.now().year - i}',
      'is_current': i == 0,
      'start_date':
          '${DateTime.now().month >= 6 ? DateTime.now().year - i : DateTime.now().year - i - 1}-06-01',
      'end_date':
          '${DateTime.now().month >= 6 ? DateTime.now().year + 1 - i : DateTime.now().year - i}-05-31'
    }
];
String _classLabel(Map c) => '${c['name']} ${c['section']}';
final _subjects = <Map<String, dynamic>>[
  for (var ci = 0; ci < _classes.length; ci++)
    for (var si = 0; si < 3; si++)
      {
        'id': ci * 3 + si + 1,
        'name': _facultySubjects[(ci + si) % 6],
        'code': 'DEMO-${ci + 1}-${si + 1}',
        'class_id': _classes[ci]['id'],
        'class_name': _classLabel(_classes[ci]),
        'teacher_id': (ci + si) % 6 + 12,
        'teacher_name': _facultyNames[(ci + si) % 6],
        'credits': 3
      }
];
List<Map<String, dynamic>> get _scopedStudents => _role == 'student'
    ? [_students.first]
    : _role == 'parent'
        ? [_students.first, _students[_classCounts.first]]
        : _students;
List<Map<String, dynamic>> get _scopedClasses => _role == 'student'
    ? [_classes.first]
    : _role == 'parent'
        ? _classes.take(2).toList()
        : _classes;
List<Map<String, dynamic>> _studentsFor(dynamic cid) =>
    _scopedStudents.where((s) => s['class_id'] == cid).toList();
String _date(int delta) => DateTime.now()
    .add(Duration(days: delta))
    .toIso8601String()
    .substring(0, 10);
final _notices = [
  {
    'id': 1,
    'title': 'Winter term activity day',
    'content': 'Bring your project materials for the school exhibition.',
    'priority': 'normal',
    'created_at': _date(-1)
  },
  {
    'id': 2,
    'title': 'Campus library hours',
    'content': 'The library is open until 5 PM this week.',
    'priority': 'general',
    'created_at': _date(-2)
  },
];
final _exams = [
  {
    'id': 1,
    'name': 'Term assessment',
    'exam_type': 'term',
    'start_date': _date(5),
    'end_date': _date(9),
    'is_published': true
  },
  {
    'id': 2,
    'name': 'Mathematics practice assessment',
    'exam_type': 'unit',
    'start_date': _date(12),
    'end_date': _date(12),
    'is_published': false
  },
];
final _historicalExams = <Map<String, dynamic>>[
  for (var m = 2; m <= 23; m += 3)
    {
      'id': 100 + m,
      'name': '${[
        'Term assessment',
        'Unit assessment',
        'Quarterly review'
      ][m % 3]} · ${_monthAgo(m)}',
      'exam_type': 'term',
      'start_date': _monthDay(m, 10),
      'end_date': _monthDay(m, 14),
      'is_published': true,
    }
];
final _allExams = <Map<String, dynamic>>[..._exams, ..._historicalExams];
final _assignments = [
  {
    'id': 1,
    'title': 'Number patterns',
    'class_id': 1,
    'class_name': 'Grade 2 A',
    'subject_id': 1,
    'subject_name': 'Mathematics',
    'teacher_id': 12,
    'due_date': _date(2),
    'max_marks': 20,
    'submissions_count': 0,
    'description': 'Complete the practice worksheet.'
  },
  {
    'id': 2,
    'title': 'Living things journal',
    'class_id': 1,
    'class_name': 'Grade 2 A',
    'subject_id': 2,
    'subject_name': 'Science',
    'teacher_id': 12,
    'due_date': _date(4),
    'max_marks': 20,
    'submissions_count': 3,
    'description': 'Record three observations.'
  },
  {
    'id': 3,
    'title': 'Reading reflection',
    'class_id': 2,
    'class_name': 'Grade 4 A',
    'subject_id': 6,
    'subject_name': 'Reading',
    'teacher_id': 12,
    'due_date': _date(6),
    'max_marks': 20,
    'submissions_count': 0
  },
];
final _allAssignments = <Map<String, dynamic>>[
  ..._assignments,
  for (var m = 1; m <= 23; m++)
    for (var ci = 0; ci < _classes.length; ci++)
      {
        'id': 1000 + m * 10 + ci,
        'title': '${[
          'Practice worksheet',
          'Project reflection',
          'Revision exercises'
        ][m % 3]} · ${_monthAgo(m)}',
        'class_id': _classes[ci]['id'],
        'class_name': _classLabel(_classes[ci]),
        'subject_id': _subjects[ci * 3]['id'],
        'subject_name': _subjects[ci * 3]['name'],
        'teacher_id': 12 + ci % 6,
        'due_date': _monthDay(m, 18),
        'max_marks': 20,
        'submissions_count': _classCounts[ci] - 1,
        'description': 'Fictional historical coursework.'
      },
];
final _timetable = <Map<String, dynamic>>[
  for (var ci = 0; ci < _classes.length; ci++)
    for (var day = 0; day < 6; day++)
      for (var i = 0; i < 3; i++)
        {
          'id': ci * 100 + day * 10 + i + 1,
          'class_id': _classes[ci]['id'],
          'class_name': _classLabel(_classes[ci]),
          'day_of_week': day,
          'subject_id': _subjects[ci * 3 + i]['id'],
          'subject_name': _subjects[ci * 3 + i]['name'],
          'teacher_id': (ci + i) % 6 + 12,
          'teacher_name': _facultyNames[(ci + i) % 6],
          'start_time': (ci == 6
              ? ['12:00', '13:00', '14:00']
              : ['09:00', '10:00', '11:00'])[i],
          'end_time': (ci == 6
              ? ['12:45', '13:45', '14:45']
              : ['09:45', '10:45', '11:45'])[i],
          'period_number': i + (ci == 6 ? 4 : 1),
          'room_number': 'A-0${ci + 2}',
          'slot_type': 'regular',
          'shift_id': 1
        },
];
final _rooms = [
  for (var ci = 0; ci < _classes.length; ci++)
    {'id': ci + 1, 'room_number': 'A-0${ci + 2}', 'name': 'A-0${ci + 2}'}
];
List<Map<String, dynamic>> _attendanceLogs(int id,
        {bool staff = false, int months = 24}) =>
    [
      for (var m = 0; m < months; m++)
        for (var day in [5, 12, 19])
          if (_monthDay(m, day).compareTo(_date(0)) <= 0)
            {
              'date': _monthDay(m, day),
              'status': (id + m + day) % 17 == 0
                  ? 'absent'
                  : (id + m + day) % 13 == 0
                      ? 'late'
                      : 'present',
              if (staff) 'total_hours': 7.5
            }
    ];
Map<String, dynamic> _attendanceRollup(List<Map<String, dynamic>> logs) {
  final p = logs.where((r) => r['status'] == 'present').length;
  final a = logs.where((r) => r['status'] == 'absent').length;
  final l = logs.where((r) => r['status'] == 'late').length;
  return {
    'present': p,
    'absent': a,
    'late': l,
    'excused': 0,
    'leave': 0,
    'half_day': 0,
    'on_duty': 0,
    'total_days': logs.length,
    'total_records': logs.length,
    'history': logs,
    'logs': logs,
    'total_hours': (p + l) * 7.5,
    'rate_percent': logs.isEmpty ? null : ((p + l) * 100 / logs.length).round()
  };
}

Map<String, dynamic> _facultyOverview(Map<String, dynamic> t) {
  final id = t['id'] as int,
      teacherSlots =
          _timetable.where((s) => s['teacher_id'] == t['user_id']).toList();
  final logs = _attendanceLogs(id, staff: true);
  return {
    'teacher': t,
    'assigned_classes': _classes
        .where((c) => teacherSlots.any((s) => s['class_id'] == c['id']))
        .toList(),
    'assigned_subjects':
        _subjects.where((s) => s['teacher_id'] == t['user_id']).toList(),
    'timetable': teacherSlots,
    'attendance': _attendanceRollup(logs),
    'leaves': [
      for (var m in [2, 8, 14, 20])
        {
          'id': m,
          'leave_type': 'casual',
          'start_date': _monthDay(m, 7),
          'end_date': _monthDay(m, 8),
          'reason': 'Personal leave (sample)',
          'status': 'approved'
        }
    ],
    'payslips': [
      for (var m = 0; m < 24; m++)
        {
          'id': id * 100 + m,
          'month': _monthAgo(m),
          'gross_salary': 36000 + id * 1500 + (23 - m) * 100,
          'net_salary': 34000 + id * 1500 + (23 - m) * 100,
          'status': m == 0 ? 'draft' : 'paid'
        }
    ],
    'assignments': _allAssignments
        .where((a) => a['teacher_id'] == t['user_id'])
        .take(12)
        .toList(),
    'activity': [
      for (var m = 0; m < 24; m++)
        {
          'action': m % 2 == 0 ? 'Attendance recorded' : 'Coursework assigned',
          'created_at': _monthDay(m, 1)
        }
    ]
  };
}

final _promotionHistory = <Map<String, dynamic>>[
  for (var i = 0; i < 12; i++)
    {
      'id': i + 1,
      'student_name': _students[i]['full_name'],
      'promotion_type': 'class_promotion',
      'from_class_name': i < 6 ? 'Grade 1' : 'Grade 3',
      'to_class_name': _students[i]['class_name'],
      'exam_title': 'Annual assessment',
      'reason': 'Academic year completed',
      'promoted_at': _monthDay(i < 6 ? 6 : 18, 1),
      'promoted_by_name': 'Alex Morgan'
    }
];
final _invoices = [
  for (var i = 0; i < 5; i++)
    {
      'id': i + 1,
      'invoice_number': 'DEMO-10${i + 1}',
      'student_id': _students[i]['id'],
      'student_name': _students[i]['full_name'],
      'total_amount': 9000,
      'paid_amount': i == 4 ? 1000 : 9000,
      'due_date': _date(7),
      'status': i == 4 ? 'partial' : 'paid'
    }
];
final _books = [
  {
    'id': 1,
    'title': 'The Secret Garden',
    'author': 'Frances Hodgson Burnett',
    'isbn': 'DEMO-001',
    'rack_number': 'A1',
    'available_copies': 7,
    'total_copies': 12
  },
  {
    'id': 2,
    'title': 'Introduction to Space',
    'author': 'Northfield Learning Team',
    'isbn': 'DEMO-002',
    'rack_number': 'B2',
    'available_copies': 4,
    'total_copies': 8
  },
  {
    'id': 3,
    'title': 'Patterns in Nature',
    'author': 'Northfield Learning Team',
    'isbn': 'DEMO-003',
    'rack_number': 'C3',
    'available_copies': 0,
    'total_copies': 6
  },
];
final _events = [
  for (final (i, day)
      in [2, 4, 4, 8, 9, 9, 9, 12, 15, 17, 17, 17, 17, 22, 25, 29].indexed)
    {
      'id': 100 + i,
      'title': [
        'Library reading club',
        'Science lab',
        'Campus exhibition',
        'Sports practice'
      ][i % 4],
      'event_type': 'cultural',
      'start_date': DateTime(DateTime.now().year, 9, day)
          .toIso8601String()
          .substring(0, 10),
      'all_day': true,
      'is_holiday': false,
      'audience': 'all',
    },
  {
    'id': 1,
    'title': 'School winter break',
    'event_type': 'holiday',
    'start_date': _date(2),
    'end_date': _date(3),
    'all_day': true,
    'is_holiday': true,
    'audience': 'all'
  },
  {
    'id': 2,
    'title': 'Campus exhibition',
    'preview_cover_asset': 'assets/illustrations/school-building.webp',
    'description': 'Sample exhibition in the campus assembly hall.',
    'event_type': 'cultural',
    'start_date': _date(1),
    'all_day': false,
    'start_time': '10:00',
    'end_time': '12:00',
    'location': 'Assembly hall',
    'is_holiday': false,
    'audience': 'all'
  },
  {
    'id': 3,
    'title': 'Sports day rehearsal',
    'event_type': 'sports',
    'start_date': _date(5),
    'all_day': true,
    'is_holiday': false,
    'audience': 'all'
  },
];
final _dashboard = {
  'kpis': {
    'total_students': _students.length,
    'total_teachers': _teachers.length,
    'total_classes': _classes.length,
    'today_attendance_percent': 94,
    'total_billed': 45000,
    'fee_collection_percent': 82,
  },
  'recent_notices': _notices,
  'upcoming_exams': _exams,
};
http.Response _json(Object? data, [int status = 200]) => http.Response(
      jsonEncode(data),
      status,
      headers: {'content-type': 'application/json'},
    );
Future<http.Response> _baseRequest(http.Request req) async {
  final path = req.url.path.replaceFirst(RegExp(r'^/api'), '');
  if (path == '/auth/login' && req.method == 'POST') {
    // Explicit synthetic preview sign-in only. Never forwards credentials or requests.
    if (!_validPreviewLogin(req)) return _invalidPreviewLogin();
    return _json({
      'access_token': 'visual-preview-only',
      'user': _user,
      'organization': _org,
      'campuses': _campuses,
    });
  }
  if (req.method != 'GET')
    return _json({
      'detail': 'Design preview only. Changes to school records are disabled.',
    }, 403);
  switch (path) {
    case '/auth/me':
      return _json({..._user, 'organization': _org});
    case '/auth/tenant-context':
      return _json({'scoped': false});
    case '/dashboard/overview':
      return _json(_family
          ? {
              'kpis': {'today_attendance_percent': 96},
              'recent_notices': _notices,
              'upcoming_exams': [_exams.first]
            }
          : _dashboard);
    case '/campuses':
      return _json(_campuses);
    case '/classes':
      return _json(_role == 'student'
          ? [_classes.first]
          : _role == 'parent'
              ? _classes.take(2).toList()
              : _classes);
    case '/students':
      final records = _role == 'student'
          ? [_students.first]
          : _role == 'parent'
              ? [_students.first, _students[_classCounts.first]]
              : _students;
      final cl = req.url.queryParameters['class_id'];
      final query =
          (req.url.queryParameters['search'] ?? '').trim().toLowerCase();
      return _json(records
          .where((s) =>
              (cl == null || '${s['class_id']}' == cl) &&
              (query.isEmpty ||
                  [
                    'full_name',
                    'roll_number',
                    'admission_number',
                    'email'
                  ].any((key) =>
                      (s[key] ?? '').toString().toLowerCase().contains(query))))
          .toList());
    case '/teachers':
      if (_family)
        return _json({'detail': 'Not available to this account'}, 403);
      return _json(_teachers);
    case '/departments':
      return _json(_family ? [] : _departments);
    case '/shifts':
      return _json(_shifts);
    case '/academic-years':
      return _json(_academicYears);
    case '/classes/rooms':
      return _json(_family ? [] : _rooms);
    case '/subjects':
      final cid = req.url.queryParameters['class_id'];
      return _json(_subjects
          .where((sub) =>
              (cid == null || '${sub['class_id']}' == cid) &&
              _scopedClasses.any((c) => c['id'] == sub['class_id']))
          .toList());
    case '/assignments':
      final cls = req.url.queryParameters['class_id'];
      final assignments = _allAssignments
          .where((a) => _scopedClasses.any((c) => a['class_id'] == c['id']));
      return _json(assignments
          .where((r) => cls == null || '${r['class_id']}' == cls)
          .toList());
    case '/exams':
      return _json(_family
          ? _allExams.where((e) => e['is_published'] == true).toList()
          : _allExams);
    case '/timetable':
      final cls = req.url.queryParameters['class_id'];
      return _json(_timetable
          .where((s) =>
              (cls == null || '${s['class_id']}' == cls) &&
              _scopedClasses.any((c) => c['id'] == s['class_id']) &&
              (req.url.queryParameters['shift_id'] == null ||
                  req.url.queryParameters['shift_id'] == '1'))
          .toList());
    case '/timetable/workload':
      return _json(_family
          ? []
          : [
              for (final t in _teachers)
                {
                  'teacher_id': t['user_id'],
                  'user_id': t['user_id'],
                  'teacher_name': t['full_name'],
                  'full_name': t['full_name'],
                  'weekly_hours_scheduled': _timetable
                          .where((s) => s['teacher_id'] == t['user_id'])
                          .length *
                      .75,
                  'max_weekly_hours': 24.0
                }
            ]);
    case '/staff-attendance/directory':
      return _json(_family
          ? []
          : _teachers
              .map((t) => {
                    'id': t['user_id'],
                    'full_name': t['full_name'],
                    'staff_category': 'teaching',
                    'designation': t['designation']
                  })
              .toList());
    case '/staff-attendance':
      return _json(_family
          ? []
          : [
              for (final t in _teachers
                  .where((t) => _role != 'faculty' || t['user_id'] == 12))
                for (final log
                    in _attendanceLogs(t['id'] as int, staff: true).take(18))
                  {
                    ...log,
                    'user_id': t['user_id'],
                    'staff_name': t['full_name'],
                    'staff_category': 'teaching'
                  }
            ]);
    case '/payroll/structures':
      return _json(_family || _role == 'faculty'
          ? []
          : [
              for (final t in _teachers)
                {
                  'user_id': t['user_id'],
                  'staff_name': t['full_name'],
                  'designation': t['designation'],
                  'staff_category': 'teaching',
                  'basic_salary': 30000,
                  'net_monthly': 35500,
                  'housing_allowance': 6000,
                  'deductions': 500
                }
            ]);
    case '/payroll/payslips':
      final month = req.url.queryParameters['month'];
      return _json(_family || _role == 'faculty'
          ? []
          : [
              for (final t in _teachers)
                for (var m = 0; m < 24; m++)
                  if (month == null || _monthAgo(m) == month)
                    {
                      'id': (t['id'] as int) * 100 + m,
                      'user_id': t['user_id'],
                      'staff_name': t['full_name'],
                      'staff_category': 'teaching',
                      'month': _monthAgo(m),
                      'gross_salary':
                          36000 + (t['id'] as int) * 1500 + (23 - m) * 100,
                      'net_salary':
                          34000 + (t['id'] as int) * 1500 + (23 - m) * 100,
                      'status': m == 0 ? 'draft' : 'paid',
                      'present_days': 22,
                      'working_days': 22,
                      'unpaid_leave_days': 0,
                      'leave_deduction': 0
                    }
            ]);
    case '/leaves/requests':
      return _json(_family
          ? []
          : [
              for (final t in _teachers
                  .where((t) => _role != 'faculty' || t['user_id'] == 12))
                {
                  'id': t['id'],
                  'user_id': t['user_id'],
                  'staff_name': t['full_name'],
                  'leave_type': 'casual',
                  'start_date': _monthDay(1, 7),
                  'end_date': _monthDay(1, 8),
                  'reason': 'Personal leave (sample)',
                  'status': 'approved'
                }
            ]);
    case '/leaves/policies':
      return _json(_family
          ? []
          : [
              {
                'id': 1,
                'name': 'Casual leave',
                'leave_type': 'casual',
                'annual_days': 12,
                'is_paid': true
              }
            ]);
    case '/leaves/balances':
      return _json(_family
          ? {}
          : {
              'casual': {'total': 12, 'used': 2, 'remaining': 10}
            });
    case '/attendance/class':
      final classId = req.url.queryParameters['class_id'] ?? '1';
      final scoped = _role == 'student'
          ? [_students.first]
          : _role == 'parent'
              ? [_students.first, _students[_classCounts.first]]
              : _students;
      return _json([
        for (final entry
            in scoped.where((v) => '${v['class_id']}' == classId).indexed)
          {
            'student_id': entry.$2['id'],
            'status': entry.$1 == 4
                ? 'absent'
                : entry.$1 == 5
                    ? 'late'
                    : 'present'
          }
      ]);
    case '/fees/invoices':
      return _json(_family ? [_invoices.first] : _invoices);
    case '/library/books':
      final search = (req.url.queryParameters['search'] ?? '').toLowerCase();
      return _json(_books
          .where((b) =>
              search.isEmpty ||
              b.values.any((v) => v.toString().toLowerCase().contains(search)))
          .toList());
    case '/notices':
      return _json(_notices);
    case '/events':
      final month = req.url.queryParameters['month'];
      final events = <Map<String, dynamic>>[
        ..._events,
        for (var m = 1; m < 24; m++)
          if (!_monthAgo(m).endsWith('-09') ||
              !_monthAgo(m).startsWith('${DateTime.now().year}'))
            {
              'id': 300 + m,
              'title': m % 2 == 0
                  ? 'Campus project showcase'
                  : 'School community day',
              'event_type': 'cultural',
              'start_date': _monthDay(m, 15),
              'end_date': _monthDay(m, 15),
              'all_day': true,
              'is_holiday': false,
              'audience': 'all',
              'description': 'Sample historical event',
              'location': 'Main Campus'
            },
      ];
      return _json(events
          .where((e) =>
              month == null || (e['start_date'] as String).startsWith(month))
          .map((e) => {...e, 'is_published': true})
          .toList());
    case '/chat/messages':
      return _json([
        {
          'id': 1,
          'sender_id': 12,
          'sender_name': 'Samira Khan',
          'message': 'Welcome to the campus discussion.',
          'created_at': _date(0)
        },
        {
          'id': 2,
          'sender_id': 2,
          'sender_name': 'Daniel Thomas',
          'message': 'Please check the timetable for your next class.',
          'created_at': _date(0)
        },
      ]);
    case '/platform/organizations':
      if (_role != 'platform')
        return _json({'detail': 'Tenant-scoped account.'}, 403);
      return _json({
        'items': [
          {
            ..._org,
            'is_active': true,
            'plan': 'Academy',
            'user_counts': {'students': 50, 'teachers': 6}
          },
          {
            'id': 2,
            'name': 'Cedar College (Sample)',
            'slug': 'cedar-sample',
            'institution_type': 'college',
            'is_active': true,
            'plan': 'Campus',
            'subscription_status': 'trial',
            'user_counts': {'students': 120, 'teachers': 12}
          },
          {
            'id': 3,
            'name': 'Maple Learning Centre (Sample)',
            'slug': 'maple-sample',
            'institution_type': 'coaching',
            'is_active': false,
            'plan': 'Starter',
            'subscription_status': 'trial',
            'user_counts': {'students': 32, 'teachers': 4}
          },
        ]
      });
    case '/fees/summary':
      return _json({
        'pending_amount': _family ? 0 : 8000,
        'total_amount': _family ? 9000 : 45000,
        'paid_amount': _family ? 9000 : 37000,
      });
    case '/payments/status':
      return _json({'enabled': false, 'keys_configured': false});
    case '/institution-settings':
      return _json({});
    case '/attendance/summary':
      return _json({
        'present': _family ? 24 : 47,
        'absent': _family ? 1 : 2,
        'late': _family ? 0 : 1,
        'total': _family ? 25 : 50
      });
    case '/promotions':
      return _family ? _json([]) : _json(_promotionHistory);
    case '/promotions/summary':
      return _family
          ? _json({})
          : _json({
              'total_promotions': _promotionHistory.length,
              'by_type': {
                'class_promotion': _promotionHistory.length,
                'single_promotion': 0,
                'transfer': 0,
                'rollover': 0
              }
            });
    case '/organization/dns':
      return _json({});
    case '/auth/find-school':
      return _json({'institutions': []});
    case '/auth/check-subdomain':
      return _json({'available': false, 'reason': 'Preview only'});
    default:
      if (RegExp(r'^/teachers/\d+/overview$').hasMatch(path)) {
        if (_family)
          return _json({'detail': 'Not available to this account'}, 403);
        final id = int.tryParse(path.split('/')[2]);
        final teacher = _teachers.where((t) => t['id'] == id).firstOrNull;
        if (teacher == null) return _json({'detail': 'Faculty not found'}, 404);
        if (_role == 'faculty' && teacher['user_id'] != 12) {
          final data = _facultyOverview(teacher);
          return _json({
            ...data,
            'payslips': [],
            'attendance': {},
            'leaves': [],
            'activity': []
          });
        }
        return _json(_facultyOverview(teacher));
      }
      if (RegExp(r'^/assignments/\d+/submissions$').hasMatch(path)) {
        final id = int.tryParse(path.split('/')[2]);
        final a = _allAssignments.where((x) => x['id'] == id).firstOrNull;
        if (a == null) return _json([]);
        return _json([
          for (final (i, student) in _studentsFor(a['class_id'])
              .take(a['submissions_count'] as int)
              .indexed)
            {
              'id': i + 1,
              'student_id': student['id'],
              'student_name': student['full_name'],
              'status': 'graded',
              'submitted_at': a['due_date'],
              'marks_obtained': 17 + i % 3,
              'feedback': 'Sample coursework review'
            }
        ]);
      }
      if (RegExp(r'^/exams/\d+/(results|grades|schedules)$').hasMatch(path)) {
        final id = int.tryParse(path.split('/')[2]), type = path.split('/')[3];
        final e = _allExams.where((x) => x['id'] == id).firstOrNull;
        if (e == null || (_family && e['is_published'] != true))
          return _json({'detail': 'Exam unavailable'}, 404);
        final cls = req.url.queryParameters['class_id'],
            sid = req.url.queryParameters['student_id'];
        final participants = _scopedStudents
            .where((s) =>
                (cls == null || '${s['class_id']}' == cls) &&
                (sid == null || '${s['id']}' == sid))
            .take(12)
            .toList();
        final schedules = [
          for (final sub in _subjects.where(
              (s) => _scopedClasses.any((c) => c['id'] == s['class_id'])))
            {
              'id': id! * 100 + (sub['id'] as int),
              'class_id': sub['class_id'],
              'subject_id': sub['id'],
              'subject_name': sub['name'],
              'max_marks': 100,
              'exam_date': e['start_date']
            }
        ];
        if (type == 'schedules') return _json(schedules);
        if (type == 'grades')
          return _json([
            if (e['is_published'] == true)
              for (final (i, student) in participants.indexed)
                for (final sub in _subjects
                    .where((s) => s['class_id'] == student['class_id']))
                  {
                    'student_id': student['id'],
                    'student_name': student['full_name'],
                    'exam_schedule_id': id! * 100 + (sub['id'] as int),
                    'subject_name': sub['name'],
                    'marks_obtained': 96 - i % 12,
                    'max_marks': 100,
                    'passing_marks': 35,
                    'grade_letter': 'A',
                    'remarks': 'Sample assessed work'
                  }
          ]);
        return _json({
          'is_published': e['is_published'],
          'results': [
            if (e['is_published'] == true)
              for (final (i, student) in participants.indexed)
                {
                  'rank': i + 1,
                  'student_name': student['full_name'],
                  'total_obtained': (96 - i % 12) * 3,
                  'total_max': 300,
                  'percentage': 96 - i % 12,
                  'overall_grade': 'A',
                  'result': 'PASS'
                }
          ]
        });
      }
      if (RegExp(r'^/attendance/student/\d+/history$').hasMatch(path)) {
        final id = int.tryParse(path.split('/')[3]);
        if (_family &&
            id != _students.first['id'] &&
            !(_role == 'parent' && id == _students[_classCounts.first]['id'])) {
          return _json({'detail': 'Not linked'}, 403);
        }
        return _json({
          'student_id': id,
          'records': [
            for (final (i, log) in _attendanceLogs(id ?? 0).indexed)
              {
                'id': 10000 + i,
                ...log,
                'class_id': _students
                        .where((s) => s['id'] == id)
                        .firstOrNull?['class_id'] ??
                    1
              },
            for (var i = 1; i <= 26; i++)
              if (DateTime.now().subtract(Duration(days: i)).weekday <= 5)
                {
                  'id': i,
                  'date': _date(-i),
                  'status': i == 8
                      ? 'absent'
                      : i == 17
                          ? 'late'
                          : 'present',
                  'class_id': 1
                }
          ]
        });
      }
      if (RegExp(r'^/classes/\d+/overview$').hasMatch(path)) {
        if (_family || _role == 'faculty')
          return _json({'detail': 'Restricted sample class overview'}, 403);
        final id = int.tryParse(path.split('/')[2]);
        final count = _students.where((s) => s['class_id'] == id).length;
        final cls = _classes.where((c) => c['id'] == id).firstOrNull;
        if (cls == null) return _json({'detail': 'Class not found'}, 404);
        final students = _studentsFor(id);
        final slots = _timetable.where((s) => s['class_id'] == id).toList();
        final logs = [
          for (final student in students)
            ..._attendanceLogs(student['id'] as int)
        ];
        final sampleExam = _historicalExams.first;
        final classSubjects =
            _subjects.where((s) => s['class_id'] == id).toList();
        return _json({
          'class_info': {
            ...cls,
            'academic_year': _academicYears.first['name'],
            'campus_name': 'Main Campus',
            'shift_name': 'Morning',
            'room_number': 'A-0${id! + 1}',
            'class_teacher': _teachers[(id - 1) % 6]
          },
          'students': students,
          'teachers': _teachers
              .where((t) => slots.any((s) => s['teacher_id'] == t['user_id']))
              .toList(),
          'subjects': classSubjects,
          'timetable': slots,
          'exams': [
            {
              'exam_name': sampleExam['name'],
              'is_published': true,
              'subjects': [
                for (final sub in classSubjects)
                  {
                    'subject_name': sub['name'],
                    'max_marks': 100,
                    'exam_date': sampleExam['start_date']
                  }
              ],
              if (students.isNotEmpty)
                'highest_scorer': {
                  'student_name': students.first['full_name'],
                  'obtained': 288,
                  'max': 300,
                  'percentage': 96
                }
            }
          ],
          'overall_toppers': [
            for (final (i, st) in students.take(3).indexed)
              {
                'student_name': st['full_name'],
                'obtained': 288 - i * 6,
                'max': 300,
                'percentage': 96 - i * 2
              }
          ],
          'fees': {'total_paid': 0, 'pending_amount': 0},
          'attendance': {
            ..._attendanceRollup(logs),
            'recent_dates': [
              for (var i = 1; i <= 12; i++)
                if (DateTime.now().subtract(Duration(days: i)).weekday <= 5)
                  {
                    'date': _date(-i),
                    'present': count - (i % 3),
                    'absent': i % 3 == 2 ? 1 : 0,
                    'late': i % 3 == 0 ? 0 : 1,
                    'total': count
                  }
            ]
          }
        });
      }
      if (RegExp(r'^/students/\d+/overview$').hasMatch(path)) {
        final id = int.tryParse(path.split('/')[2]);
        final person = _students.where((s) => s['id'] == id).firstOrNull;
        if (person == null ||
            (_family &&
                id != _students.first['id'] &&
                !(_role == 'parent' &&
                    id == _students[_classCounts.first]['id']))) {
          return _json({'detail': 'Student not found'}, 404);
        }
        final populated = id == _students.first['id'] ||
            id == _students[_classCounts.first]['id'];
        return _json({
          'student': person,
          'attendance': populated
              ? _attendanceRollup(_attendanceLogs(id!))
              : {'total_days': 0, 'history': []},
          'exams_taken': populated
              ? [
                  for (final e in _historicalExams)
                    {
                      'exam_name': e['name'],
                      'subject_name': 'Mathematics',
                      'exam_date': e['start_date'],
                      'marks_obtained': 88,
                      'max_marks': 100,
                      'passing_marks': 35,
                      'grade_letter': 'A'
                    },
                  {
                    'exam_name': 'Midterm assessment',
                    'subject_name': 'Mathematics',
                    'exam_date': _date(-20),
                    'marks_obtained': 87,
                    'max_marks': 100,
                    'passing_marks': 35,
                    'grade_letter': 'A'
                  },
                  {
                    'exam_name': 'Midterm assessment',
                    'subject_name': 'Science',
                    'exam_date': _date(-18),
                    'marks_obtained': 92,
                    'max_marks': 100,
                    'passing_marks': 35,
                    'grade_letter': 'A+'
                  }
                ]
              : [],
          'exams_missed': populated
              ? [
                  {
                    'exam_name': 'Practice assessment',
                    'subject_name': 'English',
                    'exam_date': _date(-7),
                    'start_time': '09:00',
                    'end_time': '10:00'
                  }
                ]
              : [],
          'activity': populated
              ? [
                  {'action': 'Attendance recorded', 'created_at': _date(-1)},
                  {
                    'action': 'Assessment result published',
                    'created_at': _date(-18)
                  },
                  {'action': 'Enrollment completed', 'created_at': _date(-120)}
                ]
              : [],
          'fees': {},
          'leaves': [],
          'certificates': [],
          'library_issues': [],
        });
      }
      return _json(<dynamic>[]);
  }
}

Future<void> main() async {
  await http.runWithClient(() async {
    WidgetsFlutterBinding.ensureInitialized();
    // ignore: invalid_use_of_visible_for_testing_member
    AppConstants.webHostOverride = 'localhost';
    final auth = AuthProvider();
    final params = Uri.base.queryParameters;
    final role = params['role'];
    _stressPreview = params['data'] != 'small';
    // Follow the actual current month unless a valid explicit review
    // month is requested (e.g. ?month=2026-09).
    final reviewMonth = DateTime.tryParse('${params['month'] ?? ''}-01');
    // ignore: invalid_use_of_visible_for_testing_member
    DashboardScreen.previewCalendarMonth = reviewMonth;
    final scene = params['scene'];
    final hour =
        {'morning': 6, 'afternoon': 13, 'evening': 18, 'night': 22}[scene];
    if (hour != null) {
      final current = DateTime.now();
      // ignore: invalid_use_of_visible_for_testing_member
      DashboardScreen.previewEnvironmentTime =
          DateTime(current.year, current.month, current.day, hour);
    }
    _role = const ['owner', 'faculty', 'student', 'parent', 'platform']
            .contains(role)
        ? role!
        : 'owner';
    if (params['theme'] == 'dark') auth.toggleDarkMode();
    // Any link or reload starts signed out. The QA role controls choose only
    // sample data, never an authenticated session.
    ApiService().clearSession();
    await auth.logout();
    runApp(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider<HierarchyProvider>(
              create: (_) => _stressPreview
                  ? _StressHierarchyProvider()
                  : HierarchyProvider()),
        ],
        child: EduFlowApp(
            showWelcome: params['welcome'] == '1' || params['guest'] == '1',
            previewCredentials: previewCredentials),
      ),
    );
  }, () => MockClient(_request));
}

// Extra synthetic display fixtures for the R21 browser review. They are
// isolated to the preview entrypoint; all write requests remain blocked.
http.Response? _r21ReadOnlyModuleFixture(http.Request request) {
  if (_role != 'owner' || request.method != 'GET') return null;
  final path = request.url.path.replaceFirst(RegExp(r'^/api'), '');
  if (path.startsWith('/health/students/')) {
    final filter = request.url.queryParameters['kind'];
    final records = <Map<String, dynamic>>[
      {
        'id': 1,
        'title': 'Routine clinic check',
        'kind': 'clinic_visit',
        'recorded_on': '2026-12-18',
        'confidential': false,
        'notes': 'Fictional preview entry'
      },
      {
        'id': 2,
        'title': 'Scheduled wellness review',
        'kind': 'counselling',
        'recorded_on': '2026-12-16',
        'confidential': true,
        'notes': 'Example confidential marker; not real student data'
      },
    ];
    return _json(records
        .where((record) => filter == null || record['kind'] == filter)
        .toList());
  }
  switch (path) {
    case '/api-keys':
      return _json([
        {
          'id': 1,
          'name': 'Example accounts integration',
          'prefix': 'SAMPLE',
          'revoked': false,
          'created_at': '2026-12-14'
        }
      ]);
    case '/webhooks':
      return _json([
        {
          'id': 1,
          'url': 'https://example.invalid/events',
          'events': ['fees.payment_recorded']
        }
      ]);
    case '/mfa/status':
      return _json({'enabled': false, 'recovery_codes_left': 0});
    case '/push/status':
      return _json({
        'configured': false,
        'devices': 1,
        'message': 'Synthetic preview only; no notifications are sent.'
      });
    case '/push/devices':
      return _json([
        {
          'id': 1,
          'platform': 'android',
          'token_tail': 'SAMPLE',
          'last_seen_at': '2026-12-18'
        }
      ]);
    default:
      return null;
  }
}

Future<http.Response> _request(http.Request req) async => _stressPreview
    ? await _stressRequest(req)
    : (_r21ReadOnlyModuleFixture(req) ?? await _baseRequest(req));

/// Small regression fixture, preserving existing test expectations.
Future<http.Response> previewFixtureResponse(http.Request request) =>
    _baseRequest(request);

/// Dataset used by the live QA preview, separately exercised by stress tests.
Future<http.Response> previewStressFixtureResponse(http.Request request) =>
    _stressRequest(request);

/// Test harness for populated local-only workflows in the actual screens.
HierarchyProvider previewStressHierarchyProvider() =>
    _StressHierarchyProvider();

/// Every widget-test case must set its synthetic role before mounting.
void previewStressUseRole(String role) {
  if (!const ['owner', 'faculty', 'student', 'parent', 'platform']
      .contains(role)) {
    throw ArgumentError('Unsupported sample role');
  }
  _role = role;
}

/// Test isolation: revert preview-only mutations; never affects production state.
void previewStressReset() {
  _qaResetCore();
  _qaBoardGrades.clear();
  _qaAttendanceOverrides.clear();
  _qaGradeOverrides.clear();
  _qaStudents.removeWhere((s) => (s['id'] as int) >= 1000);
  _qaTeachers.removeWhere((t) => (t['id'] as int) >= 1000);
  _qaStaff.removeWhere((t) => (t['id'] as int) >= 30000);
  _qaCurrentPunch.clear();
  _qaExtraRows.clear();
  _qaBeds.clear();
  _qaProfile.clear();
  _qaPreferenceOverrides.clear();
  _qaNotificationOverrides.clear();
  _qaExtraId = 50000;
  _role = 'owner';
}
