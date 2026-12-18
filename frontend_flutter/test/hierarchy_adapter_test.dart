import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/hierarchy_adapter.dart';
import 'package:eduflow_app/core/tier_theme.dart';

void main() {
  group('HierarchyAdapter wing classification', () {
    test(
        'classifies Primary, Secondary and Higher Ed grades without misreading 10/11/12',
        () {
      expect(
        HierarchyAdapter.classifyClassWing({'name': 'Grade 1', 'section': 'A'}),
        AcademicWing.primary,
      );
      expect(
        HierarchyAdapter.classifyClassWing({'name': 'Class 5', 'section': 'B'}),
        AcademicWing.primary,
      );
      expect(
        HierarchyAdapter.classifyClassWing({'name': 'Nursery', 'section': 'A'}),
        AcademicWing.primary,
      );
      expect(
        HierarchyAdapter.classifyClassWing({'name': 'Grade 6', 'section': 'A'}),
        AcademicWing.secondary,
      );
      expect(
        HierarchyAdapter.classifyClassWing(
            {'name': 'Grade 10', 'section': 'C'}),
        AcademicWing.secondary,
      );
      expect(
        HierarchyAdapter.classifyClassWing(
            {'name': 'Grade 11', 'section': 'A'}),
        AcademicWing.higherEd,
      );
      expect(
        HierarchyAdapter.classifyClassWing(
            {'name': 'Class 12 Science', 'section': 'A'}),
        AcademicWing.higherEd,
      );
      expect(
        HierarchyAdapter.classifyClassWing(
            {'name': '+2 Commerce', 'section': 'B'}),
        AcademicWing.higherEd,
      );
      expect(
        HierarchyAdapter.classifyClassWing(
          {'name': 'Semester 3 CS', 'section': 'A'},
          institutionType: 'college',
        ),
        AcademicWing.higherEd,
      );
    });

    test('detects academic streams cleanly', () {
      expect(
        HierarchyAdapter.detectAcademicStream(
            {'name': 'Class 11 Science', 'section': 'A'}),
        'Science',
      );
      expect(
        HierarchyAdapter.detectAcademicStream(
            {'name': 'Grade 12', 'section': 'Commerce'}),
        'Commerce',
      );
      expect(
        HierarchyAdapter.detectAcademicStream(
            {'name': 'Grade 8', 'section': 'A'}),
        isNull,
      );
    });
  });

  group('HierarchyAdapter cross-administrative faculty & substitution', () {
    final classes = [
      {'id': 1, 'name': 'Grade 5', 'section': 'A', 'capacity': 35},
      {'id': 2, 'name': 'Grade 6', 'section': 'B', 'capacity': 40},
      {'id': 3, 'name': 'Grade 11 Science', 'section': 'A', 'capacity': 45},
    ];

    final teachers = [
      {
        'id': 10,
        'user_id': 100,
        'full_name': 'Dr. Priya Nair',
        'email': 'priya@eduflow.test',
        'department_name': 'Mathematics',
        'designation': 'Senior Lecturer',
        'employee_code': 'EMP-100',
        'qualification': 'Ph.D',
        'specialization': 'Calculus',
        'employment_type': 'permanent',
        'max_weekly_hours': 24.0,
        'hourly_rate': 0.0,
      },
      {
        'id': 11,
        'user_id': 101,
        'full_name': 'Prof. Arjun Rao',
        'email': 'arjun@eduflow.test',
        'department_name': 'Mathematics',
        'designation': 'Visiting Lecturer',
        'employee_code': 'EMP-101',
        'qualification': 'M.Sc',
        'specialization': 'Algebra',
        'employment_type': 'visiting_lecturer',
        'max_weekly_hours': 20.0,
        'hourly_rate': 800.0,
      },
      {
        'id': 12,
        'user_id': 102,
        'full_name': 'Ms. Elena Gomez',
        'email': 'elena@eduflow.test',
        'department_name': 'Science',
        'designation': 'Physics Teacher',
        'employee_code': 'EMP-102',
        'qualification': 'M.Sc',
        'specialization': 'Physics',
        'employment_type': 'permanent',
        'max_weekly_hours': 24.0,
        'hourly_rate': 0.0,
      },
    ];

    final timetable = [
      {
        'id': 1,
        'class_id': 1,
        'subject_id': 50,
        'subject_name': 'Mathematics',
        'teacher_id': 100,
        'teacher_name': 'Dr. Priya Nair',
        'day_of_week': 0,
        'period_number': 1,
        'start_time': '09:00',
        'end_time': '09:45',
      },
      {
        'id': 2,
        'class_id': 2,
        'subject_id': 51,
        'subject_name': 'Mathematics',
        'teacher_id': 100,
        'teacher_name': 'Dr. Priya Nair',
        'day_of_week': 0,
        'period_number': 2,
        'start_time': '10:00',
        'end_time': '10:45',
      },
      {
        'id': 3,
        'class_id': 3,
        'subject_id': 52,
        'subject_name': 'Physics',
        'teacher_id': 102,
        'teacher_name': 'Ms. Elena Gomez',
        'day_of_week': 0,
        'period_number': 1,
        'start_time': '09:15',
        'end_time': '10:00',
      },
    ];

    test('identifies cross-wing lecturers across Primary & Secondary wings',
        () {
      final profiles = HierarchyAdapter.buildCrossWingFaculty(
        teachers: teachers,
        classes: classes,
        timetableSlots: timetable,
      );

      final priya = profiles.firstWhere((p) => p.userId == 100);
      final elena = profiles.firstWhere((p) => p.userId == 102);

      expect(priya.isCrossAdministrative, isTrue);
      expect(priya.wingsTaught,
          containsAll([AcademicWing.primary, AcademicWing.secondary]));
      expect(priya.weeklyHoursScheduled, 1.5);

      expect(elena.isCrossAdministrative, isFalse);
      expect(elena.wingsTaught, {AcademicWing.higherEd});
    });

    test(
        'finds conflict-free substitute teachers and ranks department matches first',
        () {
      final profiles = HierarchyAdapter.buildCrossWingFaculty(
        teachers: teachers,
        classes: classes,
        timetableSlots: timetable,
      );

      final candidates = HierarchyAdapter.findSubstituteCandidates(
        allFaculty: profiles,
        allTimetableSlots: timetable,
        absentTeacherUserId: 100,
        dayOfWeek: 0,
        startTime: '09:00',
        endTime: '09:45',
        subjectName: 'Mathematics',
        departmentName: 'Mathematics',
      );

      expect(candidates.length, 2);
      expect(candidates.first.profile.userId, 101);
      expect(candidates.first.isFree, isTrue);
      expect(candidates.last.profile.userId, 102);
      expect(candidates.last.isFree, isFalse);
    });

    test(
        'computes itemized TDS, PF & PT payroll preview and verifiable credential serial',
        () {
      final profiles = HierarchyAdapter.buildCrossWingFaculty(
        teachers: teachers,
        classes: classes,
        timetableSlots: timetable,
      );
      final permanent = profiles.firstWhere((p) => p.userId == 100);
      final permPay = HierarchyAdapter.computePayrollPreview(permanent);
      expect(permPay.grossMonthly, 62000);
      expect(permPay.tdsDeduction, 3100);
      expect(permPay.pfDeduction, 1860);
      expect(permPay.professionalTax, 200);
      expect(permPay.taxDeduction, 5160);
      expect(permPay.netPay, 56840);

      final visiting = profiles.firstWhere((p) => p.userId == 101);
      final visPay = HierarchyAdapter.computePayrollPreview(visiting);
      expect(visPay.grossMonthly, greaterThan(0));
      expect(visPay.pfDeduction, 0.0);
      expect(visPay.netPay, lessThan(visPay.grossMonthly));

      final serial = HierarchyAdapter.generateCredentialSerial(
        orgSlug: 'greenwood',
        admissionOrRoll: 'ADM-0042',
        kind: 'TC',
      );
      expect(serial, 'EDU-GREENW-TC-2026-ADM0042');
    });

    test('computes live period alerts and student transcript summaries', () {
      // Monday 2026-12-14 at 09:15 -> Period 1 (09:00-09:45) is LIVE NOW
      final liveAlert = HierarchyAdapter.findActiveOrNextPeriod(
        timetable,
        now: DateTime(2026, 12, 14, 9, 15),
      );
      expect(liveAlert, isNotNull);
      expect(liveAlert!.isLiveNow, isTrue);
      expect(liveAlert.minutesDelta, 30);
      expect(liveAlert.headline, contains('LIVE NOW'));

      // Monday at 09:50 on Dr. Priya Nair's classes -> Period 2 (10:00-10:45) is UP NEXT IN 10M
      final nextAlert = HierarchyAdapter.findActiveOrNextPeriod(
        timetable.where((s) => s['teacher_id'] == 100).toList(),
        now: DateTime(2026, 12, 14, 9, 50),
      );
      expect(nextAlert, isNotNull);
      expect(nextAlert!.isLiveNow, isFalse);
      expect(nextAlert.headline, contains('UP NEXT IN 10M'));

      final transcript = HierarchyAdapter.buildStudentTranscriptSummary([
        {'subject_name': 'Math', 'marks_obtained': 92},
        {'subject_name': 'Physics', 'marks_obtained': 84},
      ]);
      expect(transcript['subject_count'], 2);
      expect(transcript['average_marks'], 88.0);
      expect(transcript['overall_grade'], 'A');

      final emptyTranscript =
          HierarchyAdapter.buildStudentTranscriptSummary(const []);
      expect(emptyTranscript['overall_grade'], 'N/A');
    });
  });
}
