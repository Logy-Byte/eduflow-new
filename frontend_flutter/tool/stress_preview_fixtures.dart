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
      },
];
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
          'period_number': j + 1,
          'start_time': '${_qaId((i.isEven ? 9 : 12) + j, 2)}:00',
          'end_time': '${_qaId((i.isEven ? 9 : 12) + j, 2)}:45',
          'room_number': _qaClasses[i]['room_number'],
          'slot_type': 'regular',
          'shift_id': _qaClasses[i]['shift_id'],
        },
];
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
        'Learning activity',
        'Library bulletin',
        'Sports announcement'
      ][i % 4]} ${_qaId(i + 1, 3)}',
      'content':
          'Fictional announcement for layout testing; no real campus notification.',
      'priority': i % 8 == 0 ? 'urgent' : 'normal',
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
    'designation': 'Principal'
  },
  for (final t in _qaTeachers)
    {
      'id': t['user_id'],
      'user_id': t['user_id'],
      'full_name': t['full_name'],
      'staff_category': 'teaching',
      'designation': t['designation'],
      'shift_id': t['shift_id']
    },
  for (var i = 0; i < 24; i++)
    {
      'id': 500 + i,
      'user_id': 500 + i,
      'full_name': _qaName('Support staff', i + 1),
      'staff_category': 'non_teaching',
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
      'recipient_target': _qaStudents[i]['parent_email'],
      'status': ['sent', 'queued', 'failed'][i % 3],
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
  return [
    for (var i = 1; i <= 150; i++)
      if (DateTime.now().subtract(Duration(days: i)).weekday <= 5)
        {
          'id': id * 1000 + i,
          'student_id': id,
          'class_id': clsId,
          'date': _date(-i),
          'status': (id + i) % 17 == 0
              ? 'absent'
              : (id + i) % 13 == 0
                  ? 'late'
                  : 'present',
          'period_number': 1,
          'remarks': 'Sample attendance'
        }
  ];
}

String _qaTodayStatus(int id) => id % 17 == 0
    ? 'absent'
    : id % 13 == 0
        ? 'late'
        : 'present';
_Row _qaAttendanceSummary(Iterable<_Row> students) {
  final total = students.length,
      absent = students
          .where((s) => _qaTodayStatus(s['id'] as int) == 'absent')
          .length,
      late = students
          .where((s) => _qaTodayStatus(s['id'] as int) == 'late')
          .length;
  final present = total - absent - late;
  return {
    'total': total,
    'present': present,
    'absent': absent,
    'late': late,
    'excused': 0,
    'attendance_rate_percent':
        total == 0 ? 0 : ((present + late) * 100 / total).round()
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

List<_Row> _qaGradeRows(_Row exam, Iterable<_Row> students) {
  final id = exam['id'] as int;
  return [
    for (final s in students)
      for (final sub
          in _qaSubjects.where((sub) => sub['class_id'] == s['class_id']))
        {
          'id': id * 100000000 + (s['id'] as int) * 1000 + (sub['id'] as int),
          'student_id': s['id'],
          'student_name': s['full_name'],
          'exam_schedule_id': id * 1000 + (sub['id'] as int),
          'subject_id': sub['id'],
          'subject_name': sub['name'],
          'exam_name': exam['name'],
          'exam_date': exam['start_date'],
          'marks_obtained':
              79 + ((s['id'] as int) + id + (sub['id'] as int)) % 21,
          'max_marks': 100,
          'passing_marks': 35,
          'grade_letter': 'A',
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
          'created_at': _qaIso(-i)
        }
    ]
  };
}

_Row _qaClassOverview(_Row c) {
  final students =
          _qaScopedStudents.where((v) => v['class_id'] == c['id']).toList(),
      slots = _qaSlots.where((v) => v['class_id'] == c['id']).toList(),
      subjects = _qaSubjects.where((v) => v['class_id'] == c['id']).toList();
  final uids = slots.map((v) => v['teacher_id']).toSet(),
      ids = students.map((v) => v['id']).toSet(),
      logs = [
        for (final s in students) ..._qaStudentAttendance(s['id'] as int)
      ],
      exam = _qaExams[1];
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
    'exams': [
      {
        'exam_name': exam['name'],
        'is_published': true,
        'subjects': [
          for (final sub in subjects)
            {
              'subject_name': sub['name'],
              'max_marks': 100,
              'exam_date': exam['start_date']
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
      for (final (i, s) in students.take(3).indexed)
        {
          'student_name': s['full_name'],
          'obtained': 288 - i * 6,
          'max': 300,
          'percentage': 96 - i * 2
        }
    ],
    'fees':
        _qaFeeSummary(_qaInvoices.where((v) => ids.contains(v['student_id']))),
    'attendance': {
      ..._attendanceRollup(logs),
      'recent_dates': [
        for (var i = 1; i <= 28; i++)
          if (DateTime.now().subtract(Duration(days: i)).weekday <= 5)
            {
              'date': _date(-i),
              'present': students
                  .where(
                      (s) => _qaTodayStatus((s['id'] as int) + i) == 'present')
                  .length,
              'absent': students
                  .where(
                      (s) => _qaTodayStatus((s['id'] as int) + i) == 'absent')
                  .length,
              'late': students
                  .where((s) => _qaTodayStatus((s['id'] as int) + i) == 'late')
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
      if (!_qaSafeEmail(email) ||
          (guardian.isNotEmpty && !_qaSafeEmail(guardian)))
        return _json({
          'detail': 'Preview accepts fictional @example.invalid emails only.'
        }, 422);
      if (name.isEmpty || emails.contains(email.toLowerCase())) {
        skipped++;
        continue;
      }
      final clsName = v['class_name'] ?? '',
          cls = _qaClasses
              .where((c) => _qaClassLabel(c) == clsName || c['name'] == clsName)
              .firstOrNull;
      if (cls == null) {
        skipped++;
        continue;
      }
      final id = 1000 + _qaStudents.length + staged.length;
      staged.add(_qaMakeStudent(id, cls, {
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

http.Response _qaCreateFaculty(_Row body) {
  if (_role != 'owner' && _role != 'platform')
    return _json({'detail': 'Owner access required'}, 403);
  final name = '${body['full_name'] ?? ''}'.trim(),
      email = '${body['email'] ?? ''}'.trim().toLowerCase(),
      pwd = '${body['password'] ?? ''}';
  if (name.isEmpty || !_qaSafeEmail(email) || pwd.length < 8)
    return _json({'detail': 'Use a sample email and valid field values.'}, 422);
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
    'shift_id': 1,
    'shift_name': 'Morning',
    'department_id': 1,
    'department_name': 'STEM',
    'employment_type': 'permanent',
    'joining_date': _date(0),
    'max_weekly_hours': 24.0,
    'hourly_rate': 0.0
  };
  final staff = _qaStaff; // Seed before appending the imported row.
  _qaTeachers.add(t);
  staff.add({
    'id': uid,
    'user_id': uid,
    'full_name': name,
    'staff_category': 'teaching',
    'designation': t['designation']
  });
  return _json(t, 201);
}

Future<http.Response> _stressRequest(http.Request req) async {
  final path = req.url.path.replaceFirst(RegExp(r'^/api'), ''),
      q = req.url.queryParameters;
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
  if (req.method != 'GET')
    return _json({
      'detail':
          'Private QA preview: fictional CSV imports and clock simulation only; other writes disabled.'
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
          scopedClassIds.contains(v['class_id']))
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
          .toList());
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
          {
            'id': s['id'],
            'student_id': s['id'],
            'student_name': s['full_name'],
            'class_id': s['class_id'],
            'date': q['date'] ?? _date(0),
            'status': _qaTodayStatus(s['id'] as int),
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
      return _json(_family
          ? _qaBookIssues
              .where((i) => _qaScopedStudentIds.contains(i['student_id']))
              .toList()
          : _qaBookIssues);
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
      return _json({
        'allowed': {},
        'currency': 'INR',
        'timezone': 'Asia/Kolkata',
        'institution_type': 'k12_school'
      });
    case '/notification-matrix':
      return _json({
        'actions': [
          for (final key in [
            'attendance',
            'assignment',
            'exam',
            'fees',
            'notice',
            'events'
          ])
            {
              'key': key,
              'label': 'Sample $key notification',
              'enabled': true,
              'template': 'qa_$key',
              'template_configured': true
            }
        ],
        'missing_templates': []
      });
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
        for (final sub in filterClass(_qaSubjects))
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
    if (parts.last == 'grades')
      return _json(
          exam['is_published'] == true ? _qaGradeRows(exam, students) : []);
    if (parts.last == 'results') {
      final totals = <dynamic, int>{};
      final maxScores = <dynamic, int>{};
      if (exam['is_published'] == true) {
        for (final grade in _qaGradeRows(exam, students)) {
          totals.update(
              grade['student_id'], (v) => v + (grade['marks_obtained'] as int),
              ifAbsent: () => grade['marks_obtained'] as int);
          maxScores.update(
              grade['student_id'], (v) => v + (grade['max_marks'] as int),
              ifAbsent: () => grade['max_marks'] as int);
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
              'overall_grade': 'A',
              'result': 'PASS'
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
