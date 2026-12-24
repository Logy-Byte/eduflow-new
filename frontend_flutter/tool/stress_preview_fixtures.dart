part of 'design_preview.dart';

// Fictional, deterministic stress fixtures. Only the private design preview
// imports this part; no production widget, transport or database is modified.
// Stable entity IDs/foreign keys; cached list construction, query filtering on
// demand. Reference catalogs intentionally retain their real cardinalities.
typedef _Row = Map<String, dynamic>;
const _stressRecordCount = 120;
const _stressSubjects = [
  'Mathematics',
  'Science',
  'English',
  'History',
  'Geography',
  'Commerce',
  'Computer Science',
  'Art',
  'Physical Education',
  'Environmental Studies'
];
String _qaId(int i, [int n = 4]) => i.toString().padLeft(n, '0');
String _qaPhone(int n) =>
    '000${_qaId(n, 7)}'; // visibly non-dialable, not real PII
String _qaEmail(String type, int n) => '$type-${_qaId(n)}@example.invalid';
String _qaName(String type, int n) => 'Sample $type ${_qaId(n, 3)}';
String _qaIso(int delta, [String hour = '09:00:00']) => '${_date(delta)}T$hour';
int _qaTeacherId(int i) => 12 + i;
int _qaStudentUserId(int id) => 10000 + id;
int _qaParentUserId(int id) => (id == 1 || id == 5) ? 51 : 20000 + id;
String _qaClassLabel(_Row row) => '${row['name']} ${row['section']}';

final _qaCampuses = <_Row>[
  {
    'id': 1,
    'name': 'Main Campus',
    'is_main': true,
    'address': '100 Fictional Learning Avenue',
    'phone': '0000000001',
    'email': 'campus-main@example.invalid'
  },
  {
    'id': 2,
    'name': 'North Campus',
    'is_main': false,
    'address': '200 Fictional Learning Avenue',
    'phone': '0000000002',
    'email': 'campus-north@example.invalid'
  },
  {
    'id': 3,
    'name': 'South Campus',
    'is_main': false,
    'address': '300 Fictional Learning Avenue',
    'phone': '0000000003',
    'email': 'campus-south@example.invalid'
  },
];
final _qaTeachers = <_Row>[
  for (var i = 0; i < 144; i++)
    {
      'id': i + 1,
      'user_id': _qaTeacherId(i),
      'full_name': i == 0 ? 'Samira Khan (Sample)' : _qaName('Faculty', i + 1),
      'employee_code': 'QA-FAC-${_qaId(i + 1)}',
      'email': _qaEmail('faculty', i + 1),
      'phone': _qaPhone(100000 + i),
      'status': 'active',
      'is_active': true,
      'campus_id': 1,
      'designation': 'Faculty · ${_stressSubjects[i % 10]}',
      'department_id': i % 3 + 1,
      'department_name': _departments[i % 3]['name'],
      'shift_id': i % 2 + 1,
      'shift_name': _shifts[i % 2]['name'],
      'qualification': 'M.Ed., B.Ed.',
      'specialization': _stressSubjects[i % 10],
      'employment_type': i % 9 == 0 ? 'visiting_lecturer' : 'permanent',
      'joining_date': _date(-730 - i * 3),
      'max_weekly_hours': 24.0,
      'hourly_rate': i % 9 == 0 ? 600.0 : 0.0,
      'staff_category': 'teaching',
    },
];
final _qaClasses = <_Row>[
  for (var i = 0; i < _stressRecordCount; i++)
    {
      'id': i + 1,
      'name': 'Grade ${i ~/ 10 + 1}',
      'section': String.fromCharCode(65 + i % 10),
      'class_teacher_id': _qaTeachers[i]['user_id'],
      'academic_year_id': 1,
      'campus_id': 1,
      'shift_id': i % 2 + 1,
      'shift_name': _shifts[i % 2]['name'],
      'capacity': 32,
      'room_id': i + 1,
      'room_number': 'QA-R${_qaId(i + 1, 3)}',
    },
];
_Row _qaMakeStudent(int id, _Row cls, [Map<String, dynamic> extra = const {}]) {
  final grade = ((cls['id'] as int) - 1) ~/ 10 + 1;
  return {
    'id': id,
    'user_id': _qaStudentUserId(id),
    'full_name': id == 1 ? 'Aarav Sharma (Sample)' : _qaName('Student', id),
    'class_id': cls['id'],
    'class_name': _qaClassLabel(cls),
    'roll_number': 'QA-${_qaId(id)}',
    'status': 'active',
    'admission_number': 'QA-ADM-${_qaId(id)}',
    'email': _qaEmail('student', id),
    'phone': _qaPhone(id),
    'parent_id': _qaParentUserId(id),
    'parent_user_id': _qaParentUserId(id),
    'parent_name': (id == 1 || id == 5)
        ? 'Nisha Sharma (Sample)'
        : _qaName('Guardian', id),
    'parent_email': _qaEmail('guardian', (id == 1 || id == 5) ? 1 : id),
    'parent_phone': _qaPhone(200000 + ((id == 1 || id == 5) ? 1 : id)),
    'admission_date': _date(-120),
    'shift_id': cls['shift_id'],
    'shift_name': cls['shift_name'],
    'campus_id': 1,
    'academic_year_id': 1,
    'dob': '${DateTime.now().year - 5 - grade}-03-15',
    'gender': id.isEven ? 'female' : 'male',
    'blood_group': ['A+', 'B+', 'O+', 'AB+'][id % 4],
    'address': '${id + 100} Fictional Student Lane, Sample City',
    ...extra,
  };
}

final _qaStudents = <_Row>[
  for (var i = 0; i < _qaClasses.length; i++)
    for (var j = 0; j < 4; j++) _qaMakeStudent(i * 4 + j + 1, _qaClasses[i]),
];
final _qaRooms = <_Row>[
  for (final c in _qaClasses)
    {
      'id': c['room_id'],
      'room_number': c['room_number'],
      'name': c['room_number'],
      'capacity': c['capacity'],
      'campus_id': 1,
      'floor': 1 + (c['id'] as int) % 4,
      'room_type': 'classroom'
    }
];
final _qaSubjects = <_Row>[
  for (var i = 0; i < _qaClasses.length; i++)
    for (var j = 0; j < 3; j++)
      {
        'id': i * 3 + j + 1,
        'name': _stressSubjects[(i + j) % 10],
        'code': 'QA-SUB-${_qaId(i * 3 + j + 1)}',
        'class_id': i + 1,
        'class_name': _qaClassLabel(_qaClasses[i]),
        'teacher_id': _qaTeachers[(i * 3 + j) % 144]['user_id'],
        'teacher_name': _qaTeachers[(i * 3 + j) % 144]['full_name'],
        'credits': 3,
        'color_key': null,
      },
];
_Row _qaSlotWithSubjectColor(_Row slot) => {...slot, 'subject_color_key': _qaSubjects.where((s) => s['id'] == slot['subject_id']).firstOrNull?['color_key']};
String _qaPeriodTime(int period, {bool end = false}) {
  final minutes = 8 * 60 + 45 + (period - 1) * 45 + (end ? 45 : 0);
  return '${_qaId(minutes ~/ 60, 2)}:${_qaId(minutes % 60, 2)}';
}

final _qaSlots = <_Row>[
  for (var i = 0; i < _qaClasses.length; i++)
    for (var d = 0; d < 5; d++)
      for (var j = 0; j < 3; j++)
        {
          'id': i * 100 + d * 10 + j + 1,
          'class_id': i + 1,
          'class_name': _qaClassLabel(_qaClasses[i]),
          'subject_id': _qaSubjects[i * 3 + j]['id'],
          'subject_name': _qaSubjects[i * 3 + j]['name'],
          'teacher_id': _qaSubjects[i * 3 + j]['teacher_id'],
          'teacher_name': _qaSubjects[i * 3 + j]['teacher_name'],
          'day_of_week': d,
          'period_number': j + 1 + i ~/ 48,
          'start_time': _qaPeriodTime(j + 1 + i ~/ 48),
          'end_time': _qaPeriodTime(j + 1 + i ~/ 48, end: true),
          'room_number': _qaClasses[i]['room_number'],
          'slot_type': 'regular',
          'shift_id': _qaClasses[i]['shift_id'],
        },
];
List<_Row> _qaCoverSlots(Object? teacherId, String date) {
  final weekday = DateTime.tryParse(date)?.weekday;
  if (weekday == null) return [];
  return _qaSlots
      .where((v) =>
          v['teacher_id'] == teacherId && v['day_of_week'] == weekday - 1)
      .toList();
}

_Row _qaCoverSlotFields(_Row slot) => {
      'timetable_slot_id': slot['id'],
      'period_number': slot['period_number'],
      'start_time': slot['start_time'],
      'end_time': slot['end_time'],
      'class_id': slot['class_id'],
      'class_name': slot['class_name'],
      'subject_id': slot['subject_id'],
      'subject_name': slot['subject_name'],
    };

final _qaAssignments = <_Row>[
  for (var i = 0; i < _qaSubjects.length; i++)
    {
      'id': i + 1,
      'title': 'Sample ${_qaSubjects[i]['name']} worksheet ${_qaId(i + 1, 3)}',
      'class_id': _qaSubjects[i]['class_id'],
      'class_name': _qaSubjects[i]['class_name'],
      'subject_id': _qaSubjects[i]['id'],
      'subject_name': _qaSubjects[i]['name'],
      'teacher_id': _qaSubjects[i]['teacher_id'],
      'teacher_name': _qaSubjects[i]['teacher_name'],
      'due_date': _date(i % 60 - 20),
      'created_at': _qaIso(i % 60 - 30),
      'max_marks': 20,
      'submissions_count': 3,
      'description':
          'Synthetic practice worksheet: solve the examples and explain each answer.',
    },
];
final _qaExams = <_Row>[
  for (var i = 0; i < _stressRecordCount; i++)
    {
      'id': i + 1,
      'name': 'Sample ${[
        'Term',
        'Unit',
        'Revision'
      ][i % 3]} assessment ${_qaId(i + 1, 3)}',
      'exam_type': ['term', 'unit', 'term'][i % 3],
      'start_date': _date(i % 24 == 0 ? 4 + i ~/ 24 : -7 - i * 4),
      'end_date': _date(i % 24 == 0 ? 6 + i ~/ 24 : -5 - i * 4),
      'is_published': i % 24 != 0,
      'description': 'Sample assessment cycle',
      'academic_year_id': i < 70 ? 1 : 2,
    },
];
final _qaInvoices = <_Row>[
  for (var i = 0; i < 480; i++)
    {
      'id': i + 1,
      'invoice_number': 'QA-INV-${_qaId(i + 1)}',
      'title': 'Sample term tuition',
      'student_id': _qaStudents[i]['id'],
      'student_name': _qaStudents[i]['full_name'],
      'roll_number': _qaStudents[i]['roll_number'],
      'class_id': _qaStudents[i]['class_id'],
      'total_amount': 9000 + (i % 4) * 500,
      'paid_amount': i % 5 == 0 ? 3000 : 9000 + (i % 4) * 500,
      'due_date': _date(i % 30 - 8),
      'created_at': _qaIso(-35 + i % 5),
      'status': i % 5 == 0 ? 'partial' : 'paid',
    },
];
final _qaPayments = <_Row>[
  for (var i = 0; i < _qaInvoices.length; i++)
    {
      'id': i + 1,
      'invoice_id': _qaInvoices[i]['id'],
      'invoice_number': _qaInvoices[i]['invoice_number'],
      'student_id': _qaInvoices[i]['student_id'],
      'student_name': _qaInvoices[i]['student_name'],
      'amount': _qaInvoices[i]['paid_amount'],
      'payment_date': _date(-10 + i % 8),
      'payment_method': ['cash', 'bank_transfer', 'upi'][i % 3],
      'transaction_id': 'QA-PAY-${_qaId(i + 1)}',
      'receipt_number': 'QA-RCPT-${_qaId(i + 1)}',
      'status': 'completed',
      'remarks': 'Synthetic transaction (no funds moved)',
    },
];
final _qaFeeCategories = <_Row>[
  for (final (i, name)
      in ['Tuition', 'Library', 'Activity', 'Transport', 'Laboratory'].indexed)
    {'id': i + 1, 'name': name, 'description': 'Sample $name charge'}
];
final _qaFeeStructures = <_Row>[
  for (var i = 0; i < _qaClasses.length; i++)
    {
      'id': i + 1,
      'class_id': i + 1,
      'class_name': _qaClassLabel(_qaClasses[i]),
      'category_id': 1,
      'category_name': 'Tuition',
      'amount': 9000,
      'frequency': 'term',
      'academic_year_id': 1,
      'description': 'Sample term fee',
    }
];
final _qaBooks = <_Row>[
  for (var i = 0; i < _stressRecordCount; i++)
    {
      'id': i + 1,
      'title': 'Sample ${_stressSubjects[i % 10]} reader ${_qaId(i + 1, 3)}',
      'author': 'Northfield Sample Editorial Team',
      'isbn': 'QA-ISBN-${_qaId(i + 1)}',
      'rack_number': 'QA-RACK-${_qaId(i ~/ 10 + 1, 2)}',
      'category': _stressSubjects[i % 10],
      'publisher': 'Fictional Learning Press',
      'total_copies': 12,
      'available_copies': 8,
    },
];
final _qaBookIssues = <_Row>[
  for (var i = 0; i < 480; i++)
    {
      'id': i + 1,
      'book_id': _qaBooks[i % 120]['id'],
      'book_title': _qaBooks[i % 120]['title'],
      'user_id': _qaStudents[i]['user_id'],
      'user_name': _qaStudents[i]['full_name'],
      'student_id': _qaStudents[i]['id'],
      'issue_date': _date(-10 + i % 3),
      'due_date': _date(4 + i % 3),
      'status': 'issued',
      'fine_amount': 0,
    }
];
final _qaNotices = <_Row>[
  for (var i = 0; i < _stressRecordCount; i++)
    {
      'id': i + 1,
      'title': 'Sample ${[
        'Campus update',
        'Exam schedule',
        'Library bulletin',
        'Sports event announcement'
      ][i % 4]} ${_qaId(i + 1, 3)}',
      'content':
          'Fictional announcement for layout testing; no real campus notification.',
      'priority': i % 8 == 0 ? 'urgent' : 'normal',
      'category': ['general', 'exam', 'general', 'events'][i % 4],
      'created_at': _qaIso(-i ~/ 4),
      'created_by_name': 'Alex Morgan (Sample)',
      'audience': 'all',
    }
];
final _qaEvents = <_Row>[
  // 120 events and 120 holidays across the year, with intentional density in
  // September (the existing preview calendar defaults to September).
  for (var i = 0; i < 240; i++)
    {
      'id': i + 1,
      'title':
          'Sample ${i.isEven ? 'Campus event' : 'School holiday'} ${_qaId(i + 1, 3)}',
      'event_type':
          i.isOdd ? 'holiday' : ['cultural', 'sports', 'academic'][i % 3],
      'start_date':
          DateTime(DateTime.now().year, i < 60 ? 9 : (i % 12) + 1, i % 27 + 1)
              .toIso8601String()
              .substring(0, 10),
      'end_date':
          DateTime(DateTime.now().year, i < 60 ? 9 : (i % 12) + 1, i % 27 + 1)
              .toIso8601String()
              .substring(0, 10),
      'all_day': i.isOdd,
      'start_time': '10:00',
      'end_time': '12:00',
      'location': 'Sample Assembly Hall',
      'is_holiday': i.isOdd,
      'is_published': true,
      'description': 'Synthetic calendar item for QA',
      'audience': 'all',
    }
];
final _qaOrganizations = <_Row>[
  {
    ..._org,
    'email': 'institution-main@example.invalid',
    'is_active': true,
    'plan': 'Academy',
    'user_counts': {
      'students': _qaStudents.length,
      'teachers': _qaTeachers.length,
      'staff': 24
    }
  },
  for (var i = 1; i < 120; i++)
    {
      'id': i + 1,
      'name': 'Sample Institution ${_qaId(i + 1, 3)}',
      'slug': 'qa-institution-${_qaId(i + 1)}',
      'institution_type': ['k12_school', 'college', 'coaching'][i % 3],
      'is_active': i % 9 != 0,
      'plan': ['Academy', 'Campus', 'Starter'][i % 3],
      'subscription_status': i % 4 == 0 ? 'trial' : 'active',
      'email': _qaEmail('institution', i + 1),
      'currency': 'INR',
      'timezone': 'Asia/Kolkata',
      'user_counts': {
        'students': 180 + i * 4,
        'teachers': 18 + i,
        'staff': 6 + i % 8
      },
    }
];
final _qaInvitations = <_Row>[
  for (var i = 0; i < _stressRecordCount; i++)
    {
      'id': i + 1,
      'host_school': _qaOrganizations[1 + i % 119]['name'],
      'host_school_id': _qaOrganizations[1 + i % 119]['id'],
      'partner_name': i.isEven
          ? _qaOrganizations.first['name']
          : 'Sample International Partner ${_qaId(i + 1, 3)}',
      'event': _qaEvents[(i * 2) % _qaEvents.length],
      'event_id': _qaEvents[(i * 2) % _qaEvents.length]['id'],
      'status': ['invited', 'accepted', 'declined'][i % 3],
      'participants_count': 10 + i % 21,
      'created_at': _qaIso(-i % 30),
      'invited_at': _qaIso(-i % 30),
      'invitation_type': i.isEven ? 'institutional' : 'external',
    },
];
final _qaPromotions = <_Row>[
  for (var i = 0; i < 480; i++)
    {
      'id': i + 1,
      'student_id': _qaStudents[i]['id'],
      'student_name': _qaStudents[i]['full_name'],
      'promotion_type': 'class_promotion',
      'from_class_name': 'Previous academic class',
      'to_class_id': _qaStudents[i]['class_id'],
      'to_class_name': _qaStudents[i]['class_name'],
      'exam_title': _qaExams[1]['name'],
      'reason': 'Synthetic annual academic advancement',
      'promoted_at': _monthDay(6 + i % 2, 1),
      'promoted_by_name': 'Alex Morgan (Sample)',
    }
];
final _qaStaff = <_Row>[
  {
    'id': 1,
    'user_id': 1,
    'full_name': 'Alex Morgan',
    'staff_category': 'administration',
    'role_name': 'Principal',
    'designation': 'Principal'
  },
  for (final t in _qaTeachers)
    {
      'id': t['user_id'],
      'user_id': t['user_id'],
      'full_name': t['full_name'],
      'staff_category': 'teaching',
      'role_name': 'Faculty',
      'designation': t['designation'],
      'shift_id': t['shift_id']
    },
  for (var i = 0; i < 24; i++)
    {
      'id': 500 + i,
      'user_id': 500 + i,
      'full_name': _qaName('Support staff', i + 1),
      'staff_category': 'non_teaching',
      'role_name': 'Support staff',
      'designation': [
        'Office assistant',
        'Library assistant',
        'Facilities assistant'
      ][i % 3],
      'shift_id': 1
    },
];
final _qaStaffAttendance = <_Row>[
  for (final t in _qaStaff.where((t) => (t['id'] as int) < 1000))
    for (var d = 1; d <= 12; d++)
      {
        'id': (t['id'] as int) * 100 + d,
        'user_id': t['user_id'],
        'staff_name': t['full_name'],
        'staff_category': t['staff_category'],
        'date': _date(-d),
        'status': d % 9 == 0
            ? 'absent'
            : d % 7 == 0
                ? 'late'
                : 'present',
        'check_in': d % 9 == 0 ? null : '09:00',
        'check_out': d % 9 == 0 ? null : '16:30',
        'check_in_at': d % 9 == 0 ? null : _qaIso(-d, '09:00:00'),
        'check_out_at': d % 9 == 0 ? null : _qaIso(-d, '16:30:00'),
        'total_hours': d % 9 == 0 ? 0.0 : 7.5,
        'source': 'biometric',
      }
];
final _qaSalaryStructures = <_Row>[
  for (final t in _qaStaff.where((t) => (t['id'] as int) < 1000))
    {
      'id': t['id'],
      'user_id': t['user_id'],
      'staff_name': t['full_name'],
      'designation': t['designation'],
      'staff_category': t['staff_category'],
      'basic_salary': 30000,
      'net_monthly': 35500,
      'housing_allowance': 6000,
      'transport_allowance': 1000,
      'other_allowance': 0,
      'deductions': 1500,
      'currency': 'INR',
    }
];
final _qaPayslips = <_Row>[
  for (final t in _qaStaff.where((t) => (t['id'] as int) < 1000))
    for (var m = 0; m < 6; m++)
      {
        'id': (t['id'] as int) * 100 + m + 1,
        'user_id': t['user_id'],
        'staff_name': t['full_name'],
        'staff_category': t['staff_category'],
        'month': _monthAgo(m),
        'gross_salary': 37000,
        'net_salary': 35500,
        'basic_salary': 30000,
        'housing_allowance': 6000,
        'transport_allowance': 1000,
        'deductions': 1500,
        'status': m == 0 ? 'draft' : 'paid',
        'present_days': 22,
        'working_days': 22,
        'unpaid_leave_days': 0,
        'leave_deduction': 0,
        'payment_date': _monthDay(m, 20),
      }
];
final _qaLeaves = <_Row>[
  for (var i = 0; i < _qaStaff.length; i++)
    {
      'id': i + 1,
      'user_id': _qaStaff[i]['id'],
      'staff_name': _qaStaff[i]['full_name'],
      'applicant_name': _qaStaff[i]['full_name'],
      'staff_category': _qaStaff[i]['staff_category'],
      'total_days': 2,
      'current_step': 1,
      'required_steps': 1,
      'leave_type': 'casual',
      'start_date': _date(-8 - i % 15),
      'end_date': _date(-7 - i % 15),
      'reason': 'Synthetic personal leave',
      'status': ['approved', 'pending', 'rejected'][i % 3],
    }
];
final _qaStudentLeaves = <_Row>[
  for (var i = 0; i < 480; i++)
    {
      'id': 1000 + i,
      'student_id': _qaStudents[i]['id'],
      'user_id': _qaStudents[i]['user_id'],
      'student_name': _qaStudents[i]['full_name'],
      'applicant_name': _qaStudents[i]['full_name'],
      'total_days': 2,
      'current_step': 1,
      'required_steps': 1,
      'leave_type': 'sick',
      'start_date': _date(-15 - i % 3),
      'end_date': _date(-14 - i % 3),
      'reason': 'Synthetic learner leave',
      'status': 'approved',
    }
];
final _qaCertificates = <_Row>[
  for (var i = 0; i < 480; i++)
    {
      'id': i + 1,
      'student_id': _qaStudents[i]['id'],
      'recipient_name': _qaStudents[i]['full_name'],
      'certificate_type': 'id_card',
      'title': 'Sample student identity card',
      'certificate_number': 'QA-CERT-${_qaId(i + 1)}',
      'verification_code': 'QA-VERIFY-${_qaId(i + 1)}',
      'status': 'valid',
      'issued_date': _date(-30),
      'created_at': _qaIso(-30),
    }
];
final _qaDocRequirements = <_Row>[
  for (final (i, name) in [
    'Birth Certificate',
    'Transfer Certificate',
    'Address Proof',
    'Photo ID'
  ].indexed)
    {
      'id': i + 1,
      'name': name,
      'due_days': 30,
      'is_required': true,
      'required': true
    }
];
List<_Row> _qaDocuments(int sid) => [
      for (var i = 0; i < _qaDocRequirements.length; i++)
        {
          'id': sid * 10 + i + 1,
          'student_id': sid,
          'requirement_id': i + 1,
          'name': _qaDocRequirements[i]['name'],
          'status': [
            'verified',
            'received',
            'pending',
            'rejected'
          ][(sid + i) % 4],
          'file_name': 'sample-document-$sid-$i.pdf',
          'rejection_reason':
              (sid + i) % 4 == 3 ? 'Sample scan requires retry' : null,
        }
    ];
final _qaMessages = <_Row>[
  for (var i = 0; i < _stressRecordCount; i++)
    {
      'id': i + 1,
      'sender_id': _qaTeachers[i]['user_id'],
      'sender_name': _qaTeachers[i]['full_name'],
      'message':
          'Sample discussion ${_qaId(i + 1)}: review the practice materials for your next class.',
      'created_at': _qaIso(-i ~/ 12, '${_qaId(9 + i % 8, 2)}:30:00'),
    }
];
final _qaCommunicationLogs = <_Row>[
  for (var i = 0; i < _stressRecordCount; i++)
    {
      'id': i + 1,
      'channel': ['email', 'sms', 'whatsapp'][i % 3],
      'category': ['general', 'attendance', 'fees'][i % 3],
      'recipient_target': i % 3 == 0
          ? _qaStudents[i]['parent_email']
          : _qaStudents[i]['parent_phone'],
      'status': ['sent', 'queued', 'failed'][i % 3],
      if (i % 3 == 2)
        'error_message': 'Synthetic delivery failure (preview only)',
      'message_preview':
          'Sample notice ${_qaId(i + 1)} (not delivered to any real recipient)',
      'created_at': _qaIso(-i ~/ 5),
      'recipient_count': 1,
    }
];
final _qaCampaigns = <_Row>[
  for (var i = 0; i < _stressRecordCount; i++)
    {
      'id': i + 1,
      'name': 'Sample campaign ${_qaId(i + 1, 3)}',
      'channel': ['email', 'sms', 'whatsapp'][i % 3],
      'status': ['active', 'paused', 'completed'][i % 3],
      'calling_hours_start': '09:00',
      'calling_hours_end': '17:00',
      'max_retries': 2,
      'message': 'Synthetic campaign content',
      'created_at': _qaIso(-i ~/ 5),
    }
];
final _qaOptOuts = <_Row>[
  for (var i = 0; i < _stressRecordCount; i++)
    {
      'id': i + 1,
      'target': _qaStudents[120 + i]['parent_email'],
      'channel': ['email', 'sms', 'whatsapp'][i % 3],
      'reason': 'Synthetic DND preference',
      'created_at': _qaIso(-i ~/ 4)
    }
];

_Row get _qaUser {
  if (_role == 'student')
    return {
      ..._user,
      'id': _qaStudents.first['user_id'],
      'full_name': _qaStudents.first['full_name'],
      'email': _qaStudents.first['email']
    };
  if (_role == 'parent')
    return {
      ..._user,
      'id': 51,
      'full_name': 'Nisha Sharma (Sample)',
      'email': _qaEmail('guardian', 1)
    };
  if (_role == 'faculty')
    return {
      ..._user,
      'full_name': _qaTeachers.first['full_name'],
      'email': _qaTeachers.first['email']
    };
  return _user;
}

List<_Row> get _qaScopedStudents => _role == 'student'
    ? [_qaStudents.first]
    : _role == 'parent'
        ? _qaStudents.where((s) => s['parent_user_id'] == 51).toList()
        : _qaStudents;
Set<dynamic> get _qaScopedClassIds => _family
    ? _qaScopedStudents.map((s) => s['class_id']).toSet()
    : _qaClasses.map((c) => c['id']).toSet();
Set<dynamic> get _qaScopedStudentIds =>
    _qaScopedStudents.map((s) => s['id']).toSet();
int _qaSum(Iterable<_Row> rows, String field) =>
    rows.fold(0, (value, row) => value + ((row[field] as num?)?.toInt() ?? 0));
List<_Row> get _qaScopedInvoices => !_family
    ? _qaInvoices
    : _qaInvoices
        .where((r) => _qaScopedStudentIds.contains(r['student_id']))
        .toList();
_Row _qaFeeSummary(Iterable<_Row> invoices) {
  final total = _qaSum(invoices, 'total_amount'),
      paid = _qaSum(invoices, 'paid_amount');
  return {
    'total_amount': total,
    'paid_amount': paid,
    'pending_amount': total - paid,
    'total_invoiced': total,
    'total_collected': paid,
    'total_paid': paid,
    'balance_due': total - paid,
    'collection_rate_percent': total == 0 ? 0 : (paid * 100 / total).round(),
    'currency': 'INR'
  };
}

List<_Row> _qaStudentAttendance(int id) {
  final clsId = _qaStudents.firstWhere((s) => s['id'] == id)['class_id'];
  final dates = <String>{};
  if (id < 1000) {
    for (var i = 0; i <= 150; i++) {
      final day = _date(-i);
      if (_qaAttendanceExists(id, day, 1)) dates.add('$day:1');
    }
  }
  for (final key
      in _qaAttendanceOverrides.keys.where((k) => k.startsWith('$id:'))) {
    dates.add(key.substring('$id:'.length));
  }
  return [
    for (final (index, key) in dates.indexed)
      {
        'id': id * 100000 + index,
        'student_id': id,
        'class_id': clsId,
        'date': key.split(':').first,
        'status': _qaAttendanceStatus(
            id, key.split(':').first, int.parse(key.split(':').last)),
        'period_number': int.parse(key.split(':').last),
        'remarks': 'Sample attendance'
      }
  ];
}

final _qaAttendanceOverrides = <String, String>{};
String _qaAttendanceKey(int id, String day, int period) => '$id:$day:$period';
bool _qaAttendanceExists(int id, String day, int period) {
  if (_qaAttendanceOverrides.containsKey(_qaAttendanceKey(id, day, period)))
    return true;
  final date = DateTime.tryParse(day);
  if (date == null || id >= 1000 || period != 1 || date.weekday > 5)
    return false;
  return day.compareTo(_date(-150)) >= 0 && day.compareTo(_date(0)) <= 0;
}

String _qaAttendanceStatus(int id, String day, int period) {
  final saved = _qaAttendanceOverrides[_qaAttendanceKey(id, day, period)];
  if (saved != null) return saved;
  if (period == 1 && id <= 24) {
    final correction = _qaRows('/attendance/corrections')
        .where((r) => r['student_id'] == id && r['att_date'] == day)
        .firstOrNull;
    if (correction != null) return correction['old_status'] as String;
  }
  final elapsed = DateTime.now()
      .difference(DateTime.tryParse(day) ?? DateTime.now())
      .inDays;
  final seed = id + elapsed;
  return seed % 17 == 0
      ? 'absent'
      : seed % 13 == 0
          ? 'late'
          : 'present';
}

String _qaTodayStatus(int id) => _qaAttendanceExists(id, _date(0), 1)
    ? _qaAttendanceStatus(id, _date(0), 1)
    : 'unmarked';
_Row _qaAttendanceSummary(Iterable<_Row> students) {
  final total = students.length;
  int count(String status) =>
      students.where((s) => _qaTodayStatus(s['id'] as int) == status).length;
  final present = count('present'),
      absent = count('absent'),
      late = count('late'),
      excused = count('excused'),
      halfDay = count('half_day');
  return {
    'total': total,
    'present': present,
    'absent': absent,
    'late': late,
    'excused': excused,
    'half_day': halfDay,
    'unmarked': count('unmarked'),
    'attendance_rate_percent':
        total == 0 ? 0 : ((present + late + halfDay * .5) * 100 / total).round()
  };
}

_Row _qaDashboard() {
  final fees = _qaFeeSummary(_qaScopedInvoices),
      att = _qaAttendanceSummary(_qaScopedStudents);
  return {
    'kpis': {
      if (!_family) ...{
        'total_students': _qaStudents.length,
        'total_teachers': _qaTeachers.length,
        'total_classes': _qaClasses.length,
        'total_billed': fees['total_amount'],
        'fee_collection_percent': fees['collection_rate_percent']
      },
      'today_attendance_percent': att['attendance_rate_percent']
    },
    'recent_notices': _qaNotices.take(8).toList(),
    'upcoming_exams': _qaExams
        .where((e) =>
            '${e['start_date']}'.compareTo(_date(0)) >= 0 &&
            (!_family || e['is_published'] == true))
        .take(8)
        .toList()
  };
}

final _qaGradeOverrides = <String, num>{};
String _qaGradeKey(int studentId, int examId, int subjectId) =>
    '$studentId:$examId:$subjectId';
num _qaMarks(int studentId, int examId, int subjectId) =>
    _qaGradeOverrides[_qaGradeKey(studentId, examId, subjectId)] ??
    ((studentId == 1 && examId == 1 && subjectId == 1)
        ? 78
        : 79 + (studentId + examId + subjectId) % 21);
String _qaMarkLetter(num marks) => marks >= 80
    ? 'A'
    : marks >= 60
        ? 'B'
        : marks >= 35
            ? 'C'
            : 'F';

List<_Row> _qaGradeRows(_Row exam, Iterable<_Row> students) {
  final id = exam['id'] as int;
  if (_qaBoardGrades.containsKey(id)) {
    final ids = students.map((s) => s['id']).toSet();
    return _qaBoardGrades[id]!
        .where((g) => ids.contains(g['student_id']))
        .toList();
  }
  if (id >= 50000) return []; // A fresh local exam has no assessed papers yet.
  return [
    for (final s in students.where((s) => (s['id'] as int) < 1000))
      for (final sub in _qaSubjects.where((sub) =>
          sub['class_id'] == s['class_id'] && (sub['id'] as int) < 1000))
        {
          'id': id * 100000000 + (s['id'] as int) * 1000 + (sub['id'] as int),
          'student_id': s['id'],
          'student_name': s['full_name'],
          'exam_schedule_id': id * 1000 + (sub['id'] as int),
          'subject_id': sub['id'],
          'subject_name': sub['name'],
          'exam_name': exam['name'],
          'exam_date': exam['start_date'],
          'marks_obtained': _qaMarks(s['id'] as int, id, sub['id'] as int),
          'max_marks': 100,
          'passing_marks': 35,
          'grade_letter':
              _qaMarkLetter(_qaMarks(s['id'] as int, id, sub['id'] as int)),
          'remarks': 'Synthetic assessed coursework'
        }
  ];
}

_Row _qaStudentOverview(_Row s) {
  final id = s['id'] as int,
      invoices = _qaInvoices.where((v) => v['student_id'] == s['id']).toList();
  return {
    'student': s,
    'attendance': _attendanceRollup(_qaStudentAttendance(id)),
    'exams_taken': [
      for (final exam in _qaExams
          .where((e) => e['is_published'] == true && e['id'] != 4)
          .take(40))
        ..._qaGradeRows(exam, [s])
    ],
    'exams_missed': [
      if (id < 1000 && _qaSubjects.any((v) => v['class_id'] == s['class_id']))
        {
          'exam_name': _qaExams[3]['name'],
          'subject_name': _qaSubjects
              .where((v) => v['class_id'] == s['class_id'])
              .first['name'],
          'exam_date': _qaExams[3]['start_date'],
          'start_time': '09:00',
          'end_time': '10:00'
        }
    ],
    'fees': {
      ..._qaFeeSummary(invoices),
      'invoices': invoices,
      'payments': _qaPayments.where((p) => p['student_id'] == id).toList()
    },
    'leaves': _qaStudentLeaves.where((v) => v['student_id'] == id).toList(),
    'certificates':
        _qaCertificates.where((v) => v['student_id'] == id).toList(),
    'library_issues':
        _qaBookIssues.where((v) => v['student_id'] == id).toList(),
    'activity': [
      for (var i = 0; i < 12; i++)
        {
          'action': [
            'Attendance recorded',
            'Coursework submitted',
            'Academic feedback published'
          ][i % 3],
          'created_at': _qaIso(-i)
        }
    ]
  };
}

_Row _qaFacultyOverview(_Row t) {
  final uid = t['user_id'],
      slots = _qaSlots.where((v) => v['teacher_id'] == t['user_id']).toList();
  final classIds = slots.map((v) => v['class_id']).toSet(),
      restricted = _role == 'faculty' && uid != 12;
  return {
    'teacher': t,
    'assigned_classes':
        _qaClasses.where((c) => classIds.contains(c['id'])).toList(),
    'assigned_subjects':
        _qaSubjects.where((s) => s['teacher_id'] == uid).toList(),
    'timetable': slots,
    'attendance': restricted
        ? {}
        : _attendanceRollup(
            _qaStaffAttendance.where((v) => v['user_id'] == uid).toList()),
    'leaves':
        restricted ? [] : _qaLeaves.where((l) => l['user_id'] == uid).toList(),
    'payslips': restricted
        ? []
        : _qaPayslips.where((p) => p['user_id'] == uid).toList(),
    'assignments': _qaAssignments.where((a) => a['teacher_id'] == uid).toList(),
    'activity': [
      for (var i = 0; i < 12; i++)
        {
          'action': i.isEven ? 'Attendance recorded' : 'Coursework assigned',
          'created_at': _qaIso(-i - 1)
        }
    ]
  };
}

_Row _qaClassOverview(_Row c) {
  final students =
          _qaScopedStudents.where((v) => v['class_id'] == c['id']).toList(),
      slots = _qaSlots.where((v) => v['class_id'] == c['id']).map(_qaSlotWithSubjectColor).toList(),
      subjects = _qaSubjects.where((v) => v['class_id'] == c['id']).toList();
  final uids = slots.map((v) => v['teacher_id']).toSet(),
      ids = students.map((v) => v['id']).toSet(),
      logs = [
        for (final s in students) ..._qaStudentAttendance(s['id'] as int)
      ];
  final published = _qaExams.where((e) => e['is_published'] == true).toList();
  List<_Row> ranking(List<_Row> grades) {
    final ranked = <_Row>[];
    for (final student in students) {
      final papers = grades.where((g) => g['student_id'] == student['id']);
      if (papers.isEmpty) continue;
      final obtained = _qaSum(papers, 'marks_obtained'),
          max = _qaSum(papers, 'max_marks');
      ranked.add({
        'student_id': student['id'],
        'student_name': student['full_name'],
        'obtained': obtained,
        'max': max,
        'percentage': max <= 0 ? 0 : obtained * 100 / max,
        'exams_count': papers.length,
      });
    }
    ranked.sort(
        (a, b) => (b['percentage'] as num).compareTo(a['percentage'] as num));
    return ranked;
  }

  final allGrades = <_Row>[
    for (final exam in published) ..._qaGradeRows(exam, students)
  ];
  final exams = <_Row>[
    for (final exam in published)
      if (allGrades.any((g) => g['exam_name'] == exam['name']))
        (() {
          final grades = _qaGradeRows(exam, students);
          final ranked = ranking(grades);
          final bySubject = <String, List<_Row>>{};
          for (final grade in grades) {
            bySubject
                .putIfAbsent('${grade['subject_name']}', () => [])
                .add(grade);
          }
          return <String, dynamic>{
            'exam_id': exam['id'],
            'exam_name': exam['name'],
            'is_published': true,
            'subjects': [
              for (final entry in bySubject.entries)
                (() {
                  final grades = entry.value.toList()
                    ..sort((a, b) =>
                        ((b['marks_obtained'] as num) / (b['max_marks'] as num))
                            .compareTo((a['marks_obtained'] as num) /
                                (a['max_marks'] as num)));
                  return <String, dynamic>{
                    'subject_name': entry.key,
                    'max_marks': grades.first['max_marks'],
                    'exam_date': exam['start_date'],
                    'graded_count': grades.length,
                    'highest': grades.first,
                  };
                })(),
            ],
            if (ranked.isNotEmpty) 'highest_scorer': ranked.first,
          };
        })(),
  ];
  return {
    'class_info': {
      ...c,
      'academic_year': _academicYears.first['name'],
      'campus_name': 'Main Campus',
      'class_teacher':
          _qaTeachers.firstWhere((t) => t['user_id'] == c['class_teacher_id'])
    },
    'students': students,
    'teachers': _qaTeachers.where((t) => uids.contains(t['user_id'])).toList(),
    'subjects': subjects,
    'timetable': slots,
    'exams': exams,
    'overall_toppers': ranking(allGrades).take(3).toList(),
    'fees':
        _qaFeeSummary(_qaInvoices.where((v) => ids.contains(v['student_id']))),
    'attendance': {
      ..._attendanceRollup(logs),
      'recent_dates': [
        for (var i = 0; i <= 28; i++)
          if (DateTime.now().subtract(Duration(days: i)).weekday <= 5)
            {
              'date': _date(-i),
              'present': students
                  .where((s) =>
                      _qaAttendanceExists(s['id'] as int, _date(-i), 1) &&
                      _qaAttendanceStatus(s['id'] as int, _date(-i), 1) ==
                          'present')
                  .length,
              'absent': students
                  .where((s) =>
                      _qaAttendanceExists(s['id'] as int, _date(-i), 1) &&
                      _qaAttendanceStatus(s['id'] as int, _date(-i), 1) ==
                          'absent')
                  .length,
              'late': students
                  .where((s) =>
                      _qaAttendanceExists(s['id'] as int, _date(-i), 1) &&
                      _qaAttendanceStatus(s['id'] as int, _date(-i), 1) ==
                          'late')
                  .length,
              'total': students.length
            }
      ]
    }
  };
}

// Preview-only clock acknowledgement for the same synthetic user.
final _qaCurrentPunch = <int, _Row>{};
http.Response _qaPunch(String path) {
  if (_family) return _json({'detail': 'Staff access required'}, 403);
  final uid = _qaUser['id'] as int, old = _qaCurrentPunch[uid];
  final active = old != null && old['check_out_at'] == null,
      checkIn = path.endsWith('/check-in');
  if (active == checkIn)
    return _json(
        {'detail': checkIn ? 'Already checked in' : 'No active check-in'}, 409);
  final now = DateTime.now(),
      iso = DateTime.now().toIso8601String(),
      hm = iso.substring(11, 16);
  if (checkIn) {
    _qaCurrentPunch[uid] = {
      'id': 900000 + uid,
      'user_id': uid,
      'staff_name': _qaUser['full_name'],
      'staff_category': 'teaching',
      'date': iso.substring(0, 10),
      'check_in_at': iso,
      'check_in': hm,
      'check_out_at': null,
      'check_out': null,
      'status': 'present',
      'source': 'App Check-In',
      'total_hours': 0.0
    };
  } else {
    old!['check_out_at'] = iso;
    old['check_out'] = hm;
    old['source'] = 'App Check-Out';
    final start = DateTime.tryParse('${old['check_in_at']}');
    old['total_hours'] =
        start == null ? 0.0 : now.difference(start).inSeconds / 3600;
  }
  return _json(_qaCurrentPunch[uid]);
}

List<List<String>> _qaCsvRows(String value) {
  final out = <List<String>>[];
  var row = <String>[], field = StringBuffer();
  var quoted = false;
  void endField() {
    row.add(field.toString());
    field = StringBuffer();
  }

  void endRow() {
    endField();
    if (row.any((v) => v.trim().isNotEmpty)) out.add(row);
    row = [];
  }

  for (var i = 0; i < value.length; i++) {
    final ch = value[i];
    if (quoted) {
      if (ch == '"') {
        if (i + 1 < value.length && value[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(ch);
      }
    } else if (ch == '"' && field.isEmpty) {
      quoted = true;
    } else if (ch == ',') {
      endField();
    } else if (ch == '\r' || ch == '\n') {
      if (ch == '\r' && i + 1 < value.length && value[i + 1] == '\n') i++;
      endRow();
    } else {
      field.write(ch);
    }
  }
  if (quoted) throw const FormatException('Unclosed quote');
  if (row.isNotEmpty || field.isNotEmpty) endRow();
  return out;
}

bool _qaSafeEmail(String s) =>
    s.endsWith('@example.invalid') && s.contains('@');
http.Response _qaBulkStudents(_Row body) {
  if (_role != 'owner' && _role != 'platform')
    return _json({'detail': 'Owner access required'}, 403);
  try {
    final raw = body['csv_text'];
    if (raw is! String || raw.length > 2 * 1024 * 1024)
      throw const FormatException('CSV invalid');
    final csv = _qaCsvRows(raw.replaceFirst('\ufeff', ''));
    if (csv.length < 2) throw const FormatException('No student rows');
    final header = csv.first.map((v) => v.trim()).toList();
    if (!header.contains('email') ||
        !header.contains('full_name') ||
        !header.contains('password') ||
        header.toSet().length != header.length)
      throw const FormatException('Required headers missing');
    final staged = <_Row>[],
        emails = _qaStudents.map((s) => '${s['email']}'.toLowerCase()).toSet();
    var skipped = 0;
    for (final row in csv.skip(1)) {
      if (row.length != header.length)
        throw const FormatException('Inconsistent columns');
      final v = {
        for (var i = 0; i < header.length; i++) header[i]: row[i].trim()
      };
      final email = v['email'] ?? '',
          name = v['full_name'] ?? '',
          guardian = v['parent_email'] ?? '';
      final password = row[header.indexOf('password')];
      if (password.trim().isEmpty ||
          password.length < 8 ||
          password.length > 128) {
        return _json(
            {'detail': 'Supply a fictional 8–128 character password.'}, 422);
      }
      final dob = (v['dob'] ?? '').trim();
      final parsedDob = DateTime.tryParse(dob);
      final gender = (v['gender'] ?? '').trim().toLowerCase();
      final blood = (v['blood_group'] ?? '').trim().toUpperCase();
      if ((dob.isNotEmpty &&
              (parsedDob == null ||
                  parsedDob.toIso8601String().split('T').first != dob ||
                  parsedDob.isAfter(DateTime.now()))) ||
          (gender.isNotEmpty &&
              !['male', 'female', 'other'].contains(gender)) ||
          (blood.isNotEmpty &&
              !['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-']
                  .contains(blood))) {
        return _json({'detail': 'Invalid fictional demographic data.'}, 422);
      }
      if (!_qaSafeEmail(email) ||
          (guardian.isNotEmpty && !_qaSafeEmail(guardian)))
        return _json({
          'detail': 'Preview accepts fictional @example.invalid emails only.'
        }, 422);
      if (name.isEmpty || emails.contains(email.toLowerCase())) {
        skipped++;
        continue;
      }
      final clsName = (v['class_name'] ?? '').toLowerCase(),
          matching = _qaClasses
              .where((c) =>
                  _qaClassLabel(c).toLowerCase() == clsName ||
                  '${c['name']}'.toLowerCase() == clsName)
              .toList(),
          cls = matching.length == 1 ? matching.single : null;
      if (cls == null) {
        skipped++;
        continue;
      }
      final id = 1000 + _qaStudents.length + staged.length;
      staged.add(_qaMakeStudent(id, cls, {
        'dob': dob.isEmpty ? null : dob,
        'gender': gender.isEmpty ? 'other' : gender,
        'blood_group': blood.isEmpty ? null : blood,
        'address': (v['address'] ?? '').isEmpty ? null : v['address'],
        'phone': null,
        'parent_name': null,
        'parent_email': null,
        'parent_phone': null,
        'admission_date': _date(0),
        for (final k in [
          'full_name',
          'email',
          'roll_number',
          'phone',
          'parent_name',
          'parent_email',
          'parent_phone'
        ])
          if ((v[k] ?? '').isNotEmpty) k: v[k]
      }));
      emails.add(email.toLowerCase());
    }
    _qaStudents.addAll(staged);
    return _json(
        {'imported': staged.length, 'skipped': skipped, 'preview': true});
  } catch (_) {
    return _json({'detail': 'Invalid sample CSV data.'}, 422);
  }
}

String? _qaFacultyProfileError(_Row body) {
  if (body['full_name'] != null &&
      ('${body['full_name']}'.trim().isEmpty || '${body['full_name']}'.trim().length > 255))
    return 'Enter a valid faculty name';
  if (body['department_id'] != null &&
      !_departments.any((r) => r['id'] == body['department_id']))
    return 'Department not found';
  if (body['shift_id'] != null &&
      !_shifts.any((r) => r['id'] == body['shift_id']))
    return 'Shift not found';
  if (body['employment_type'] != null &&
      !['permanent','visiting_lecturer','adjunct','tutor'].contains(body['employment_type']))
    return 'Invalid employment type';
  final hours = body['max_weekly_hours'], rate = body['hourly_rate'];
  if (hours != null && (hours is! num || !hours.isFinite || hours <= 0 || hours > 168))
    return 'Enter hours greater than 0 and at most 168';
  if (rate != null && (rate is! num || !rate.isFinite || rate < 0))
    return 'Enter a non-negative hourly rate';
  return null;
}

void _qaApplyFacultyProfile(_Row teacher, _Row body) {
  for (final field in [
    'full_name','phone','employee_code','qualification','specialization','designation',
    'employment_type','max_weekly_hours','hourly_rate',
  ]) {
    if (body[field] != null) teacher[field] = body[field];
  }
  if (body['department_id'] != null) {
    teacher['department_id'] = body['department_id'];
    teacher['department_name'] = _departments
        .firstWhere((r) => r['id'] == body['department_id'])['name'];
  }
  if (body['shift_id'] != null) {
    teacher['shift_id'] = body['shift_id'];
    teacher['shift_name'] = _shifts
        .firstWhere((r) => r['id'] == body['shift_id'])['name'];
  }
}

http.Response _qaCreateFaculty(_Row body) {
  if (_role != 'owner' && _role != 'platform')
    return _json({'detail': 'Owner access required'}, 403);
  final name = '${body['full_name'] ?? ''}'.trim(),
      email = '${body['email'] ?? ''}'.trim().toLowerCase(),
      pwd = '${body['password'] ?? ''}';
  if (name.isEmpty || !_qaSafeEmail(email) || pwd.length < 8 || pwd.length > 128)
    return _json({'detail': 'Use a sample email and valid field values.'}, 422);
  final profileError = _qaFacultyProfileError(body);
  if (profileError != null) return _json({'detail':profileError},422);
  if (_qaTeachers.any((v) => v['email'] == email))
    return _json({'detail': 'Sample email already exists'}, 409);
  final id = 1000 + _qaTeachers.length, uid = 30000 + id;
  final t = <String, dynamic>{
    'id': id,
    'user_id': uid,
    'full_name': name,
    'email': email,
    for (final k in [
      'phone',
      'employee_code',
      'qualification',
      'designation',
      'specialization'
    ])
      if (body[k] != null) k: body[k],
    'status': 'active',
    'is_active': true,
    'staff_category': 'teaching',
    'shift_id': null,
    'shift_name': null,
    'department_id': null,
    'department_name': null,
    'employment_type': 'permanent',
    'joining_date': _date(0),
    'max_weekly_hours': 24.0,
    'hourly_rate': 0.0
  };
  _qaApplyFacultyProfile(t, body);
  t['full_name'] = name;
  final staff = _qaStaff; // Seed before appending the imported row.
  _qaTeachers.add(t);
  staff.add({
    'id': uid,
    'user_id': uid,
    'full_name': name,
    'staff_category': 'teaching',
    'designation': t['designation'],
    'shift_id': t['shift_id']
  });
  return _json(t, 201);
}

http.Response _qaUpdateFaculty(int id, _Row body) {
  if (_role != 'owner' && _role != 'platform')
    return _json({'detail':'Owner access required'},403);
  final teacher = _qaTeachers.where((r)=>r['id']==id).firstOrNull;
  if (teacher==null) return _json({'detail':'Faculty record not found'},404);
  final profileError=_qaFacultyProfileError(body);
  if (profileError!=null) return _json({'detail':profileError},422);
  _qaCapture(_qaTeachers);
  _qaCapture(_qaStaff);
  _qaApplyFacultyProfile(teacher, body);
  if(body['full_name']!=null) teacher['full_name']='${body['full_name']}'.trim();
  final staff=_qaStaff.where((r)=>r['user_id']==teacher['user_id']).firstOrNull;
  if(staff!=null) {
    staff['full_name']=teacher['full_name'];
    staff['designation']=teacher['designation'];
    staff['shift_id']=teacher['shift_id'];
  }
  return _json(teacher);
}

Future<http.Response> _stressRequest(http.Request req) async {
  final path = req.url.path.replaceFirst(RegExp(r'^/api'), ''),
      q = req.url.queryParameters;
  final facultyUpdate=RegExp(r'^/teachers/(\d+)$').firstMatch(path);
  if(req.method=='PUT' && facultyUpdate!=null) {
    try {
      final data=jsonDecode(req.body);
      if(data is! Map<String,dynamic>) return _json({'detail':'Invalid body'},422);
      return _qaUpdateFaculty(int.parse(facultyUpdate.group(1)!),data);
    } catch (_) {
      return _json({'detail':'Invalid sample body'},422);
    }
  }
  if (req.method == 'POST' && path == '/auth/login') {
    if (!_validPreviewLogin(req)) return _invalidPreviewLogin();
    return _json({
      'access_token': 'visual-preview-only',
      'user': _qaUser,
      'organization': _org,
      'campuses': [_qaCampuses.first]
    });
  }
  if (req.method == 'POST' &&
      (path == '/staff-attendance/check-in' ||
          path == '/staff-attendance/check-out')) {
    await _qaRestorePunch();
    return _qaPunch(path);
  }
  if (req.method == 'POST' &&
      (path == '/students/bulk-import' || path == '/teachers')) {
    try {
      final data = jsonDecode(req.body);
      if (data is! Map<String, dynamic>)
        return _json({'detail': 'Invalid body'}, 422);
      return path == '/teachers'
          ? _qaCreateFaculty(data)
          : _qaBulkStudents(data);
    } catch (_) {
      return _json({'detail': 'Invalid sample body'}, 422);
    }
  }
  final extra = _qaExtraRequest(req, path);
  if (extra != null) return extra;
  if (req.method != 'GET')
    return _json({
      'detail':
          'This action is not simulated in the private preview. No real changes were made.'
    }, 403);
  final query = (q['search'] ?? '').trim().toLowerCase(),
      classId = q['class_id'];
  bool search(_Row row, [List<String>? keys]) =>
      query.isEmpty ||
      (keys == null ? row.values : keys.map((k) => row[k]))
          .any((v) => v.toString().toLowerCase().contains(query));
  final scopedClassIds = _qaScopedClassIds;
  List<_Row> filterClass(Iterable<_Row> rows) => rows
      .where((v) =>
          (classId == null || '${v['class_id']}' == classId) &&
          (scopedClassIds.contains(v['class_id']) ||
              (!_family && v['class_id'] == null)))
      .toList();
  List<_Row> filterStaff(Iterable<_Row> rows) => _family
      ? []
      : rows.where((v) => _role != 'faculty' || v['user_id'] == 12).toList();
  switch (path) {
    case '/auth/me':
      return _json({..._qaUser, 'organization': _org});
    case '/auth/tenant-context':
      return _json({'scoped': false});
    case '/dashboard/overview':
      return _json(_qaDashboard());
    case '/campuses':
      return _json([_qaCampuses.first]);
    case '/classes':
      return _json(_qaClasses
          .where((c) => scopedClassIds.contains(c['id']) && search(c))
          .toList());
    case '/students':
      return _json(filterClass(_qaScopedStudents)
          .where((s) => s['status'] != 'archived')
          .where((s) => search(
              s, ['full_name', 'roll_number', 'admission_number', 'email']))
          .toList());
    case '/teachers':
      return _family
          ? _json({'detail': 'Not available to this account'}, 403)
          : _json(_qaTeachers
              .where((s) => search(
                  s, ['full_name', 'employee_code', 'email', 'designation']))
              .toList());
    case '/departments':
      return _json(_family ? [] : _departments);
    case '/shifts':
      return _json(_shifts);
    case '/academic-years':
      return _json(_academicYears);
    case '/classes/rooms':
      return _json(_family ? [] : _qaRooms.where(search).toList());
    case '/subjects':
      return _json(filterClass(_qaSubjects));
    case '/assignments':
      return _json(filterClass(_qaAssignments).where(search).toList());
    case '/exams':
      return _json(_qaExams
          .where((e) => (!_family || e['is_published'] == true) && search(e))
          .toList());
    case '/timetable':
      return _json(filterClass(_qaSlots)
          .where((s) =>
              q['shift_id'] == null || q['shift_id'] == '${s['shift_id']}')
          .map(_qaSlotWithSubjectColor).toList());
    case '/timetable/workload':
      return _json(_family
          ? []
          : [
              for (final t in _qaTeachers)
                {
                  'teacher_id': t['user_id'],
                  'user_id': t['user_id'],
                  'teacher_name': t['full_name'],
                  'full_name': t['full_name'],
                  'lectures_per_week': _qaSlots
                      .where((v) => v['teacher_id'] == t['user_id'])
                      .length,
                  'department': t['department_name'],
                  'weekly_hours_scheduled': _qaSlots
                          .where((v) => v['teacher_id'] == t['user_id'])
                          .length *
                      .75,
                  'max_weekly_hours': 24.0
                }
            ]);
    case '/staff-attendance/directory':
      return _json(_family ? [] : _qaStaff);
    case '/staff-attendance':
      await _qaRestorePunch();
      return _json(
          filterStaff([..._qaCurrentPunch.values, ..._qaStaffAttendance])
              .where((v) =>
                  (q['date'] == null || q['date'] == '${v['date']}') &&
                  (q['user_id'] == null || q['user_id'] == '${v['user_id']}'))
              .toList());
    case '/payroll/structures':
      return _json(_family || _role == 'faculty' ? [] : _qaSalaryStructures);
    case '/payroll/payslips':
      return _json(_family || _role == 'faculty'
          ? []
          : _qaPayslips
              .where((v) =>
                  (q['month'] == null || v['month'] == q['month']) &&
                  (q['user_id'] == null || '${v['user_id']}' == q['user_id']))
              .toList());
    case '/leaves/requests':
      return _json(_family
          ? _qaStudentLeaves
              .where((v) => _qaScopedStudentIds.contains(v['student_id']))
              .toList()
          : filterStaff(
              [..._qaLeaves, if (_role != 'faculty') ..._qaStudentLeaves]));
    case '/leaves/policies':
      return _json(_family
          ? []
          : [
              for (final (i, n) in [
                'casual',
                'sick',
                'annual',
                'maternity',
                'unpaid'
              ].indexed)
                {
                  'id': i + 1,
                  'name': 'Sample $n leave',
                  'code': ['CL', 'SL', 'AL', 'ML', 'UL'][i],
                  'leave_type': n,
                  'annual_days': i == 4 ? 0 : 12,
                  'is_paid': i != 4
                }
            ]);
    case '/leaves/balances':
      return _json(_family
          ? {}
          : {
              'casual': {'total': 12, 'used': 2, 'remaining': 10},
              'sick': {'total': 12, 'used': 1, 'remaining': 11}
            });
    case '/attendance/class':
      return _json([
        for (final s in filterClass(_qaScopedStudents))
          if (_qaAttendanceExists(
              s['id'] as int,
              q['att_date'] ?? q['date'] ?? _date(0),
              int.tryParse(q['period'] ?? '1') ?? 1))
            {
              'id': s['id'],
              'student_id': s['id'],
              'student_name': s['full_name'],
              'class_id': s['class_id'],
              'date': q['att_date'] ?? q['date'] ?? _date(0),
              'att_date': q['att_date'] ?? q['date'] ?? _date(0),
              'status': _qaAttendanceStatus(
                  s['id'] as int,
                  q['att_date'] ?? q['date'] ?? _date(0),
                  int.tryParse(q['period'] ?? '1') ?? 1),
              'period_number': int.tryParse(q['period'] ?? '1') ?? 1
            }
      ]);
    case '/attendance/summary':
      return _json(_qaAttendanceSummary(_qaScopedStudents));
    case '/fees/invoices':
      return _json(_qaScopedInvoices);
    case '/fees/payments':
      return _json(_qaPayments
          .where((v) => _qaScopedStudentIds.contains(v['student_id']))
          .toList());
    case '/fees/structures':
      return _json(_family ? [] : _qaFeeStructures);
    case '/fees/categories':
      return _json(_qaFeeCategories);
    case '/fees/summary':
      return _json(_qaFeeSummary(_qaScopedInvoices));
    case '/payments/status':
      return _json(
          {'enabled': false, 'keys_configured': false, 'mode': 'preview'});
    case '/library/books':
      return _json(_qaBooks.where(search).toList());
    case '/library/issues':
      return _json(_qaBookIssues
          .where(
              (i) => !_family || _qaScopedStudentIds.contains(i['student_id']))
          .where((i) =>
              q['status'] == null ||
              q['status'] == 'all' ||
              i['status'] == q['status'])
          .toList());
    case '/notices':
      return _json(_qaNotices.where(search).toList());
    case '/events':
      return _json(_qaEvents
          .where((v) =>
              (q['month'] == null ||
                  '${v['start_date']}'.startsWith(q['month']!)) &&
              search(v))
          .toList());
    case '/events/invitations':
      return _json(_family ? [] : _qaInvitations.where(search).toList());
    case '/chat/messages':
      return _json(_qaMessages);
    case '/platform/organizations':
      return _role != 'platform'
          ? _json({'detail': 'Tenant-scoped account'}, 403)
          : _json({
              'items': _qaOrganizations.where(search).toList(),
              'total': _qaOrganizations.where(search).length
            });
    case '/promotions':
      return _json(_family ? [] : _qaPromotions);
    case '/promotions/summary':
      return _json(_family
          ? {}
          : {
              'total_promotions': _qaPromotions.length,
              'by_type': {
                'class_promotion': _qaPromotions.length,
                'single_promotion': 0,
                'transfer': 0,
                'rollover': 0
              }
            });
    case '/certificates':
      return _json(_qaCertificates
          .where((v) => _qaScopedStudentIds.contains(v['student_id']))
          .toList());
    case '/admissions/requirements':
      return _json(_family ? [] : _qaDocRequirements);
    case '/admissions/missing':
      return _json(_family
          ? []
          : [
              for (final s in filterClass(_qaStudents))
                {
                  'student_id': s['id'],
                  'student_name': s['full_name'],
                  'roll_number': s['roll_number'],
                  'missing': _qaDocuments(s['id'] as int)
                      .where((d) => d['status'] != 'verified')
                      .map((d) => d['name'])
                      .toList()
                }
            ]);
    case '/reports/attendance':
      return _json(_qaAttendanceSummary(_qaScopedStudents));
    case '/reports/fees':
      return _json(_qaFeeSummary(_qaScopedInvoices));
    case '/reports/academics':
      return _json({
        'overall_pass_rate_percent': 100,
        'total_assessments': _qaExams.length
      });
    case '/reports/payroll':
      return _json(_family || _role == 'faculty'
          ? {}
          : {
              'total_net': _qaSum(
                  _qaPayslips.where((p) => p['month'] == _monthAgo(0)),
                  'net_salary')
            });
    case '/communications/logs':
      return _json(_family ? [] : _qaCommunicationLogs);
    case '/communications/campaigns':
      return _json(_family ? [] : _qaCampaigns);
    case '/communications/opt-out':
      return _json(_family ? [] : _qaOptOuts);
    case '/communications/categories':
      return _json({
        'categories': {
          'general': {'label': 'General'},
          'attendance': {'label': 'Attendance'},
          'fees': {'label': 'Fee reminders'}
        },
        'presets': [
          {
            'key': 'sample',
            'label': 'Sample attendance notice',
            'category': 'attendance',
            'subject': 'Sample notice',
            'text': 'Review the sample attendance record.'
          }
        ]
      });
    case '/users/roles':
      return _json([
        for (final (i, name)
            in ['Owner', 'Teacher', 'Staff', 'Student', 'Parent'].indexed)
          {
            'id': i + 1,
            'name': name,
            'description': 'Sample $name role',
            'permissions': i == 0
                ? [
                    ..._facultyPermissions,
                    'settings.manage',
                    'teachers.manage',
                    'students.manage'
                  ]
                : _familyPermissions
          }
      ]);
    case '/users/permissions/catalog':
      return _json({
        'groups': [
          for (final module in [
            'students',
            'teachers',
            'classes',
            'attendance',
            'assignments',
            'exams',
            'fees',
            'library',
            'events',
            'communications',
            'settings'
          ])
            {
              'module': module,
              'label': module,
              'permissions': [
                for (final key in ['view', 'manage'])
                  {'key': '$module.$key', 'label': '$key $module'}
              ]
            }
        ]
      });
    case '/plans':
      return _json([
        for (final (i, name) in ['Starter', 'Academy', 'Campus'].indexed)
          {
            'id': i + 1,
            'name': name,
            'currency': 'INR',
            'monthly_price': (i + 1) * 1000,
            'description': 'Sample $name plan',
            'is_current': i == 1
          }
      ]);
    case '/institution-settings':
      return _json(_qaInstitutionSettings());
    case '/notification-matrix':
      return _json(_qaNotificationMatrix());
    case '/notification-policy':
      return _json({
        'channels': ['email', 'sms', 'whatsapp'],
        'roles': ['parent', 'teacher', 'admin'],
        'severities': ['info', 'warning', 'critical'],
        'events': {
          for (final key in [
            'attendance',
            'assignment',
            'exam',
            'fees',
            'notice',
            'events'
          ])
            key: {
              'label': 'Sample $key notice',
              'roles': ['parent', 'teacher'],
              'channels': ['email'],
              'severity': 'info',
              'enabled': true
            }
        }
      });
    case '/organization/dns':
      return _json({
        'custom_domain': 'sample.example.invalid',
        'dns_verified': false,
        'is_verified': false
      });
    case '/auth/find-school':
      return _json(
          {'institutions': _qaOrganizations.where(search).take(20).toList()});
    case '/auth/check-subdomain':
      return _json({'available': false, 'reason': 'Design preview only'});
  }
  final parts = path.split('/');
  if (parts.length == 4 && parts.last == 'overview') {
    final id = int.tryParse(parts[2]);
    switch (parts[1]) {
      case 'students':
        final s = _qaScopedStudents.where((v) => v['id'] == id).firstOrNull;
        return s == null
            ? _json({'detail': 'Student not found'}, 404)
            : _json(_qaStudentOverview(s));
      case 'teachers':
        if (_family) return _json({'detail': 'Not available'}, 403);
        final t = _qaTeachers.where((v) => v['id'] == id).firstOrNull;
        return t == null
            ? _json({'detail': 'Teacher not found'}, 404)
            : _json(_qaFacultyOverview(t));
      case 'classes':
        if (_family || _role == 'faculty')
          return _json({'detail': 'Restricted sample class'}, 403);
        final c = _qaClasses.where((v) => v['id'] == id).firstOrNull;
        return c == null
            ? _json({'detail': 'Class not found'}, 404)
            : _json(_qaClassOverview(c));
    }
  }
  if (parts.length == 5 &&
      parts[1] == 'attendance' &&
      parts[2] == 'student' &&
      parts.last == 'history') {
    final id = int.tryParse(parts[3]);
    if (id == null || !_qaScopedStudentIds.contains(id))
      return _json({'detail': 'Not linked'}, 403);
    return _json({
      'student_id': id,
      'records': _qaStudentAttendance(id)
          .where((v) =>
              (q['start_date'] == null ||
                  '${v['date']}'.compareTo(q['start_date']!) >= 0) &&
              (q['end_date'] == null ||
                  '${v['date']}'.compareTo(q['end_date']!) <= 0))
          .toList()
    });
  }
  if (parts.length == 4 &&
      parts[1] == 'admissions' &&
      parts[2] == 'documents') {
    final id = int.tryParse(parts.last);
    if (id == null || !_qaScopedStudentIds.contains(id))
      return _json({'detail': 'Not linked'}, 403);
    final docs = _qaDocuments(id);
    return _json({
      'documents': docs,
      'pending': docs.where((d) => d['status'] != 'verified').length
    });
  }
  if (parts.length == 4 && parts[1] == 'certificates' && parts[2] == 'verify') {
    final c = _qaCertificates
        .where((v) => v['verification_code'] == parts.last)
        .firstOrNull;
    return c == null
        ? _json({'valid': false, 'status': 'not_found'})
        : _json({'valid': true, ...c});
  }
  if (parts.length == 4 &&
      parts[1] == 'assignments' &&
      parts.last == 'submissions') {
    final a = _qaAssignments
        .where((v) =>
            '${v['id']}' == parts[2] && scopedClassIds.contains(v['class_id']))
        .firstOrNull;
    if (a == null) return _json({'detail': 'Assignment not found'}, 404);
    return _json([
      for (final (i, s) in _qaScopedStudents
          .where((v) => v['class_id'] == a['class_id'])
          .take(3)
          .indexed)
        {
          'id': (a['id'] as int) * 1000 + i,
          'student_id': s['id'],
          'student_name': s['full_name'],
          'status': 'graded',
          'submitted_at': a['due_date'],
          'marks_obtained': 17 + i % 3,
          'feedback': 'Sample coursework review'
        }
    ]);
  }
  if (parts.length == 4 && parts[1] == 'exams') {
    final exam = _qaExams.where((v) => '${v['id']}' == parts[2]).firstOrNull;
    if (exam == null || (_family && exam['is_published'] != true))
      return _json({'detail': 'Exam unavailable'}, 404);
    final id = exam['id'] as int;
    if (parts.last == 'schedules')
      return _json([
        for (final sub in filterClass(_qaSubjects)
            .where((sub) => id < 50000 && (sub['id'] as int) < 1000))
          {
            'id': id * 1000 + (sub['id'] as int),
            'class_id': sub['class_id'],
            'subject_id': sub['id'],
            'subject_name': sub['name'],
            'exam_date': exam['start_date'],
            'start_time': '09:00',
            'end_time': '10:00',
            'max_marks': 100,
            'passing_marks': 35
          }
      ]);
    final students = filterClass(_qaScopedStudents)
        .where(
            (v) => q['student_id'] == null || '${v['id']}' == q['student_id'])
        .toList();
    if (parts.last == 'grades') return _json(_qaGradeRows(exam, students));
    if (parts.last == 'results') {
      final totals = <dynamic, num>{};
      final maxScores = <dynamic, num>{};
      if (exam['is_published'] == true) {
        for (final grade in _qaGradeRows(exam, students)) {
          totals.update(
              grade['student_id'], (v) => v + (grade['marks_obtained'] as num),
              ifAbsent: () => grade['marks_obtained'] as num);
          maxScores.update(
              grade['student_id'], (v) => v + (grade['max_marks'] as num),
              ifAbsent: () => grade['max_marks'] as num);
        }
      }
      final ranked = students.where((s) => totals.containsKey(s['id'])).toList()
        ..sort((a, b) => totals[b['id']]!.compareTo(totals[a['id']]!));
      return _json({
        'is_published': exam['is_published'],
        'results': [
          for (final (index, s) in ranked.indexed)
            {
              'rank': index + 1,
              'student_id': s['id'],
              'student_name': s['full_name'],
              'total_obtained': totals[s['id']],
              'total_max': maxScores[s['id']],
              'percentage':
                  (totals[s['id']]! * 100 / maxScores[s['id']]!).round(),
              'overall_grade':
                  _qaMarkLetter(totals[s['id']]! * 100 / maxScores[s['id']]!),
              'result': _qaGradeRows(exam, [s]).every((g) =>
                      (g['marks_obtained'] as num) >=
                      (g['passing_marks'] as num))
                  ? 'PASS'
                  : 'FAIL'
            }
        ]
      });
    }
  }
  return _json(
      {'detail': 'This endpoint is not available in isolated QA preview.'},
      404);
}

// Local-only workflow ledgers normally start empty in HierarchyProvider.
// Provide separate immutable fixture rows to exercise the existing UI without
// pre-writing shared preferences, touching a backend, or altering real state.
class _StressHierarchyProvider extends HierarchyProvider {
  final _sports = <_Row>[
    for (var i = 0; i < 120; i++)
      {
        'id': 100000 + i,
        'student_name': _qaStudents[i]['full_name'],
        'sport': ['Athletics', 'Cricket', 'Badminton'][i % 3],
        'role': i % 7 == 0 ? 'Captain' : 'Member'
      }
  ];
  final _matches = <_Row>[
    for (var i = 0; i < 120; i++)
      {
        'id': 110000 + i,
        'title': 'Sample Sports Match $i',
        'date_label': _date(i % 20 + 1),
        'venue': 'Sample Sports Ground'
      }
  ];
  final _pe = <_Row>[
    for (var i = 0; i < 120; i++)
      {
        'id': 120000 + i,
        'activity': 'Sample movement practice $i',
        'schedule': _date(i % 20 + 1),
        'coach': _qaTeachers[i]['full_name']
      }
  ];
  final _clubs = <_Row>[
    for (var i = 0; i < 120; i++)
      {
        'id': 130000 + i,
        'student_name': _qaStudents[i]['full_name'],
        'club': ['Science club', 'Reading club', 'Arts club'][i % 3],
        'achievement': 'Sample project completion'
      }
  ];
  final _events = <_Row>[
    for (var i = 0; i < 120; i++)
      {
        'id': 140000 + i,
        'title': 'Sample Club Event $i',
        'club': ['Science club', 'Reading club', 'Arts club'][i % 3],
        'date_label': _date(i % 20 + 1),
        'registered': true
      }
  ];
  final _duties = <_Row>[
    for (var i = 0; i < 120; i++)
      {
        'id': 150000 + i,
        'faculty_name': _qaTeachers[i]['full_name'],
        'duty_title': 'Sample corridor supervision',
        'schedule_label': '${_date(i % 20)} · Morning'
      }
  ];
  final _claims = <_Row>[
    for (var i = 0; i < 120; i++)
      {
        'id': 160000 + i,
        'staff_name': _qaTeachers[i]['full_name'],
        'category': 'Travel',
        'amount': 500.0 + i * 10,
        'note': 'Synthetic staff expense',
        'status': ['submitted', 'approved', 'rejected'][i % 3]
      }
  ];
  final _appraisals = <_Row>[
    for (var i = 0; i < 120; i++)
      {
        'id': 170000 + i,
        'faculty_name': _qaTeachers[i]['full_name'],
        'pedagogy': 4.0,
        'punctuality': 4.5,
        'collaboration': 4.0,
        'score': 4.2,
        'note': 'Sample peer review'
      }
  ];
  final _surveys = <_Row>[
    for (var i = 0; i < 120; i++)
      {
        'id': 180000 + i,
        'role': ['parent', 'student', 'teacher'][i % 3],
        'rating': 4,
        'comment': 'Synthetic school feedback',
        'created_at': _qaIso(-i ~/ 5)
      }
  ];
  final _subs = <_Row>[
    for (var i = 0; i < 120; i++)
      {
        'id': 190000 + i,
        'absent_teacher': _qaTeachers[i]['full_name'],
        'substitute_teacher': _qaTeachers[i + 1]['full_name'],
        'class_name': _qaClassLabel(_qaClasses[i]),
        'subject_name': _qaSubjects[i * 3]['name'],
        'day': 'Monday',
        'time': '09:00–09:45',
        'channel': 'sample',
        'created_at': _qaIso(-i ~/ 5)
      }
  ];
  late final _progress = <String, double>{
    for (final s in _qaSubjects) '${s['id']}': .65
  };
  late final _objectives = <String, String>{
    for (final s in _qaSubjects)
      '${s['id']}': 'Sample measurable learning objective.'
  };
  late final _resources = <String, List<String>>{
    for (final s in _qaSubjects)
      '${s['id']}': ['Sample worksheet', 'Sample practice reading']
  };
  @override
  List<_Row> get sportsRosters =>
      [...super.sportsRosters, if (!_family) ..._sports];
  @override
  List<_Row> get sportsMatches =>
      [...super.sportsMatches, if (!_family) ..._matches];
  @override
  List<_Row> get peSessions => [...super.peSessions, if (!_family) ..._pe];
  @override
  List<_Row> get clubEnrollments =>
      [...super.clubEnrollments, if (!_family) ..._clubs];
  @override
  List<_Row> get clubEvents => [...super.clubEvents, if (!_family) ..._events];
  @override
  List<_Row> get dutyAllocations =>
      [...super.dutyAllocations, if (!_family) ..._duties];
  @override
  List<_Row> get reimbursements =>
      [...super.reimbursements, if (!_family) ..._claims];
  @override
  List<_Row> get appraisals =>
      [...super.appraisals, if (!_family) ..._appraisals];
  @override
  List<_Row> get feedbackSurveys =>
      [...super.feedbackSurveys, if (!_family) ..._surveys];
  @override
  List<_Row> get substitutionLogs =>
      [...super.substitutionLogs, if (!_family) ..._subs];
  @override
  Map<String, double> get syllabusProgress =>
      {if (!_family) ..._progress, ...super.syllabusProgress};
  @override
  Map<String, String> get lessonObjectives =>
      {if (!_family) ..._objectives, ...super.lessonObjectives};
  @override
  Map<String, List<String>> get subjectResources =>
      {if (!_family) ..._resources, ...super.subjectResources};
  @override
  Future<void> updateReimbursementStatus(int id, String status) async {
    final match = _claims.where((v) => v['id'] == id).firstOrNull;
    if (match == null) {
      await super.updateReimbursementStatus(id, status);
    } else {
      match['status'] = status;
      notifyListeners();
    }
  }
}

Future<void> _qaRestorePunch() async {
  if (_family) return;
  final uid = _qaUser['id'] as int;
  if (_qaCurrentPunch.containsKey(uid)) return;
  try {
    final prefs = await SharedPreferences.getInstance();
    // Read the same acknowledged clock preference owned by this fictional
    // organization/user/campus only. No writes or production network here.
    final raw = prefs.getString('eduflow_clock_v1_1_${uid}_1');
    if (raw == null || !raw.startsWith('in|')) return;
    final stamp = raw.substring(3), time = DateTime.tryParse(stamp);
    if (time == null) return;
    final iso = time.toLocal().toIso8601String();
    _qaCurrentPunch[uid] = {
      'id': 900000 + uid,
      'user_id': uid,
      'staff_name': _qaUser['full_name'],
      'staff_category': 'teaching',
      'date': iso.substring(0, 10),
      'check_in_at': iso,
      'check_in': iso.substring(11, 16),
      'check_out_at': null,
      'check_out': null,
      'status': 'present',
      'source': 'App Check-In',
      'total_hours': 0.0
    };
  } catch (_) {}
}

// R22 module data, isolated to the synthetic preview client.
_Row _qaStudentRef(int id) {
  final s = _qaStudents.firstWhere((s) => s['id'] == id);
  return {
    'student_id': id,
    'full_name': s['full_name'],
    'student_name': s['full_name'],
    'class_name': s['class_name']
  };
}

final _qaPeriods = <_Row>[
  {'seq': 1, 'label': 'Morning assembly', 'start': '08:30', 'end': '08:45'},
  {'seq': 2, 'label': 'Period 1', 'start': '08:45', 'end': '09:30'},
  for (var period = 2; period <= 5; period++)
    {
      'seq': period + 1,
      'label': 'Period $period',
      'start': _qaPeriodTime(period),
      'end': _qaPeriodTime(period, end: true)
    },
];
final _qaModuleSeeds = <String, List<_Row>>{
  '/fees/concessions': [
    {
      'id': 1,
      ..._qaStudentRef(1),
      'kind': 'percent',
      'value': 10,
      'reason': 'Sample merit scholarship',
      'status': 'approved',
      'applied_amount': 0
    },
    {
      'id': 2,
      ..._qaStudentRef(2),
      'kind': 'amount',
      'value': 500,
      'reason': 'Sample sibling concession',
      'status': 'approved',
      'applied_amount': 0
    },
  ],
  '/substitutions': [
    if (_qaCoverSlots(_qaStaff[1]['id'], _date(0)).isNotEmpty)
      {
        'id': 1,
        'cover_date': _date(0),
        'absent_teacher_id': _qaStaff[1]['id'],
        'substitute_teacher_id': _qaStaff[2]['id'],
        'absent_teacher_name': _qaStaff[1]['full_name'],
        'substitute_teacher_name': _qaStaff[2]['full_name'],
        ..._qaCoverSlotFields(_qaCoverSlots(_qaStaff[1]['id'], _date(0)).last),
        'notified': true
      },
  ],
  '/bells/schedules': [
    {
      'id': 1,
      'name': 'Regular school day',
      'is_default': true,
      'periods': _qaPeriods
    },
    {
      'id': 2,
      'name': 'Short Friday',
      'is_default': false,
      'periods': _qaPeriods.take(2).toList()
    },
  ],
  '/bells/rotations': [
    {
      'id': 1,
      'name': 'Alternating timetable',
      'weeks': ['A', 'B'],
      'starts_on': _date(-30),
      'is_default': true
    },
  ],
  '/achievements/awards': [
    for (var i = 1; i <= 6; i++)
      {
        'id': i,
        ..._qaStudentRef(i),
        'title': ['Science fair', 'Reading award', 'School athletics'][i % 3],
        'category': 'academic',
        'level': 'school',
        'awarded_on': _date(-i)
      },
  ],
  '/achievements/matches': [
    {
      'id': 1,
      'sport': 'Badminton',
      'team': 'Northfield Blue',
      'opponent': 'Sample Green',
      'venue': 'Sample gym',
      'played_on': _date(-3),
      'result': 'win',
      'score_for': 21,
      'score_against': 17,
      'squad': [1, 2],
      'squad_students': [
        for (final i in [1, 2]) _qaStudentRef(i)
      ]
    },
  ],
  '/campus/incidents': [
    for (var i = 1; i <= 4; i++)
      {
        'id': i,
        ..._qaStudentRef(i),
        'category': 'behaviour',
        'severity': 'low',
        'description': 'Sample corridor follow-up',
        'action_taken': 'Staff follow-up scheduled',
        'incident_date': _date(-i),
        'status': i.isEven ? 'open' : 'resolved'
      },
  ],
  '/campus/ptm/slots': [
    for (var i = 1; i <= 5; i++)
      {
        'id': i,
        ..._qaStudentRef(i),
        'teacher_id': _qaTeachers[i]['user_id'],
        'teacher_name': _qaTeachers[i]['full_name'],
        'meeting_date': _date(i),
        'start_time': '09:00',
        'end_time': '09:20',
        'status': 'scheduled',
        'notes': 'Sample family meeting'
      },
  ],
  '/campus/surveys': [
    {
      'id': 1,
      'title': 'Sample term feedback',
      'audience': 'parent',
      'question_count': 2,
      'response_count': 12,
      'is_open': true,
      'questions': ['How was communication?', 'How was the school experience?']
    },
  ],
  '/api-keys': [
    {
      'id': 1,
      'name': 'Sample accounts integration',
      'prefix': 'SAMPLE',
      'revoked': false,
      'created_at': _qaIso(-14),
      'last_used_at': _qaIso(-1)
    },
  ],
  '/webhooks': [
    {
      'id': 1,
      'url': 'https://example.invalid/events',
      'events': ['fees.payment_recorded']
    },
  ],
  '/push/devices': [
    {
      'id': 1,
      'platform': 'android',
      'token': 'fictional-preview-token',
      'token_tail': 'SAMPLE',
      'last_seen_at': _qaIso(-1)
    },
  ],
  '/transport/routes': [
    {
      'id': 1,
      'name': 'Northfield Loop',
      'code': 'BUS-01',
      'start_point': 'Sample North Gate',
      'end_point': 'Main Campus',
      'monthly_fee': 900,
      'is_active': true
    },
    {
      'id': 2,
      'name': 'West Garden Loop',
      'code': 'BUS-02',
      'start_point': 'Sample West Garden',
      'end_point': 'Main Campus',
      'monthly_fee': 1100,
      'is_active': true
    },
  ],
  '/transport/vehicles': [
    for (var i = 1; i <= 2; i++)
      {
        'id': i,
        'route_id': i,
        'registration': 'QA-BUS-00$i',
        'capacity': 32,
        'driver_name': _qaName('Driver', i),
        'driver_phone': _qaPhone(i),
        'is_active': true
      },
  ],
  '/transport/routes/1/stops': [
    {
      'id': 1,
      'name': 'Sample North Gate',
      'sequence': 1,
      'pickup_time': '07:30',
      'drop_time': '15:30'
    },
    {
      'id': 2,
      'name': 'Sample Park',
      'sequence': 2,
      'pickup_time': '07:45',
      'drop_time': '15:15'
    },
  ],
  '/transport/routes/2/stops': [
    {
      'id': 3,
      'name': 'Sample West Garden',
      'sequence': 1,
      'pickup_time': '07:30',
      'drop_time': '15:30'
    },
  ],
  '/transport/assignments': [
    for (var i = 1; i <= 4; i++)
      {
        'id': i,
        ..._qaStudentRef(i),
        'route_id': 1,
        'stop_id': 1,
        'direction': 'both',
        'route_name': 'Northfield Loop',
        'stop_name': 'Sample North Gate'
      },
  ],
  '/hostel/blocks': [
    {
      'id': 1,
      'name': 'Sample Cedar House',
      'gender': 'boys',
      'warden_name': 'Sample Warden'
    },
    {
      'id': 2,
      'name': 'Sample Birch House',
      'gender': 'girls',
      'warden_name': 'Sample Warden'
    },
  ],
  '/hostel/blocks/1/rooms': [
    {'id': 1, 'room_number': '101', 'floor': '1', 'capacity': 4},
    {'id': 2, 'room_number': '102', 'floor': '1', 'capacity': 4},
  ],
  '/hostel/blocks/2/rooms': [
    {'id': 3, 'room_number': '201', 'floor': '2', 'capacity': 4},
  ],
  '/inventory/items': [
    {
      'id': 1,
      'name': 'Sample lab microscopes',
      'category': 'Equipment',
      'quantity': 12,
      'available': 10,
      'unit': 'pieces',
      'unit_cost': 1200,
      'reorder_level': 3,
      'location': 'Science lab',
      'supplier': 'Sample supplier',
      'low_stock': false
    },
    {
      'id': 2,
      'name': 'Sample whiteboard markers',
      'category': 'Stationery',
      'quantity': 2,
      'available': 2,
      'unit': 'boxes',
      'unit_cost': 60,
      'reorder_level': 4,
      'location': 'Main office',
      'supplier': 'Sample supplier',
      'low_stock': true
    },
  ],
  '/inventory/issues': [
    {
      'id': 1,
      'item_id': 1,
      'item_name': 'Sample lab microscopes',
      'issued_to_name': _qaTeachers.first['full_name'],
      'issued_to_type': 'staff',
      'quantity': 2,
      'issued_at': _qaIso(-2),
      'status': 'issued'
    },
  ],
  '/campus/visitors': [
    {
      'id': 1,
      'visitor_name': 'Sample Visitor 001',
      'purpose': 'Parent meeting',
      'host_name': _qaTeachers.first['full_name'],
      'badge_number': 'QA-V01',
      'check_in': _qaIso(0),
      'status': 'in'
    },
    {
      'id': 2,
      'visitor_name': 'Sample Visitor 002',
      'purpose': 'School tour',
      'host_name': _qaTeachers[1]['full_name'],
      'badge_number': 'QA-V02',
      'check_in': _qaIso(-1),
      'check_out': _qaIso(-1, '10:00:00'),
      'status': 'out'
    },
  ],
  '/attendance/corrections': [
    {
      'id': 1,
      ..._qaStudentRef(1),
      'roll_number': _qaStudents.first['roll_number'],
      'att_date': _date(-1),
      'old_status': 'absent',
      'new_status': 'present',
      'reason': 'Sample register review',
      'status': 'pending'
    },
  ],
  '/grade-scales': [
    {
      'id': 1,
      'name': 'Sample school scale',
      'board': 'CBSE',
      'is_default': true,
      'pass_percent': 35,
      'bands': [
        {'grade': 'A', 'min_percent': 80, 'max_percent': 100, 'points': 10},
        {'grade': 'B', 'min_percent': 60, 'max_percent': 79.99, 'points': 8},
        {'grade': 'C', 'min_percent': 35, 'max_percent': 59.99, 'points': 6},
        {'grade': 'F', 'min_percent': 0, 'max_percent': 34.99, 'points': 0}
      ]
    },
  ],
  '/programmes': [
    {
      'id': 1,
      'name': 'Sample Foundation Programme',
      'code': 'QA-FP',
      'degree_type': 'certificate',
      'duration_semesters': 2,
      'is_set_up': true,
      'class_count': 2
    },
  ],
  '/exams/revaluations': [
    {
      'id': 1,
      ..._qaStudentRef(1),
      'exam_name': _qaExams.first['name'],
      'exam_id': 1,
      'subject_id': 1,
      'subject_name': 'Mathematics',
      'old_marks': 78,
      'max_marks': 100,
      'reason': 'Sample marks review',
      'status': 'pending'
    },
  ],
  '/saved-reports': [
    {
      'id': 1,
      'name': 'Sample monthly attendance',
      'report_type': 'attendance',
      'is_shared': true,
      'filters': {'class_id': 1, 'start': _date(-30), 'end': _date(0)}
    },
  ],
};
// Transactional directories have enough independent sample records to traverse
// multiple client-side pagination pages. Reference configuration catalogs (a
// school scale, timetable schedule/rotation, health kinds, etc.) stay realistic.
List<_Row> _qaExpandedSeed(String path) {
  final rows =
      (jsonDecode(jsonEncode(_qaModuleSeeds[path] ?? [])) as List).cast<_Row>();
  final first = rows.length + 1;
  const n = 24;
  switch (path) {
    case '/fees/concessions':
      for (var i = first; i <= n; i++) {
        rows.add({
          'id': i,
          ..._qaStudentRef(i),
          'kind': i.isEven ? 'amount' : 'percent',
          'value': i.isEven ? 250 + 25 * i : 5 + i % 10,
          'reason': i.isEven
              ? 'Sample sibling concession'
              : 'Sample merit scholarship',
          'status': 'approved',
          'applied_amount': 0
        });
      }
      break;
    case '/substitutions':
      for (var i = first; i <= n; i++) {
        final absent = _qaStaff[i], sub = _qaStaff[i + n];
        final slots = _qaCoverSlots(absent['id'], _date(0));
        if (slots.isEmpty) continue;
        rows.add({
          'id': i,
          'cover_date': _date(0),
          'absent_teacher_id': absent['id'],
          'absent_teacher_name': absent['full_name'],
          'substitute_teacher_id': sub['id'],
          'substitute_teacher_name': sub['full_name'],
          ..._qaCoverSlotFields(slots.last),
          'notified': false,
          'reason': 'Sample teaching cover'
        });
      }
      break;
    case '/achievements/awards':
      for (var i = first; i <= n; i++) {
        rows.add({
          'id': i,
          ..._qaStudentRef(i),
          'title': 'Sample ${[
            'Science fair',
            'Reading award',
            'School athletics'
          ][i % 3]} ${_qaId(i, 3)}',
          'category': ['academic', 'sports', 'cultural'][i % 3],
          'level': 'school',
          'awarded_on': _date(-i)
        });
      }
      break;
    case '/achievements/matches':
      for (var i = first; i <= n; i++) {
        final squad = [i * 2 - 1, i * 2];
        rows.add({
          'id': i,
          'sport': ['Badminton', 'Basketball', 'Football'][i % 3],
          'team': 'Sample Northfield team ${_qaId(i, 3)}',
          'opponent': 'Sample Green',
          'venue': 'Sample sports ground',
          'played_on': _date(-i),
          'result': i.isEven ? 'win' : 'loss',
          'score_for': i.isEven ? 21 : 17,
          'score_against': i.isEven ? 17 : 21,
          'squad': squad,
          'squad_students': squad.map(_qaStudentRef).toList()
        });
      }
      break;
    case '/campus/incidents':
      for (var i = first; i <= n; i++) {
        rows.add({
          'id': i,
          ..._qaStudentRef(i),
          'category': 'behaviour',
          'severity': 'low',
          'description': 'Sample classroom follow-up ${_qaId(i, 3)}',
          'action_taken': 'Fictional staff review',
          'incident_date': _date(-i),
          'status': i % 4 == 0 ? 'resolved' : 'open'
        });
      }
      break;
    case '/campus/ptm/slots':
      for (var i = first; i <= n; i++) {
        rows.add({
          'id': i,
          ..._qaStudentRef(i),
          'teacher_id': _qaTeachers[i]['user_id'],
          'teacher_name': _qaTeachers[i]['full_name'],
          'meeting_date': _date(i),
          'start_time': '09:00',
          'end_time': '09:20',
          'status': 'scheduled',
          'notes': 'Sample family meeting ${_qaId(i, 3)}'
        });
      }
      break;
    case '/campus/surveys':
      for (var i = first; i <= n; i++) {
        rows.add({
          'id': i,
          'title': 'Sample ${[
            'Library',
            'Learning',
            'Campus'
          ][i % 3]} feedback ${_qaId(i, 3)}',
          'audience': ['parent', 'student', 'teacher'][i % 3],
          'question_count': 2,
          'response_count': 10 + i,
          'is_open': i % 4 != 0,
          'questions': [
            'How was communication?',
            'How was the school experience?'
          ]
        });
      }
      break;
    case '/transport/assignments':
      // Keep a single route's list dense enough to exercise nested pagination.
      for (var i = first; i <= n + 8; i++) {
        final west = i > n;
        final student = _qaStudentRef(i);
        rows.add({
          'id': i,
          ...student,
          'route_id': west ? 2 : 1,
          'stop_id': west ? 3 : (i.isEven ? 2 : 1),
          'direction': 'both',
          'route_name': west ? 'West Garden Loop' : 'Northfield Loop',
          'stop_name': west
              ? 'Sample West Garden'
              : (i.isEven ? 'Sample Park' : 'Sample North Gate')
        });
      }
      break;
    case '/transport/routes':
      // A large school may run distinct neighborhood routes; one vehicle per
      // seeded route, with stops generated from the same stable route IDs.
      for (var i = first; i <= n; i++) {
        rows.add({
          'id': i,
          'name': 'Sample ${[
            'East',
            'South',
            'Lake',
            'Hill'
          ][i % 4]} Loop ${_qaId(i, 2)}',
          'code': 'BUS-${_qaId(i, 2)}',
          'start_point': 'Sample neighborhood ${_qaId(i, 2)}',
          'end_point': 'Main Campus',
          'monthly_fee': 900 + (i % 4) * 100,
          'is_active': true
        });
      }
      break;
    case '/transport/vehicles':
      for (var i = first; i <= n; i++) {
        rows.add({
          'id': i,
          'route_id': i,
          'registration': 'QA-BUS-${_qaId(i, 3)}',
          'capacity': 32,
          'driver_name': _qaName('Driver', i),
          'driver_phone': _qaPhone(i),
          'is_active': true
        });
      }
      break;
    case '/inventory/items':
      for (var i = first; i <= n; i++) {
        final quantity = 10 + i;
        rows.add({
          'id': i,
          'name': 'Sample ${[
            'Lab kit',
            'Stationery set',
            'Sports kit'
          ][i % 3]} ${_qaId(i, 3)}',
          'category': ['Equipment', 'Stationery', 'Sports'][i % 3],
          'quantity': quantity,
          'available': quantity - 1,
          'unit': 'pieces',
          'unit_cost': 100 + 20 * i,
          'reorder_level': 3,
          'location': 'Sample store',
          'supplier': 'Sample supplier',
          'low_stock': false
        });
      }
      break;
    case '/inventory/issues':
      // IDs 3..24 correspond to stock items with exactly one outstanding unit.
      for (var i = 3; i <= n; i++) {
        rows.add({
          'id': i,
          'item_id': i,
          'item_name': 'Sample ${[
            'Lab kit',
            'Stationery set',
            'Sports kit'
          ][i % 3]} ${_qaId(i, 3)}',
          'issued_to_name': _qaTeachers[i]['full_name'],
          'issued_to_type': 'staff',
          'quantity': 1,
          'issued_at': _qaIso(-i),
          'status': 'issued'
        });
      }
      break;
    case '/campus/visitors':
      for (var i = first; i <= n; i++) {
        rows.add({
          'id': i,
          'visitor_name': 'Sample Visitor ${_qaId(i, 3)}',
          'purpose': i.isEven ? 'School tour' : 'Parent meeting',
          'host_name': _qaTeachers[i]['full_name'],
          'badge_number': 'QA-V${_qaId(i, 2)}',
          'check_in': _qaIso(-i),
          'check_out': _qaIso(-i, '10:00:00'),
          'status': 'out'
        });
      }
      break;
    case '/attendance/corrections':
      for (var i = first; i <= n; i++) {
        rows.add({
          'id': i,
          ..._qaStudentRef(i),
          'roll_number': _qaStudents[i - 1]['roll_number'],
          'att_date': _date(-i),
          'old_status': 'absent',
          'new_status': 'present',
          'reason': 'Sample register review ${_qaId(i, 3)}',
          'status': 'pending'
        });
      }
      break;
    case '/programmes':
      const names = [
        'Foundation',
        'English',
        'Mathematics',
        'Physics',
        'Chemistry',
        'Biology',
        'Computer Science',
        'Economics',
        'Commerce',
        'History',
        'Geography',
        'Music',
        'Fine Arts',
        'Education',
        'Environmental Science',
        'Data Science',
        'Business Administration',
        'Statistics',
        'Design',
        'Hospitality',
        'Sociology',
        'Psychology',
        'Media Studies',
        'Physical Education'
      ];
      for (var i = first; i <= n; i++) {
        rows.add({
          'id': i,
          'name': 'Sample ${names[i - 1]} Programme',
          'code': 'QA-P${_qaId(i, 2)}',
          'degree_type': i % 3 == 0 ? 'diploma' : 'certificate',
          'duration_semesters': i % 3 == 0 ? 4 : 2,
          'is_active': true,
          'is_set_up': true,
          'class_count': i % 3 == 0 ? 4 : 2
        });
      }
      break;
    case '/exams/revaluations':
      for (var i = first; i <= n; i++) {
        final student = _qaStudents[i - 1];
        final subject =
            _qaSubjects.firstWhere((s) => s['class_id'] == student['class_id']);
        rows.add({
          'id': i,
          ..._qaStudentRef(i),
          'exam_name': _qaExams[i]['name'],
          'exam_id': _qaExams[i]['id'],
          'subject_id': subject['id'],
          'subject_name': subject['name'],
          'old_marks':
              _qaMarks(i, _qaExams[i]['id'] as int, subject['id'] as int),
          'max_marks': 100,
          'reason': 'Sample marks review ${_qaId(i, 3)}',
          'status': 'pending'
        });
      }
      break;
    case '/saved-reports':
      for (var i = first; i <= n; i++) {
        rows.add({
          'id': i,
          'name': 'Sample class attendance ${_qaId(i, 3)}',
          'report_type': 'attendance',
          'is_shared': i.isEven,
          'filters': {'class_id': i, 'start': _date(-30), 'end': _date(0)}
        });
      }
      break;
  }
  // Seed authentic nested route records rather than reusing the first route's
  // stops for every parent. New user-created routes are not prepopulated.
  final match = RegExp(r'^/transport/routes/(\d+)/stops$').firstMatch(path);
  if (match != null && rows.isEmpty) {
    final id = int.parse(match.group(1)!);
    if (id >= 3 && id <= n) {
      rows.addAll([
        {
          'id': id * 100 + 1,
          'name': 'Sample neighborhood ${_qaId(id, 2)}',
          'sequence': 1,
          'pickup_time': '07:30',
          'drop_time': '15:30'
        },
        {
          'id': id * 100 + 2,
          'name': 'Sample transit point ${_qaId(id, 2)}',
          'sequence': 2,
          'pickup_time': '07:45',
          'drop_time': '15:15'
        },
      ]);
    }
  }
  return rows;
}

final _qaExtraRows = <String, List<_Row>>{};
final _qaBeds = <int, _Row>{};
int _qaExtraId = 50000;
List<_Row> _qaRows(String path) =>
    _qaExtraRows.putIfAbsent(path, () => _qaExpandedSeed(path));
_Row _qaProfile = {};
_Row _qaProfileData() => {
      'udise_code': '00000000000',
      'state': 'Sample State',
      'district': 'Sample District',
      'block': 'Sample Block',
      'address': '1 Fictional School Lane',
      'pin_code': '000000',
      'crc_name': 'Sample CRC',
      'hos_name': _owner['full_name'],
      'hos_mobile': _qaPhone(1),
      'affiliation_number': 'SAMPLE-ONLY',
      'medium_of_instruction': 'English',
      'year_established': 2005,
      'latitude': null,
      'longitude': null,
      'location_type': 'urban',
      'management_group': 'private_unaided',
      'board': 'CBSE',
      'school_category': 3,
      'building_status': 'private_owned',
      'building_blocks': 3,
      'classrooms_total': 120,
      'classrooms_good': 116,
      'classrooms_minor_repair': 4,
      'classrooms_major_repair': 0,
      'boundary_wall': 'pucca',
      'electricity': 'yes',
      'drinking_water': 'yes',
      'toilets_boys': 24,
      'toilets_boys_functional': 24,
      'toilets_girls': 24,
      'toilets_girls_functional': 24,
      'toilets_cwsn': 4,
      'computers_total': 60,
      'library': true,
      'ict_lab': true,
      'internet': true,
      'playground': true,
      'ramp': true,
      'furniture_for_all': true,
      ..._qaProfile,
    };
_Row _qaCounts(Iterable<_Row> rows) => {
      'total': rows.length,
      'male': rows.where((s) => s['gender'] == 'male').length,
      'female': rows.where((s) => s['gender'] == 'female').length,
      'other':
          rows.where((s) => !['male', 'female'].contains(s['gender'])).length
    };
http.Response _qaCsv(List<String> header, Iterable<List<Object?>> rows) =>
    http.Response(
        [header, ...rows]
            .map((row) => row
                .map((v) => '"${(v ?? '').toString().replaceAll('"', '""')}"')
                .join(','))
            .join('\n'),
        200,
        headers: {'content-type': 'text/csv; charset=utf-8'});
_Row _qaRoute(_Row route) {
  final id = route['id'], stops = _qaRows('/transport/routes/$id/stops');
  final riders = _qaRows('/transport/assignments')
      .where((r) => r['route_id'] == id)
      .toList();
  return {
    ...route,
    'stops': stops,
    'vehicles': _qaRows('/transport/vehicles')
        .where((v) => v['route_id'] == id)
        .toList(),
    'riders': riders,
    'stop_count': stops.length,
    'rider_count': riders.length
  };
}

_Row _qaBlock(_Row block) {
  final rooms = _qaRows('/hostel/blocks/${block['id']}/rooms').map((r) {
    final beds = [
      for (var i = 1;
          i <= (int.tryParse('${r['capacity']}') ?? 0).clamp(0, 100);
          i++)
        _qaBeds.putIfAbsent(
            (r['id'] as int) * 100 + i,
            () => {
                  'id': (r['id'] as int) * 100 + i,
                  'bed_number': 'B$i',
                  'status': i == 1 && r['id'] == 1 ? 'occupied' : 'free',
                  if (i == 1 && r['id'] == 1) ..._qaStudentRef(1)
                })
    ];
    return {...r, 'beds': beds};
  }).toList();
  final beds = rooms.expand((r) => r['beds'] as List);
  return {
    ...block,
    'rooms': rooms,
    'room_count': rooms.length,
    'beds_total': beds.length,
    'beds_occupied': beds.where((b) => b['student_id'] != null).length
  };
}

const _qaEligiblePreferences = <String, List<String>>{
  'attendance_mode': ['daily', 'period'],
  'grading_scheme': ['percentage', 'letter', 'gpa'],
  'fee_cycle': ['monthly', 'quarterly', 'term', 'annual'],
  'academic_year_structure': ['two_term', 'three_term', 'annual'],
  'marks_visibility': ['after_publish', 'always', 'hidden'],
};
final _qaPreferenceOverrides = <String, String>{};
final _qaNotificationOverrides = <String, bool>{};
const _qaNotificationNames = <String, String>{
  'attendance': 'Attendance',
  'assignment': 'Homework',
  'exam': 'Exam results',
  'fees': 'Fees',
  'notice': 'Notice board',
  'events': 'Events',
};
_Row _qaInstitutionSettings() => {
      'allowed': _qaEligiblePreferences,
      'currency': 'INR',
      'timezone': 'Asia/Kolkata',
      'institution_type': 'k12_school',
      for (final entry in _qaEligiblePreferences.entries)
        entry.key: _qaPreferenceOverrides[entry.key] ?? entry.value.first,
    };
_Row _qaNotificationMatrix() => {
      'actions': [
        for (final entry in _qaNotificationNames.entries)
          {
            'key': entry.key,
            'label': '${entry.value} notification',
            'enabled': _qaNotificationOverrides[entry.key] ?? true,
            'template': '${entry.value} notice',
            'template_configured': true
          }
      ],
      'missing_templates': [],
    };

http.Response? _qaExtraRequest(http.Request req, String path) {
  final q = req.url.queryParameters, p = path.split('/'), method = req.method;
  final admin = _role == 'owner' || _role == 'platform';
  final reading = method == 'GET';
  _Row body = {};
  if (!reading && req.body.isNotEmpty) {
    try {
      body = (jsonDecode(req.body) as Map).cast<String, dynamic>();
    } catch (_) {
      return _json({'detail': 'Invalid sample body'}, 422);
    }
  }
  http.Response unavailable() =>
      _json({'detail': 'Sample record not found'}, 404);
  // Preview-only preferences: no real delivery, payment keys or security
  // credentials. Apply one validated draft atomically, and return canonical
  // read state exactly like the real settings UI expects.
  if (method == 'PATCH' &&
      (path == '/institution-settings' || path == '/notification-matrix')) {
    if (!admin) return _json({'detail': 'Sample access denied'}, 403);
    if (path == '/institution-settings') {
      if (body.isEmpty ||
          body.entries.any((e) =>
              !_qaEligiblePreferences.containsKey(e.key) ||
              !_qaEligiblePreferences[e.key]!.contains(e.value))) {
        return _json({'detail': 'Unsupported sample preference'}, 422);
      }
      for (final e in body.entries) {
        _qaPreferenceOverrides[e.key] = e.value as String;
      }
      return _json(_qaInstitutionSettings());
    }
    final toggles = body['toggles'];
    if (toggles is! Map ||
        toggles.isEmpty ||
        toggles.entries.any((e) =>
            !_qaNotificationNames.containsKey(e.key) || e.value is! bool)) {
      return _json({'detail': 'Invalid sample notification preferences'}, 422);
    }
    for (final e in toggles.entries) {
      _qaNotificationOverrides[e.key as String] = e.value as bool;
    }
    return _json(_qaNotificationMatrix());
  }
  if (path == '/promotions/preview' && method == 'POST') {
    if (!admin) return _json({'detail': 'Sample access denied'}, 403);
    final from =
        _qaClasses.where((c) => c['id'] == body['from_class_id']).firstOrNull;
    final to =
        _qaClasses.where((c) => c['id'] == body['to_class_id']).firstOrNull;
    if (from == null || to == null || from['id'] == to['id']) {
      return _json({'detail': 'Choose two different sample classes'}, 422);
    }
    final active = _qaStudents
        .where((s) => s['class_id'] == from['id'] && s['status'] == 'active')
        .toList();
    final occupied = _qaStudents
        .where((s) => s['class_id'] == to['id'] && s['status'] == 'active')
        .length;
    final capacity = to['capacity'] as num?;
    return _json({
      'from_class': {'id': from['id'], 'name': _qaClassLabel(from)},
      'to_class': {'id': to['id'], 'name': _qaClassLabel(to)},
      'student_count': active.length,
      'students': [
        for (final s in active)
          {
            'id': s['id'],
            'full_name': s['full_name'],
            'roll_number': s['roll_number'],
            'admission_number': s['admission_number']
          }
      ],
      'skipped': [],
      if (capacity != null && occupied + active.length > capacity)
        'seat_warning': 'The target class would exceed its capacity.',
      'can_commit': false,
      'message':
          'Sample preview only. Applying a class promotion requires an authorized staging or real institution.'
    });
  }
  // Scoped academic records are readable by linked families only.
  if ((path.startsWith('/report-cards/students/') ||
          path.startsWith('/exams/students/')) &&
      reading) {
    final id = int.tryParse(p[3]);
    final student = _qaScopedStudents.where((s) => s['id'] == id).firstOrNull;
    if (student == null) return unavailable();
    final exams = _qaExams
        .where((e) =>
            e['is_published'] == true ||
            (!_family && q['include_unpublished'] == 'true'))
        .where((e) {
          if (path.endsWith('/transcript') && q['year'] != null) {
            final year = DateTime.tryParse('${e['start_date']}')?.year;
            return '$year' == q['year'];
          }
          if (path.startsWith('/report-cards/') &&
              q['exam_id'] != null &&
              p.length > 4) {
            return '${e['id']}' == q['exam_id'];
          }
          return true;
        })
        .where((e) => _qaGradeRows(e, [student]).isNotEmpty)
        .take(24)
        .map((e) {
          final grades = _qaGradeRows(e, [student]);
          final total = grades.fold<num>(
                  0, (sum, g) => sum + (g['marks_obtained'] as num)),
              max = _qaSum(grades, 'max_marks');
          return <String, dynamic>{
            'exam_id': e['id'],
            'id': e['id'],
            'name': e['name'],
            'exam': e,
            'start_date': e['start_date'],
            'published': e['is_published'],
            'subjects': grades
                .map((g) => {
                      ...g,
                      'subject': g['subject_name'],
                      'grade': g['grade_letter'],
                      'passed': (g['marks_obtained'] as num) >=
                          (g['passing_marks'] as num)
                    })
                .toList(),
            'total_obtained': total,
            'total_max': max,
            'percentage': max == 0 ? 0 : total * 100 / max,
            'grade': _qaMarkLetter(max == 0 ? 0 : total * 100 / max),
            'result': grades.every((g) =>
                    (g['marks_obtained'] as num) >= (g['passing_marks'] as num))
                ? 'PASS'
                : 'FAIL',
            'passed': grades.every((g) =>
                (g['marks_obtained'] as num) >= (g['passing_marks'] as num)),
            'grade_scale': 'Sample school scale',
            'year': '2026–27'
          };
        })
        .toList();
    if (path.endsWith('/transcript')) {
      // Match the pinned real transcript contract: name string, separate ID,
      // nullable grade object and lowercase outcome, not a nested exam dump.
      final requestedYear = int.tryParse(q['year'] ?? '');
      final scale = _qaRows('/grade-scales')
          .where((r) => r['is_default'] == true)
          .firstOrNull;
      final entries = <_Row>[];
      for (final item in exams) {
        final exam = item['exam'] as Map;
        final start = exam['start_date']?.toString();
        final year = start == null ? null : DateTime.tryParse(start)?.year;
        if (requestedYear != null && year != requestedYear) continue;
        final percentage = item['percentage'] as num;
        final bands = scale?['bands'] is List
            ? (scale!['bands'] as List).whereType<Map>()
            : const <Map>[];
        final grade = bands
            .where((b) =>
                percentage >= (b['min_percent'] as num) &&
                percentage <= (b['max_percent'] as num))
            .firstOrNull;
        final subjects = (item['subjects'] as List)
            .whereType<Map>()
            .map((subject) => <String, dynamic>{
                  'subject': subject['subject_name'] ?? subject['subject'],
                  'subject_code': subject['subject_code'],
                  'marks_obtained': subject['marks_obtained'],
                  'max_marks': subject['max_marks'],
                  'passing_marks': subject['passing_marks'] ?? 35,
                  'grade_letter': subject['grade_letter'],
                  'passed': (subject['marks_obtained'] as num? ?? 0) >=
                      (subject['passing_marks'] as num? ?? 35),
                  'remarks': subject['remarks'],
                })
            .toList();
        entries.add({
          'exam_id': exam['id'],
          'exam': exam['name'],
          'exam_type': exam['exam_type'],
          'academic_year': _academicYears
              .where((record) => record['id'] == exam['academic_year_id'])
              .firstOrNull?['name'],
          'start_date': start,
          'end_date': exam['end_date'],
          'published': exam['is_published'] == true,
          'subjects': subjects,
          'total_obtained': item['total_obtained'],
          'total_max': item['total_max'],
          'percentage': percentage,
          'grade': scale == null
              ? null
              : {
                  'grade': grade?['grade'],
                  'points': grade?['points'],
                  'passed': percentage >= (scale['pass_percent'] as num? ?? 0),
                },
          'result': subjects.isEmpty
              ? null
              : subjects.every((sub) => sub['passed'] == true)
                  ? 'pass'
                  : 'fail',
        });
      }
      entries
          .sort((a, b) => '${a['start_date']}'.compareTo('${b['start_date']}'));
      final years = <Object, _Row>{};
      for (final entry in entries) {
        final year =
            DateTime.tryParse('${entry['start_date']}')?.year ?? 'unknown';
        final label = entry['academic_year'];
        final bucket = years.putIfAbsent(
            label ?? year,
            () => {
                  'year': year,
                  if (label != null) 'academic_year': label,
                  'exams': 0,
                  'best_percentage': null
                });
        bucket['exams'] = (bucket['exams'] as int) + 1;
        if (bucket['best_percentage'] == null ||
            (entry['percentage'] as num) > (bucket['best_percentage'] as num)) {
          bucket['best_percentage'] = entry['percentage'];
        }
      }
      return _json({
        'student': {
          'id': student['id'],
          'name': student['full_name'],
          'roll_number': student['roll_number'],
          'admission_number': student['admission_number'],
          'date_of_birth': student['dob'],
          'class_name': student['class_name'],
        },
        'grade_scale': scale?['name'],
        'exams': entries,
        'years': years.values.toList(),
        'counts': {
          'exams': entries.length,
          'subjects': entries.fold<int>(
              0, (n, e) => n + (e['subjects'] as List).length),
        },
      });
    }
    if (p.length == 4) return _json({'terms': exams, 'student': student});
    final exam =
        exams.where((e) => '${e['exam_id']}' == q['exam_id']).firstOrNull;
    if (exam == null) return unavailable();
    if (p.last == 'pdf') return _qaSamplePdf(student, exam);
    return _json({
      ...exam,
      'student': {...student, 'name': student['full_name']},
      'grade': {'grade': exam['grade']},
      'school': {'name': _org['name']},
      'attendance': {'days': 20, 'present': 19, 'percent': 95},
      'position': {'of': 4, 'position': 1}
    });
  }
  if (path == '/fees/concessions' && reading) {
    return _json(_qaRows(path)
        .where((r) =>
            _qaScopedStudentIds.contains(r['student_id']) &&
            (q['student_id'] == null ||
                '${r['student_id']}' == q['student_id']))
        .toList());
  }
  if (path == '/attendance/batch' &&
      method == 'POST' &&
      (admin || _role == 'faculty')) {
    final cls = body['class_id'],
        date = (body['att_date'] ?? body['date'])?.toString(),
        period = int.tryParse('${body['period'] ?? 1}');
    final entries = body['attendances'];
    if (date == null ||
        DateTime.tryParse(date) == null ||
        period == null ||
        period < 1 ||
        entries is! List ||
        entries.isEmpty) {
      return _json({'detail': 'Invalid sample attendance'}, 422);
    }
    final changed = <String, String>{};
    for (final entry in entries.whereType<Map>()) {
      final id = entry['student_id'], status = entry['status'];
      if (id is! int ||
          !_qaScopedStudents
              .any((r) => r['id'] == id && r['class_id'] == cls) ||
          !['present', 'absent', 'late', 'excused', 'half_day']
              .contains(status)) {
        return _json({'detail': 'Invalid sample attendance entry'}, 422);
      }
      changed[_qaAttendanceKey(id, date, period)] = status as String;
    }
    if (changed.length != entries.length)
      return _json({'detail': 'Invalid entries'}, 422);
    _qaAttendanceOverrides.addAll(changed);
    return _json({'saved': changed.length, 'notifications_sent': 0});
  }
  if (path == '/attendance/notify-absentees' && method == 'POST') {
    return _json({'detail': 'Preview only. No messages are sent.'}, 403);
  }
  if (path.startsWith('/communications/') && !reading) {
    if (!admin) return _json({'detail': 'Not available to this role'}, 403);
    if (path == '/communications/campaigns' && method == 'POST') {
      if ('${body['name'] ?? ''}'.trim().isEmpty)
        return _json({'detail': 'Campaign name required'}, 422);
      final row = <String, dynamic>{
        'status': 'active',
        'calling_hours_start': '09:00',
        'calling_hours_end': '17:00',
        'max_retries': 2,
        'created_at': _qaIso(0),
        ...body,
        'id': ++_qaExtraId
      };
      _qaCapture(_qaCampaigns);
      _qaCampaigns.insert(0, row);
      return _json(row, 201);
    }
    if (p.length == 5 &&
        p[2] == 'campaigns' &&
        p.last == 'status' &&
        method == 'POST') {
      final row = _qaCampaigns.where((r) => '${r['id']}' == p[3]).firstOrNull;
      if (row == null) return unavailable();
      if (!['active', 'paused'].contains(body['status']) ||
          row['status'] == 'completed')
        return _json({'detail': 'Unsupported campaign status'}, 422);
      _qaCapture(_qaCampaigns);
      row['status'] = body['status'];
      return _json(row);
    }
    if (path == '/communications/opt-out' && method == 'POST') {
      final target = '${body['target'] ?? ''}'.trim();
      if (!_qaSafeEmail(target) && !RegExp(r'^000\d{7}$').hasMatch(target))
        return _json({
          'detail':
              'Use a fictional @example.invalid address or sample 000 phone.'
        }, 422);
      if (_qaOptOuts
          .any((r) => r['target'] == target && r['channel'] == body['channel']))
        return _json({'detail': 'Sample contact already opted out'}, 409);
      final row = <String, dynamic>{
        ...body,
        'target': target,
        'id': ++_qaExtraId,
        'created_at': _qaIso(0)
      };
      _qaCapture(_qaOptOuts);
      _qaOptOuts.insert(0, row);
      return _json(row, 201);
    }
    if (p.length == 4 && p[2] == 'opt-out' && method == 'DELETE') {
      final row = _qaOptOuts.where((r) => '${r['id']}' == p.last).firstOrNull;
      if (row == null) return unavailable();
      _qaCapture(_qaOptOuts);
      _qaOptOuts.remove(row);
      return _json({'ok': true});
    }
    // The mock never performs dispatch, sends external messages or triggers calls.
    return _json(
        {'detail': 'Preview only. No external messages or calls are sent.'},
        403);
  }
  if (!admin && !reading &&
      (path == '/subjects' || path.startsWith('/subjects/') ||
       path == '/grade-scales' || path.startsWith('/grade-scales/'))) {
    return _json({'detail': 'Sample access denied'}, 403);
  }
  if (!admin) return null;
  if (p.length == 5 &&
      p[1] == 'payroll' &&
      p[2] == 'payslips' &&
      method == 'POST') {
    final payslip = _qaPayslips.where((r) => '${r['id']}' == p[3]).firstOrNull;
    if (payslip == null) return unavailable();
    if (p.last == 'approve') {
      if (payslip['status'] != 'draft')
        return _json(
            {'detail': 'Only draft sample payslips can be approved'}, 409);
      _qaCapture(_qaPayslips);
      payslip['status'] = 'approved';
      return _json({...payslip, 'preview': true});
    }
    if (p.last == 'pay') {
      if (payslip['status'] != 'approved')
        return _json(
            {'detail': 'Approve the sample payslip before disbursement'}, 409);
      return _json(
          {'detail': 'Preview only. No salary is paid or staff notified.'},
          403);
    }
  }
  if (path == '/library/books' && method == 'POST') {
    final quantity = int.tryParse('${body['total_copies'] ?? 0}');
    if (quantity == null ||
        quantity <= 0 ||
        '${body['title'] ?? ''}'.trim().isEmpty)
      return _json({'detail': 'Invalid sample book'}, 422);
    final row = <String, dynamic>{
      ...body,
      'id': ++_qaExtraId,
      'total_copies': quantity,
      'available_copies': quantity
    };
    // Seed the linked circulation table before inserting a new book, so
    // its lazy initialization never assigns old loans to the new title.
    _qaCapture(_qaBookIssues);
    _qaCapture(_qaBooks);
    _qaBooks.insert(0, row);
    return _json(row, 201);
  }
  if (p.length == 4 && p[1] == 'library' && p[2] == 'books') {
    final book = _qaBooks.where((r) => '${r['id']}' == p.last).firstOrNull;
    if (book == null) return unavailable();
    if (reading) return _json(book);
    final open = _qaBookIssues
        .where((r) => r['book_id'] == book['id'] && r['status'] == 'issued')
        .length;
    if (method == 'PUT') {
      final quantity =
          int.tryParse('${body['total_copies'] ?? book['total_copies']}');
      if (quantity == null || quantity < open)
        return _json({'detail': 'Cannot reduce below issued copies'}, 422);
      _qaCapture(_qaBooks);
      book.addAll({
        ...body,
        'id': book['id'],
        'total_copies': quantity,
        'available_copies': quantity - open
      });
      return _json(book);
    }
    if (method == 'DELETE') {
      if (open != 0)
        return _json({'detail': 'Book still has outstanding issues'}, 409);
      _qaCapture(_qaBooks);
      _qaBooks.remove(book);
      return _json({'ok': true});
    }
  }
  if (path == '/library/issue' && method == 'POST') {
    final book = _qaBooks.where((r) => r['id'] == body['book_id']).firstOrNull;
    final user = [..._qaStudents, ..._qaTeachers]
        .where((r) => r['user_id'] == body['user_id'])
        .firstOrNull;
    if (book == null || user == null) return unavailable();
    if ((book['available_copies'] as num) < 1)
      return _json({'detail': 'No available copies'}, 409);
    final due = '${body['due_date'] ?? ''}';
    if (DateTime.tryParse(due) == null)
      return _json({'detail': 'Invalid due date'}, 422);
    final row = <String, dynamic>{
      ...body,
      'id': ++_qaExtraId,
      'book_title': book['title'],
      'user_name': user['full_name'],
      'issue_date': _date(0),
      'status': 'issued',
      'fine_amount': 0,
      if (_qaStudents.contains(user)) 'student_id': user['id']
    };
    _qaCapture(_qaBooks);
    _qaCapture(_qaBookIssues);
    book['available_copies'] = (book['available_copies'] as num) - 1;
    _qaBookIssues.insert(0, row);
    return _json(row, 201);
  }
  if (p.length == 5 &&
      p[1] == 'library' &&
      p[2] == 'issues' &&
      p.last == 'return' &&
      method == 'POST') {
    final issue = _qaBookIssues.where((r) => '${r['id']}' == p[3]).firstOrNull;
    if (issue == null) return unavailable();
    if (issue['status'] != 'issued')
      return _json({'detail': 'Already returned'}, 409);
    final book = _qaBooks.where((r) => r['id'] == issue['book_id']).firstOrNull;
    if (book == null) return unavailable();
    final fine = body['fine_amount'] ?? 0;
    if (fine is! num || fine < 0)
      return _json({'detail': 'Invalid fine amount'}, 422);
    _qaCapture(_qaBooks);
    _qaCapture(_qaBookIssues);
    issue.addAll(
        {'status': 'returned', 'fine_amount': fine, 'return_date': _date(0)});
    book['available_copies'] = (book['available_copies'] as num) + 1;
    return _json(issue);
  }
  if (p.length == 4 &&
      p[1] == 'exams' &&
      p.last == 'publish' &&
      method == 'POST') {
    final exam = _qaExams.where((r) => '${r['id']}' == p[2]).firstOrNull;
    if (exam == null) return unavailable();
    _qaCapture(_qaExams);
    exam['is_published'] = q['published'] == 'true';
    return _json(exam);
  }
  if (p.length == 5 &&
      p[1] == 'inventory' &&
      p[2] == 'items' &&
      p.last == 'issue' &&
      method == 'POST') {
    final item = _qaRows('/inventory/items')
        .where((r) => '${r['id']}' == p[3])
        .firstOrNull;
    if (item == null) return unavailable();
    final quantity = body['quantity'];
    if (quantity is! num ||
        quantity <= 0 ||
        quantity > (item['available'] as num))
      return _json({'detail': 'Invalid issue quantity'}, 422);
    if ('${body['issued_to_name'] ?? ''}'.trim().isEmpty)
      return _json({'detail': 'Recipient required'}, 422);
    item['available'] = (item['available'] as num) - quantity;
    item['low_stock'] =
        (item['available'] as num) < (item['reorder_level'] as num? ?? 0);
    final issue = <String, dynamic>{
      ...body,
      'id': ++_qaExtraId,
      'item_id': item['id'],
      'item_name': item['name'],
      'issued_at': _qaIso(0),
      'status': 'issued'
    };
    _qaRows('/inventory/issues').insert(0, issue);
    return _json(issue, 201);
  }
  if (p.length == 5 &&
      p[1] == 'inventory' &&
      p[2] == 'issues' &&
      p.last == 'return' &&
      method == 'POST') {
    final issue = _qaRows('/inventory/issues')
        .where((r) => '${r['id']}' == p[3])
        .firstOrNull;
    if (issue == null) return unavailable();
    final item = _qaRows('/inventory/items')
        .where((r) => r['id'] == issue['item_id'])
        .firstOrNull;
    if (item == null) return unavailable();
    if (issue['status'] != 'issued')
      return _json({'detail': 'Already returned'}, 409);
    item['available'] = (item['available'] as num) + (issue['quantity'] as num);
    item['low_stock'] =
        (item['available'] as num) < (item['reorder_level'] as num? ?? 0);
    issue.addAll({'status': 'returned', 'returned_at': _qaIso(0)});
    return _json(issue);
  }
  if (path == '/fees/concessions' && method == 'POST') {
    final studentId = body['student_id'];
    final value = body['value'];
    if (studentId is! int ||
        !_qaScopedStudentIds.contains(studentId) ||
        value is! num ||
        value <= 0 ||
        !['percent', 'amount'].contains(body['kind']) ||
        (body['kind'] == 'percent' && value > 100))
      return _json({'detail': 'Invalid sample concession'}, 422);
    num applied = 0;
    final invoiceId = body['invoice_id'];
    if (invoiceId != null) {
      final invoice = _qaInvoices
          .where((r) => r['id'] == invoiceId && r['student_id'] == studentId)
          .firstOrNull;
      if (invoice == null) return unavailable();
      final total = invoice['total_amount'] as num;
      applied = body['kind'] == 'percent' ? total * value / 100 : value;
      if (applied >= total)
        return _json(
            {'detail': 'Concession cannot cover the whole invoice'}, 422);
      _qaCapture(_qaInvoices);
      invoice['total_amount'] = total - applied;
      invoice['status'] = (invoice['paid_amount'] as num) >= total - applied
          ? 'paid'
          : 'partial';
    }
    final row = {
      ...body,
      ..._qaStudentRef(studentId),
      'id': ++_qaExtraId,
      'status': 'approved',
      'applied_amount': applied
    };
    _qaRows(path).add(row);
    return _json(row, 201);
  }
  if (path.startsWith('/accounting/day-book') && reading) {
    final rows = _qaPayments
        .where((r) =>
            (q['start'] == null ||
                '${r['payment_date']}'.compareTo(q['start']!) >= 0) &&
            (q['end'] == null ||
                '${r['payment_date']}'.compareTo(q['end']!) <= 0))
        .toList();
    final byMode = <String, num>{}, byDay = <String, num>{};
    for (final r in rows) {
      final mode = r['payment_method'].toString(),
          day = r['payment_date'].toString(),
          amount = r['amount'] as num;
      byMode[mode] = (byMode[mode] ?? 0) + amount;
      byDay[day] = (byDay[day] ?? 0) + amount;
    }
    if (path.endsWith('/summary'))
      return _json({
        'receipts': rows.length,
        'total': _qaSum(rows, 'amount'),
        'by_mode': byMode,
        'by_day': byDay,
        'voided': 0,
        'voided_total': 0
      });
    String csvCell(dynamic v) =>
        '"${(v ?? '').toString().replaceAll('"', '""')}"';
    final csv = <String>[
      'Date,Voucher no,Voucher type,Narration,Ledger,Debit,Credit,Mode,Reference,Void reason',
      for (final r in rows)
        [
          r['payment_date'],
          r['receipt_number'],
          'Fee receipt',
          r['student_name'],
          'Fees receivable',
          r['amount'],
          '',
          r['payment_method'],
          r['transaction_id'],
          ''
        ].map(csvCell).join(',')
    ].join('\n');
    return http.Response(csv, 200, headers: {'content-type': 'text/csv'});
  }
  if (path.startsWith('/substitutions/absent/') && reading) {
    final id = int.tryParse(p.last);
    if (!_qaStaff.any((r) => r['id'] == id)) return unavailable();
    final date = q['cover_date'] ?? _date(0);
    final rows = _qaRows('/substitutions');
    final slots = _qaCoverSlots(id, date);
    return _json({
      'periods': [
        for (final slot in slots)
          {
            ..._qaCoverSlotFields(slot),
            'already_covered': rows.any((r) =>
                r['cover_date'] == date &&
                r['absent_teacher_id'] == id &&
                r['timetable_slot_id'] == slot['id']),
            'free_teachers': _qaStaff
                .where((r) =>
                    r['id'] != id &&
                    r['staff_category'] == 'teaching' &&
                    !_qaCoverSlots(r['id'], date).any((other) =>
                        other['period_number'] == slot['period_number']) &&
                    !rows.any((cover) =>
                        cover['cover_date'] == date &&
                        cover['substitute_teacher_id'] == r['id'] &&
                        cover['period_number'] == slot['period_number']))
                .take(5)
                .map((r) => {'id': r['id'], 'full_name': r['full_name']})
                .toList(),
          }
      ]
    });
  }
  if (path == '/substitutions') {
    final rows = _qaRows(path);
    if (reading)
      return _json(rows
          .where((r) =>
              q['cover_date'] == null || r['cover_date'] == q['cover_date'])
          .toList());
    if (method == 'POST') {
      final absent = _qaStaff
          .where((r) => r['id'] == body['absent_teacher_id'])
          .firstOrNull;
      final covers = body['covers'];
      if (absent == null || covers is! List || covers.isEmpty)
        return _json({'detail': 'Choose a sample teacher and cover'}, 422);
      final added = <Map<String, dynamic>>[];
      final date = '${body['cover_date'] ?? ''}';
      if (DateTime.tryParse(date) == null)
        return _json({'detail': 'Choose a valid cover date'}, 422);
      final slots = _qaCoverSlots(absent['id'], date);
      for (final c in covers) {
        if (c is! Map) return unavailable();
        final slot =
            slots.where((r) => r['id'] == c['timetable_slot_id']).firstOrNull;
        if (slot == null)
          return _json(
              {'detail': 'Selected timetable period unavailable'}, 422);
        final teacher = _qaStaff
            .where((r) =>
                r['id'] == c['substitute_teacher_id'] &&
                r['id'] != absent['id'])
            .firstOrNull;
        if (teacher == null || teacher['staff_category'] != 'teaching')
          return unavailable();
        final existing = [...rows, ...added];
        if (_qaCoverSlots(teacher['id'], date)
                .any((r) => r['period_number'] == slot['period_number']) ||
            existing.any((r) =>
                r['cover_date'] == date &&
                ((r['absent_teacher_id'] == absent['id'] &&
                        r['timetable_slot_id'] == slot['id']) ||
                    (r['substitute_teacher_id'] == teacher['id'] &&
                        r['period_number'] == slot['period_number'])))) {
          return _json(
              {'detail': 'This slot or cover teacher is no longer available'},
              409);
        }
        added.add({
          'id': ++_qaExtraId,
          'cover_date': body['cover_date'],
          'absent_teacher_id': absent['id'],
          'substitute_teacher_id': teacher['id'],
          'absent_teacher_name': absent['full_name'],
          'substitute_teacher_name': teacher['full_name'],
          ..._qaCoverSlotFields(slot),
          'notified': body['notify'] == true,
          'reason': body['reason']
        });
      }
      rows.addAll(added);
      return _json(added, 201);
    }
  }

  if (!reading) {
    final core = _qaCoreMutation(path, method, body);
    if (core != null) return core;
  }
  if (path.startsWith('/board-results/') && method == 'POST')
    return _qaBoardImport(path, body);
  if (path == '/users' && reading)
    return _json(_qaStaff.map((s) => {...s, 'role_name': 'Faculty'}).toList());
  if (path.startsWith('/health/students/')) {
    final id = int.tryParse(p.last);
    if (id == null || !_qaScopedStudentIds.contains(id)) return unavailable();
    final rows = _qaExtraRows.putIfAbsent(
        path,
        () => [
              for (final (i, kind) in [
                'immunisation',
                'allergy',
                'condition',
                'clinic_visit',
                'counselling',
                'note'
              ].indexed)
                {
                  'id': id * 100 + i,
                  'student_id': id,
                  'kind': kind,
                  'title': 'Sample ${kind.replaceAll('_', ' ')}',
                  'details': 'Fictional care note; no real health information',
                  'recorded_on': _date(-i),
                  'follow_up_on': _date(14),
                  'confidential': kind == 'counselling'
                },
              for (var i = 6; i < 24; i++)
                {
                  'id': id * 100 + i,
                  'student_id': id,
                  'kind': i % 4 == 0 ? 'note' : 'clinic_visit',
                  'title':
                      'Sample ${i % 4 == 0 ? 'care note' : 'clinic follow-up'} ${_qaId(i, 2)}',
                  'details':
                      'Fictional follow-up visit; no real health information',
                  'recorded_on': _date(-i * 7),
                  'confidential': false
                }
            ]);
    if (reading)
      return _json(rows
          .where((r) => q['kind'] == null || r['kind'] == q['kind'])
          .toList());
    if (method == 'POST') {
      final row = {...body, 'id': ++_qaExtraId, 'student_id': id};
      rows.add(row);
      return _json(row, 201);
    }
  }
  if (path.startsWith('/health/records/') && method == 'DELETE') {
    for (final entry in _qaExtraRows.entries
        .where((e) => e.key.startsWith('/health/students/'))) {
      final before = entry.value.length;
      entry.value.removeWhere((r) => '${r['id']}' == p.last);
      if (before != entry.value.length) return _json({'ok': true});
    }
    return unavailable();
  }
  if (path == '/compliance/udise/profile') {
    if (method == 'PUT') _qaProfile = {..._qaProfile, ...body};
    if (reading || method == 'PUT') return _json(_qaProfileData());
  }
  final enrolment = [
    if (path.startsWith('/compliance/'))
      for (final c in _qaClasses)
        {
          'class_name': _qaClassLabel(c),
          ..._qaCounts(_qaStudents.where((s) => s['class_id'] == c['id']))
        }
  ];
  if (path == '/compliance/udise/rollup' && reading)
    return _json({
      'enrolment': {'totals': _qaCounts(_qaStudents), 'classes': enrolment},
      'staff': {
        'total': _qaStaff.length,
        'teaching': _qaTeachers.length,
        'with_bed': _qaTeachers
            .where((t) => (t['qualification']
                        ?.toString()
                        .toLowerCase()
                        .replaceAll(RegExp(r'[^a-z]'), '') ??
                    '')
                .contains('bed'))
            .length,
        'male': null,
        'female': null
      }
    });
  if (path == '/compliance/udise/coverage' && reading)
    return _json({
      'specification': 'Fictional UDISE+ sample data',
      'how_to_submit': 'Preview only. Do not submit these fictional figures.',
      'implemented': [
        {
          'section': 'School identity',
          'questions': 'Profile',
          'note': 'Synthetic identity and facilities'
        },
        {
          'section': 'Enrolment',
          'questions': 'Class counts',
          'note': 'Derived from sample student records'
        }
      ],
      'not_implemented': ['Official portal submission']
    });
  if (reading &&
      (path == '/compliance/udise/export' ||
          path == '/compliance/board/return')) {
    if (q['part'] == 'school')
      return _qaCsv(
          ['field', 'sample_value'],
          ({..._qaProfileData(), ..._qaProfile})
              .entries
              .map((e) => [e.key, e.value]));
    if (q['part'] == 'staff')
      return _qaCsv(['name', 'category'],
          _qaStaff.map((s) => [s['full_name'], s['staff_category']]));
    return _qaCsv(
        ['class', 'total', 'male', 'female', 'other'],
        enrolment.map((r) =>
            [r['class_name'], r['total'], r['male'], r['female'], r['other']]));
  }
  // Private QA simulation of the separately prepared, not-yet-deployed
  // tenant-scoped PUT candidate. Never forwards real school mutations.
  if (path == '/bells/for-date' && reading) {
    final schedules = _qaRows('/bells/schedules');
    final schedule =
        schedules.where((s) => s['is_default'] == true).firstOrNull ??
            schedules.firstOrNull;
    if (schedule == null) return unavailable();
    final rotation = _qaRows('/bells/rotations')
        .where((r) => r['is_default'] == true)
        .firstOrNull;
    final day = DateTime.tryParse(q['day'] ?? _date(0)) ?? DateTime.now();
    final start = DateTime.tryParse('${rotation?['starts_on'] ?? ''}');
    final weeks = rotation?['weeks'] as List? ?? [];
    final delta = start == null ? -1 : day.difference(start).inDays;
    final weekIndex =
        delta < 0 || weeks.isEmpty ? null : (delta ~/ 7) % weeks.length;
    return _json({
      'date': day.toIso8601String().substring(0, 10),
      'schedule': schedule,
      'rotation': rotation == null
          ? null
          : {
              'week': weekIndex == null ? null : weeks[weekIndex],
              'week_index': weekIndex,
              'cycle': rotation['name'],
            },
    });
  }
  if (p.length >= 3 &&
      p[1] == 'bells' &&
      ['schedules', 'rotations'].contains(p[2]) &&
      !reading) {
    final rows = _qaRows('/bells/${p[2]}');
    if (!admin) return _json({'detail': 'Not available to this role'}, 403);
    final existing = p.length == 4
        ? rows.where((r) => '${r['id']}' == p[3]).firstOrNull
        : null;
    if (method == 'DELETE') {
      if (existing == null) return unavailable();
      rows.remove(existing);
      return _json({'id': existing['id'], 'deleted': true});
    }
    if (method != 'POST' && method != 'PUT') return unavailable();
    if (method == 'PUT' && existing == null) return unavailable();
    final name = '${body['name'] ?? ''}'.trim();
    if (name.isEmpty || name.length > 80)
      return _json({'detail': 'Invalid name'}, 422);
    final values = <String, dynamic>{
      'name': name,
      'is_default': body['is_default'] == true
    };
    if (p[2] == 'schedules') {
      final periods = body['periods'];
      if (periods is! List || periods.isEmpty || periods.length > 30)
        return _json({'detail': 'Add at least one valid period'}, 422);
      int? minutes(dynamic value) {
        final text = '$value';
        if (!RegExp(r'^\d{2}:\d{2}$').hasMatch(text)) return null;
        final h = int.parse(text.substring(0, 2)),
            m = int.parse(text.substring(3));
        return h < 24 && m < 60 ? h * 60 + m : null;
      }

      final cleaned = <_Row>[];
      final seen = <int>{};
      for (final period in periods) {
        if (period is! Map) return _json({'detail': 'Invalid period'}, 422);
        final label = '${period['label'] ?? ''}'.trim(), seq = period['seq'];
        final start = minutes(period['start']), end = minutes(period['end']);
        if (seq is! int ||
            seq < 1 ||
            seq > 30 ||
            !seen.add(seq) ||
            label.isEmpty ||
            label.length > 40 ||
            start == null ||
            end == null ||
            end <= start) return _json({'detail': 'Invalid period'}, 422);
        if (cleaned.any(
            (r) => start < minutes(r['end'])! && end > minutes(r['start'])!))
          return _json({'detail': 'Periods overlap'}, 422);
        cleaned.add({
          'seq': seq,
          'label': label,
          'start': period['start'],
          'end': period['end']
        });
      }
      cleaned
          .sort((a, b) => minutes(a['start'])!.compareTo(minutes(b['start'])!));
      values['periods'] = cleaned;
      values['shift_id'] = existing?['shift_id'];
    } else {
      final weeks = body['weeks'];
      final labels = weeks is List
          ? weeks.map((w) => '$w'.trim()).where((w) => w.isNotEmpty).toList()
          : <String>[];
      if (labels.isEmpty ||
          labels.toSet().length != labels.length ||
          DateTime.tryParse('${body['starts_on'] ?? ''}') == null)
        return _json(
            {'detail': 'Give distinct week labels and a start date'}, 422);
      values.addAll({'weeks': labels, 'starts_on': body['starts_on']});
    }
    if (values['is_default'] == true) {
      for (final row in rows) {
        row['is_default'] = false;
      }
    }
    if (existing != null) {
      existing.addAll(values);
      return _json(existing);
    }
    final row = {...values, 'id': ++_qaExtraId};
    rows.add(row);
    return _json(row, 201);
  }
  if (path == '/mfa/status' && reading)
    return _json({'enabled': false, 'recovery_codes_left': 0});
  if (path == '/push/status' && reading)
    return _json({
      'configured': false,
      'provider': 'none',
      'devices': _qaRows('/push/devices').length,
      'message': 'Synthetic preview only; no notifications are sent.'
    });
  if (path == '/api-keys' && method == 'POST') {
    final r = {
      'id': ++_qaExtraId,
      'name': body['name'],
      'prefix': 'SAMPLE',
      'revoked': false,
      'created_at': _qaIso(0)
    };
    _qaRows(path).add(r);
    return _json({...r, 'api_key': 'FICTIONAL-NOT-A-REAL-API-KEY'}, 201);
  }
  if (path.startsWith('/api-keys/') && method == 'DELETE') {
    final k =
        _qaRows('/api-keys').where((r) => '${r['id']}' == p.last).firstOrNull;
    if (k == null) return unavailable();
    k['revoked'] = true;
    k['revoked_at'] = _qaIso(0);
    return _json({'ok': true});
  }
  if (path.endsWith('/test') &&
      path.startsWith('/webhooks/') &&
      method == 'POST')
    return _json({
      'ok': true,
      'detail': 'Simulated webhook only. No HTTP request sent.'
    });
  if (path.startsWith('/campus/surveys/') && p.last == 'summary' && reading)
    return _json({
      'response_count': 12,
      'tally': {
        'Sample school feedback': {'Good': 10, 'Needs improvement': 2}
      }
    });
  if (path == '/transport/live' && reading)
    return _json({
      'vehicles': [
        for (final vehicle in _qaRows('/transport/vehicles'))
          {
            ...vehicle,
            'route_name': _qaRows('/transport/routes')
                .where((r) => r['id'] == vehicle['route_id'])
                .firstOrNull?['name']
          }
      ],
      'message': 'Sample vehicles; no live GPS data or tracking.'
    });
  if (path == '/transport-billing/preview' && reading)
    return _json({
      'to_bill': _qaRows('/transport/assignments').length,
      'total': _qaRows('/transport/assignments').length * 900,
      'already_billed': 0,
      'riders': _qaRows('/transport/assignments').length,
      'zero_fee': 0,
      'rows': [
        for (final rider in _qaRows('/transport/assignments'))
          {...rider, 'amount': 900, 'already_billed': false}
      ],
      'month': q['month']
    });
  if (path.startsWith('/grade-scales/') && path.endsWith('/grade') && reading) {
    final input = double.tryParse(q['percentage'] ?? '');
    if (input == null || !input.isFinite || input < 0 || input > 100) {
      return _json({'detail': 'Enter a percentage from 0 to 100'}, 422);
    }
    final percent = (input * 100).round() / 100;
    final scales = _qaRows('/grade-scales');
    final scale = p[2] == 'default'
        ? scales.where((r) => r['is_default'] == true).firstOrNull
        : scales.where((r) => '${r['id']}' == p[2]).firstOrNull;
    if (scale == null) return _json({'detail': 'No matching grade scale'}, 404);
    final bands = scale['bands'] is List
        ? (scale['bands'] as List).whereType<Map>()
        : const <Map>[];
    final band = bands
        .where((r) =>
            percent >= (r['min_percent'] as num) &&
            percent <= (r['max_percent'] as num))
        .firstOrNull;
    return _json({
      'percentage': percent,
      'grade': band?['grade'],
      'points': band?['points'],
      'passed': percent >= (scale['pass_percent'] as num? ?? 0),
      'scale': scale['name'],
      if (band == null) 'note': 'No band on this scale covers that percentage',
    });
  }
  if ((path == '/grade-scales' && method == 'POST') ||
      (path.startsWith('/grade-scales/') &&
          p.length == 3 &&
          ['PUT', 'PATCH'].contains(method))) {
    final rows = _qaRows('/grade-scales');
    final existing = method == 'POST'
        ? null
        : rows.where((r) => '${r['id']}' == p.last).firstOrNull;
    if (method != 'POST' && existing == null) return unavailable();
    final name = body['name']?.toString().trim() ?? '';
    final board = body['board']?.toString();
    final pass = body.containsKey('pass_percent') ? body['pass_percent'] : 35;
    final raw = body['bands'];
    if (name.isEmpty || name.length > 80 || (board?.length ?? 0) > 60 ||
        pass is! num || !pass.isFinite || pass < 0 || pass > 100 ||
        raw is! List || raw.isEmpty) {
      return _json({'detail': 'Invalid scale name, board, pass mark or bands'}, 422);
    }
    final bands = <_Row>[];
    for (final b in raw) {
      if (b is! Map) return _json({'detail': 'Invalid grade band'}, 422);
      final lo = b['min_percent'], hi = b['max_percent'], points = b['points'];
      final grade = b['grade']?.toString().trim() ?? '';
      if (lo is! num || hi is! num || !lo.isFinite || !hi.isFinite ||
          lo < 0 || hi > 100 || lo > hi || grade.isEmpty || grade.length > 10 ||
          (points != null && (points is! num || !points.isFinite))) {
        return _json({'detail': 'Invalid grade band'}, 422);
      }
      bands.add({'min_percent': lo, 'max_percent': hi, 'grade': grade, 'points': points});
    }
    bands.sort((a,b) => (a['min_percent'] as num).compareTo(b['min_percent'] as num));
    for (var i=1; i<bands.length; i++) {
      if ((bands[i]['min_percent'] as num) <= (bands[i-1]['max_percent'] as num)) {
        return _json({'detail': 'Grading bands must not overlap'}, 422);
      }
    }
    final result = {
      ...?existing,
      ...body,
      'name': name,
      'pass_percent': pass,
      'bands': bands,
      'is_default': body['is_default'] == true || existing?['is_default'] == true,
      if (existing == null) 'id': ++_qaExtraId
    };
    if (result['is_default'] == true) {
      for (final other in rows) {
        if (other['id'] != result['id']) other['is_default'] = false;
      }
    }
    if (existing == null) {
      rows.add(result);
    } else {
      existing.addAll(result);
    }
    return _json(result, method == 'POST' ? 201 : 200);
  }
  if (path.startsWith('/programmes/') && p.last == 'semesters' && reading) {
    final programme =
        _qaRows('/programmes').where((r) => '${r['id']}' == p[2]).firstOrNull;
    if (programme == null) return unavailable();
    final id = programme['id'] as int;
    final count = int.tryParse('${programme['duration_semesters']}') ?? 0;
    final seeded = id <= 24;
    // Only sample programmes have existing linked cohorts. New records are
    // correctly empty until actual cohort setup is performed.
    return _json([
      for (var i = 1; i <= count; i++)
        {
          'id': id * 100 + i,
          'semester_number': i,
          'is_set_up': seeded,
          'classes': seeded ? [_qaClasses[(id - 1) * 4 + i - 1]] : [],
        }
    ]);
  }
  if (path.startsWith('/saved-reports/') && p.last == 'run' && reading)
    return _qaCsv(['student', 'class'],
        _qaStudents.take(12).map((s) => [s['full_name'], s['class_name']]));
  if (path.startsWith('/hostel/beds/') && method == 'POST') {
    for (final b in _qaRows('/hostel/blocks')) {
      _qaBlock(b);
    }
    final bed = _qaBeds[int.tryParse(p[3])];
    if (bed == null) return unavailable();
    if (p.last == 'vacate') {
      bed.remove('student_id');
      bed.remove('student_name');
      bed['status'] = 'free';
    } else if (p.last == 'allocate') {
      final id = int.tryParse(q['student_id'] ?? '${body['student_id']}');
      if (id == null || !_qaScopedStudentIds.contains(id)) return unavailable();
      bed.addAll(_qaStudentRef(id));
      bed['status'] = 'occupied';
    }
    return _json(bed);
  }
  // Only allow explicit local fixture collections; unknown writes remain blocked.
  if (RegExp(r'^/transport/routes/\d+/stops$').hasMatch(path) ||
      RegExp(r'^/hostel/blocks/\d+/rooms$').hasMatch(path)) {
    if (_qaRows(p[1] == 'transport' ? '/transport/routes' : '/hostel/blocks')
        .any((r) => '${r['id']}' == p[3])) _qaRows(path);
  }
  if (path.startsWith('/hostel/rooms/') && method == 'PATCH') {
    for (final block in _qaRows('/hostel/blocks')) {
      final room = _qaRows('/hostel/blocks/${block['id']}/rooms')
          .where((r) => '${r['id']}' == p.last)
          .firstOrNull;
      if (room != null) {
        room.addAll(body);
        return _json(room);
      }
    }
    return unavailable();
  }
  if (path.endsWith('/trip') &&
      p.length == 5 &&
      p[1] == 'transport' &&
      reading) {
    final route = _qaRows('/transport/routes')
        .where((r) => '${r['id']}' == p[3])
        .firstOrNull;
    if (route == null) return unavailable();
    final direction = q['direction'] ?? 'pickup';
    final riders = [
      for (final rider in (_qaRoute(route)['riders'] as List))
        if (rider['direction'] == 'both' || rider['direction'] == direction)
          {
            ...(rider as Map<String, dynamic>),
            'stop': rider['stop_name'],
            'status': 'unmarked'
          }
    ];
    return _json({
      'date': _date(0),
      'direction': direction,
      'riders': riders,
      'counts': {
        'total': riders.length,
        'boarded': 0,
        'dropped': 0,
        'absent': 0,
        'unmarked': riders.length
      }
    });
  }
  final collectionPaths = [..._qaModuleSeeds.keys, ..._qaExtraRows.keys]
      .toSet()
      .toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  final collection = collectionPaths
      .where((c) => path == c || path.startsWith('$c/'))
      .firstOrNull;
  if (collection == null) return null;
  final rows = _qaRows(collection);
  _Row view(_Row r) => collection == '/transport/routes'
      ? _qaRoute(r)
      : collection == '/hostel/blocks'
          ? _qaBlock(r)
          : r;
  if (path == collection) {
    if (reading)
      return _json(rows
          .where((r) => ['status', 'route_id', 'category', 'student_id']
              .every((k) => q[k] == null || q[k] == 'all' || '${r[k]}' == q[k]))
          .where((r) => collection != '/programmes' || r['is_active'] != false)
          .where((r) =>
              collection != '/inventory/items' ||
              q['low_stock_only'] != 'true' ||
              r['low_stock'] == true)
          .where((r) {
            final search = q['search']?.trim().toLowerCase() ?? '';
            return search.isEmpty ||
                r.values.any((v) => '$v'.toLowerCase().contains(search));
          })
          .map(view)
          .toList());
    if (method == 'POST') {
      final row = {...body, 'id': ++_qaExtraId};
      if (collection == '/inventory/items') {
        final quantity = body['quantity'];
        if (quantity is! num || quantity < 0)
          return _json({'detail': 'Invalid quantity'}, 422);
        row['available'] = quantity;
        row['low_stock'] = quantity < (body['reorder_level'] as num? ?? 0);
      }
      if (collection == '/campus/visitors') {
        if ('${body['visitor_name'] ?? ''}'.trim().isEmpty) {
          return _json({'detail': 'Visitor name is required'}, 422);
        }
        row['status'] = 'in';
        row['check_in'] = DateTime.now().toIso8601String();
        row['check_out'] = null;
      }
      if (body['student_id'] case int id) {
        if (!_qaScopedStudentIds.contains(id)) return unavailable();
        row.addAll(_qaStudentRef(id));
      }
      rows.add(row);
      return _json(view(row), 201);
    }
  } else {
    final tail = path.substring(collection.length + 1).split('/');
    final row = rows.where((r) => '${r['id']}' == tail.first).firstOrNull;
    if (row == null) return unavailable();
    if (tail.length == 1) {
      if (reading) return _json(view(row));
      if (method == 'PUT' || method == 'PATCH') {
        row.addAll(body);
        return _json(view(row));
      }
      if (method == 'DELETE') {
        if (collection == '/inventory/items' &&
            _qaRows('/inventory/issues').any(
                (r) => r['item_id'] == row['id'] && r['status'] == 'issued'))
          return _json({'detail': 'Stock is still out on loan'}, 409);
        rows.remove(row);
        return _json({'ok': true});
      }
    }
    if (tail.length == 2) {
      if (tail.last == 'squad' && method == 'PUT') {
        row.addAll(body);
        final squad = row['squad'];
        if (squad is List)
          row['squad_students'] = [
            for (final id in squad.where(_qaScopedStudentIds.contains))
              _qaStudentRef(id as int)
          ];
        return _json(row);
      }
      if (method == 'POST' &&
          ['approve', 'reject', 'decide', 'check-out', 'return']
              .contains(tail.last)) {
        if (['/attendance/corrections', '/exams/revaluations']
            .contains(collection)) {
          if (row['status'] != 'pending')
            return _json({'detail': 'Already decided'}, 409);
          if (collection == '/attendance/corrections' &&
              tail.last == 'approve') {
            _qaAttendanceOverrides[_qaAttendanceKey(
                    row['student_id'] as int, row['att_date'] as String, 1)] =
                row['new_status'] as String;
          }
          if (collection == '/exams/revaluations' && tail.last == 'decide') {
            final marks = body['new_marks'];
            if (marks is! num ||
                !marks.isFinite ||
                marks < 0 ||
                marks > (row['max_marks'] as num))
              return _json({'detail': 'Invalid corrected marks'}, 422);
            final studentId = row['student_id'] as int;
            final examId = row['exam_id'] as int;
            final subjectId = row['subject_id'] as int;
            _qaGradeOverrides[_qaGradeKey(studentId, examId, subjectId)] =
                marks;
          }
          row['review_note'] = body['note'];
        }
        if (collection == '/campus/visitors' &&
            tail.last == 'check-out' &&
            row['status'] != 'in') {
          return _json({'detail': 'Visitor already signed out'}, 409);
        }
        row.addAll(body);
        row['status'] = {
          'approve': 'approved',
          'reject': 'rejected',
          'decide': 'approved',
          'check-out': 'out',
          'return': 'returned'
        }[tail.last];
        if (tail.last == 'check-out')
          row['check_out'] = DateTime.now().toIso8601String();
        return _json(row);
      }
    }
  }
  return null;
}

final _qaCoreSnapshots = <List<_Row>, String>{};
void _qaCapture(List<_Row> rows) =>
    _qaCoreSnapshots.putIfAbsent(rows, () => jsonEncode(rows));
void _qaResetCore() {
  for (final entry in _qaCoreSnapshots.entries) {
    entry.key
      ..clear()
      ..addAll((jsonDecode(entry.value) as List).cast<_Row>());
  }
  _qaCoreSnapshots.clear();
}

http.Response? _qaCoreMutation(String path, String method, _Row body) {
  final p = path.split('/');
  if (p.length < 2) return null;
  if (p[1] == 'subjects' && (p.length == 2 || p.length == 3)) {
    final id = p.length == 3 ? int.tryParse(p[2]) : null;
    final row = _qaSubjects.where((r) => r['id'] == id).firstOrNull;
    if (p.length == 3 && row == null) return _json({'detail': 'Subject not found'}, 404);
    if (method == 'DELETE' && row != null) {
      final used = <String>[
        if (_qaSlots.any((s) => s['subject_id'] == id)) 'timetable slots',
        if (_qaAssignments.any((a) => a['subject_id'] == id)) 'assignments',
        if ((id ?? 1000) < 1000 && _qaExams.isNotEmpty) 'exam schedules',
        if (_qaBoardGrades.values.any((grades) => grades.any((g) => g['subject_id'] == id))) 'imported exam results',
      ];
      if (used.isNotEmpty) return _json({'detail': 'This subject is still used by ${used.join(', ')}. Remove them first.'}, 409);
      _qaCapture(_qaSubjects);
      _qaSubjects.remove(row);
      return _json({'deleted': true, 'id': id});
    }
    if ((p.length == 2 && method == 'POST') || (row != null && (method == 'PUT' || method == 'PATCH'))) {
      final values = <String, dynamic>{...?row, if (row == null) 'credits': 1, ...body};
      final name = values['name']?.toString().trim() ?? '';
      final code = values['code']?.toString();
      final credits = values['credits'];
      final colorKey = values['color_key'];
      if (colorKey != null && !const {'blue','teal','green','amber','rose','violet','slate'}.contains(colorKey)) return _json({'detail':'Invalid subject color'},422);
      final cls = _qaClasses.where((c) => c['id'] == values['class_id']).firstOrNull;
      final teacher = _qaStaff.where((t) => t['id'] == values['teacher_id']).firstOrNull;
      if (name.isEmpty || name.length > 100 || (code?.length ?? 0) > 30 ||
          credits is! num || !credits.isFinite || credits < 0 || credits > 100 ||
          (values['class_id'] != null && cls == null) || (values['teacher_id'] != null && teacher == null)) {
        return _json({'detail': 'Invalid subject name, credits, class or teacher'}, 422);
      }
      final result = <String,dynamic>{
        'id': row?['id'] ?? ++_qaExtraId, 'name': name, 'code': code,
        'credits': credits, 'class_id': cls?['id'], 'class_name': cls == null ? null : _qaClassLabel(cls),
        'teacher_id': teacher?['id'], 'teacher_name': teacher?['full_name'],
        'syllabus_description': values['syllabus_description'],
        'color_key': colorKey,
      };
      _qaCapture(_qaSubjects);
      if (row == null) _qaSubjects.add(result); else row.addAll(result);
      return _json(result, row == null ? 201 : 200);
    }
    return _json({'detail': 'Unsupported subject operation'}, 405);
  }
  final lists = <String, List<_Row>>{
    'students': _qaStudents,
    'teachers': _qaTeachers,
    'classes': _qaClasses,
    'subjects': _qaSubjects,
    'assignments': _qaAssignments,
    'exams': _qaExams,
    'notices': _qaNotices,
    'events': _qaEvents
  };
  final rows = lists[p[1]];
  if (rows == null) return null;
  if (p.length == 2 && method == 'POST' && p[1] != 'teachers') {
    final id = ++_qaExtraId;
    _Row row;
    if (p[1] == 'students') {
      final email = '${body['email'] ?? ''}',
          name = '${body['full_name'] ?? ''}';
      if (!_qaSafeEmail(email) || name.trim().isEmpty)
        return _json(
            {'detail': 'Use a fictional @example.invalid email and name.'},
            422);
      if (rows.any((s) => s['email'] == email))
        return _json({'detail': 'Sample email already exists'}, 409);
      if (body['parent_email'] != null &&
          !_qaSafeEmail('${body['parent_email']}'))
        return _json({'detail': 'Use fictional parent email.'}, 422);
      row = {
        ..._qaMakeStudent(id, _qaClasses.first),
        'class_id': null,
        'class_name': null,
        'roll_number': null,
        'status': 'registered',
        'dob': body['dob'],
        'gender': body['gender'] ?? 'other',
        'blood_group': body['blood_group'],
        'address': body['address'],
        'shift_id': null,
        'shift_name': null,
        'admission_date': _date(0),
        for (final k in [
          'full_name',
          'email',
          'phone',
          'parent_name',
          'parent_email',
          'parent_phone'
        ])
          k: body[k]
      };
    } else if (p[1] == 'classes') {
      row = {
        'capacity': 32,
        'academic_year_id': 1,
        'campus_id': 1,
        'shift_id': 1,
        'shift_name': 'Morning',
        'section': 'A',
        ...body,
        'id': id
      };
    } else {
      row = {...body, 'id': id};
    }
    _qaCapture(rows);
    rows.add(row);
    return _json(row, 201);
  }
  if (p.length >= 3) {
    final id = int.tryParse(p[2]);
    if (id == null) return null;
    final row = rows.where((r) => r['id'] == id).firstOrNull;
    if (row == null) return _json({'detail': 'Sample record not found'}, 404);
    if (p.length == 4 &&
        p[1] == 'students' &&
        p.last == 'enroll' &&
        method == 'POST') {
      final cls =
          _qaClasses.where((c) => c['id'] == body['class_id']).firstOrNull;
      if (cls == null) return _json({'detail': 'Select sample class'}, 422);
      _qaCapture(rows);
      row.addAll({
        ...body,
        'class_name': _qaClassLabel(cls),
        'status': 'active',
        'shift_id': body['shift_id'] ?? cls['shift_id'],
        'shift_name': body['shift_id'] == null
            ? cls['shift_name']
            : _shifts
                .where((v) => v['id'] == body['shift_id'])
                .firstOrNull?['name']
      });
      return _json(row);
    }
    if (p.length == 3 && (method == 'PUT' || method == 'PATCH')) {
      if (body['email'] != null && !_qaSafeEmail('${body['email']}'))
        return _json({'detail': 'Use fictional email.'}, 422);
      _qaCapture(rows);
      row.addAll({...body}
        ..remove('password')
        ..remove('parent_password')
        ..remove('id'));
      if (row['class_id'] != null && p[1] == 'students') {
        final cls =
            _qaClasses.where((c) => c['id'] == row['class_id']).firstOrNull;
        if (cls != null) row['class_name'] = _qaClassLabel(cls);
        if (body['shift_id'] != null) {
          row['shift_name'] = _shifts
              .where((v) => v['id'] == body['shift_id'])
              .firstOrNull?['name'];
        }
      }
      return _json(row);
    }
    if (p.length == 3 && method == 'DELETE') {
      if (id < 1000 && p[1] != 'students')
        return _json({
          'detail':
              'Seeded linked sample data cannot be removed; create a new record to test deletion.'
        }, 409);
      _qaCapture(rows);
      if (p[1] == 'students') {
        row['status'] = 'archived';
        return _json({'open_invoices': 0});
      }
      rows.remove(row);
      return _json({'ok': true});
    }
  }
  return null;
}

final _qaBoardGrades = <int, List<_Row>>{};
http.Response _qaBoardImport(String path, _Row body) {
  final csv = body['csv'];
  final name = '${body['exam_name'] ?? ''}'.trim();
  if (csv is! String || csv.length > 2 * 1024 * 1024 || name.isEmpty)
    return _json(
        {'detail': 'Choose a fictional CSV and sample exam name'}, 422);
  try {
    final input = _qaCsvRows(csv.replaceFirst('\ufeff', ''));
    if (input.isEmpty) return _json({'detail': 'Empty CSV'}, 422);
    final headers = input.first.map((v) => v.trim()).toList();
    final required = [
      'admission_number',
      'subject',
      'max_marks',
      'marks_obtained'
    ];
    if (headers.toSet().length != headers.length ||
        !required.every(headers.contains))
      return _json({'detail': 'Missing required sample CSV columns'}, 422);
    final sample = <_Row>[], problems = <_Row>[];
    final subjectsSeen = <String>{};
    for (final (i, row) in input.skip(1).indexed) {
      if (row.every((v) => v.trim().isEmpty)) continue;
      String field(String key) {
        final idx = headers.indexOf(key);
        return idx < 0 || idx >= row.length ? '' : row[idx].trim();
      }

      final admission = field('admission_number'),
          sub = field('subject'),
          marks = num.tryParse(field('marks_obtained')),
          max = num.tryParse(field('max_marks'));
      final student = _qaStudents
          .where((s) => s['admission_number'] == admission)
          .firstOrNull;
      if (student == null ||
          sub.isEmpty ||
          marks == null ||
          max == null ||
          !marks.isFinite ||
          !max.isFinite ||
          max <= 0 ||
          marks < 0 ||
          marks > max ||
          row.length != headers.length ||
          !subjectsSeen.add('$admission|${sub.toLowerCase()}')) {
        problems.add({
          'line': i + 2,
          'admission_number': admission,
          'problem': 'Could not match a fictional student or validate marks'
        });
        continue;
      }
      sample.add({
        ..._qaStudentRef(student['id'] as int),
        'admission_number': admission,
        'subject': sub,
        'subject_name': sub,
        'max_marks': max,
        'marks_obtained': marks,
        'grade_letter': _qaMarkLetter(marks * 100 / max),
        'passing_marks': (max * .35).round(),
        'passed': marks / max >= .35
      });
    }
    final existing = _qaExams.where((e) => e['name'] == name).firstOrNull;
    final summary = {
      'lines_read': input.length - 1,
      'would_import': sample.length,
      'students': sample.map((r) => r['student_id']).toSet().length,
      'subjects': sample.map((r) => r['subject']).toSet().length,
      'problems': problems,
      'sample': sample.take(12).toList(),
      'existing_exam_id': existing?['id']
    };
    if (path.endsWith('/preview')) return _json(summary);
    if (!path.endsWith('/import'))
      return _json({'detail': 'Unsupported sample action'}, 403);
    if (problems.isNotEmpty || sample.isEmpty || existing != null)
      return _json(
          {'detail': 'Correct all sample CSV errors before importing'}, 422);
    final id = ++_qaExtraId;
    _qaCapture(_qaExams);
    _qaExams.insert(0, {
      'id': id,
      'name': name,
      'exam_type': 'board',
      'start_date': body['exam_date'] ?? _date(0),
      'end_date': body['exam_date'] ?? _date(0),
      'is_published': true,
      'academic_year_id': 1,
      'description': 'Fictional board import'
    });
    _qaBoardGrades[id] = [
      for (final (index, grade) in sample.indexed)
        {
          ...grade,
          'id': id * 1000 + index,
          'exam_name': name,
          'exam_date': body['exam_date'] ?? _date(0)
        }
    ];
    return _json({...summary, 'rows_imported': sample.length}, 201);
  } catch (_) {
    return _json({'detail': 'Invalid sample CSV'}, 422);
  }
}

http.Response _qaSamplePdf(_Row student, _Row exam) {
  final line = 'Sample report card - ${student['full_name']} - ${exam['name']}';
  final safe = line.replaceAll(RegExp(r'[^a-zA-Z0-9 ._-]'), ' ');
  final stream = 'BT /F1 16 Tf 50 760 Td ($safe) Tj ET';
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Length ${stream.length} >>\nstream\n$stream\nendstream'
  ];
  final pdf = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (final (i, obj) in objects.indexed) {
    offsets.add(pdf.length);
    pdf.write('${i + 1} 0 obj\n$obj\nendobj\n');
  }
  final xref = pdf.length;
  pdf.write('xref\n0 6\n0000000000 65535 f \n');
  for (final offset in offsets)
    pdf.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  pdf.write('trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return http.Response(pdf.toString(), 200,
      headers: {'content-type': 'application/pdf'});
}
