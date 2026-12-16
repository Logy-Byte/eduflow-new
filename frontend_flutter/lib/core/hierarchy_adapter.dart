import 'tier_theme.dart';

class ClassWingInfo {
  final int id;
  final String name;
  final String section;
  final AcademicWing wing;
  final String? stream;
  final String? shiftName;
  final int capacity;
  final int? classTeacherId;

  const ClassWingInfo({
    required this.id,
    required this.name,
    required this.section,
    required this.wing,
    this.stream,
    this.shiftName,
    required this.capacity,
    this.classTeacherId,
  });

  String get displayName => section.isEmpty ? name : '$name - $section';
}

class WingLeadershipSummary {
  final AcademicWing wing;
  final int classCount;
  final int studentCount;
  final int facultyCount;
  final int examCount;
  final int slotCount;
  final List<ClassWingInfo> classes;

  const WingLeadershipSummary({
    required this.wing,
    required this.classCount,
    required this.studentCount,
    required this.facultyCount,
    required this.examCount,
    required this.slotCount,
    required this.classes,
  });
}

class FacultyClassAssignment {
  final int? classId;
  final String className;
  final String section;
  final AcademicWing wing;
  final String subjectName;
  final int periodsPerWeek;

  const FacultyClassAssignment({
    required this.classId,
    required this.className,
    required this.section,
    required this.wing,
    required this.subjectName,
    required this.periodsPerWeek,
  });

  String get label => section.isEmpty ? className : '$className $section';
}

class FacultyCrossWingProfile {
  final int profileId;
  final int userId;
  final String fullName;
  final String email;
  final String? phone;
  final String employeeCode;
  final String designation;
  final String departmentName;
  final String qualification;
  final String specialization;
  final String employmentType;
  final double weeklyHoursScheduled;
  final double maxWeeklyHours;
  final double utilizationPct;
  final bool isOverloaded;
  final double hourlyRate;
  final double estimatedWeeklyCompensation;
  final List<FacultyClassAssignment> assignments;
  final Set<AcademicWing> wingsTaught;
  final bool isCrossAdministrative;
  final List<String> subjectNames;
  final List<Map<String, dynamic>> rawSlots;

  const FacultyCrossWingProfile({
    required this.profileId,
    required this.userId,
    required this.fullName,
    required this.email,
    this.phone,
    required this.employeeCode,
    required this.designation,
    required this.departmentName,
    required this.qualification,
    required this.specialization,
    required this.employmentType,
    required this.weeklyHoursScheduled,
    required this.maxWeeklyHours,
    required this.utilizationPct,
    required this.isOverloaded,
    required this.hourlyRate,
    required this.estimatedWeeklyCompensation,
    required this.assignments,
    required this.wingsTaught,
    required this.isCrossAdministrative,
    required this.subjectNames,
    required this.rawSlots,
  });
}

class SubstituteCandidate {
  final FacultyCrossWingProfile profile;
  final bool isFree;
  final double remainingWeeklyHours;
  final int matchScore;
  final String matchReason;

  const SubstituteCandidate({
    required this.profile,
    required this.isFree,
    required this.remainingWeeklyHours,
    required this.matchScore,
    required this.matchReason,
  });
}

class PayrollPreview {
  final FacultyCrossWingProfile profile;
  final double grossMonthly;
  final double basicPay;
  final double hra;
  final double allowances;
  final double tdsDeduction;
  final double pfDeduction;
  final double professionalTax;
  final double taxDeduction;
  final double netPay;
  final String payBasisLabel;

  const PayrollPreview({
    required this.profile,
    required this.grossMonthly,
    required this.basicPay,
    required this.hra,
    required this.allowances,
    required this.tdsDeduction,
    required this.pfDeduction,
    required this.professionalTax,
    required this.taxDeduction,
    required this.netPay,
    required this.payBasisLabel,
  });
}

class PeriodAlertStatus {
  final Map<String, dynamic> slot;
  final bool isLiveNow;
  final int minutesDelta;
  final String headline;
  final String detail;

  const PeriodAlertStatus({
    required this.slot,
    required this.isLiveNow,
    required this.minutesDelta,
    required this.headline,
    required this.detail,
  });
}

/// Pure client-side domain adapter projecting flat FastAPI entities into
/// EduFlow's 8-tier academic hierarchy without any backend or DB modifications.
class HierarchyAdapter {
  static final RegExp _gradeNumberPattern = RegExp(
    r'(?:^|[^a-z0-9])(?:grade|class|std|standard|level)?\s*(1[0-2]|[1-9])(?:st|nd|rd|th)?(?=$|[^0-9])',
    caseSensitive: false,
  );

  static const List<String> departmentTrackFilters = [
    'All Faculty',
    'Cross-Wing Lecturers',
    'Mathematics',
    'English & Humanities',
    'Science & Chemistry',
    'Computer Science',
  ];

  static int? asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim());
    return null;
  }

  static double asDouble(dynamic v, [double fallback = 0.0]) {
    if (v is double) return v;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim()) ?? fallback;
    return fallback;
  }

  static String asStr(dynamic v, [String fallback = '']) {
    if (v == null) return fallback;
    final s = v.toString().trim();
    return s.isEmpty ? fallback : s;
  }

  /// Classifies a SchoolClass record into Primary (1–5), Secondary (6–10),
  /// or College / Higher Ed (11–12+).
  static AcademicWing classifyClassWing(
    Map<String, dynamic> cls, {
    String? institutionType,
  }) {
    final name = asStr(cls['name']).toLowerCase();
    final section = asStr(cls['section']).toLowerCase();
    final combined = '$name $section'.trim();

    if (combined.contains('nursery') ||
        combined.contains('kindergarten') ||
        RegExp(r'\b(lkg|ukg|kg|prep)\b').hasMatch(combined) ||
        combined.contains('primary') ||
        combined.contains('junior')) {
      return AcademicWing.primary;
    }

    if (combined.contains('secondary') || combined.contains('middle')) {
      return AcademicWing.secondary;
    }

    if (combined.contains('+1') ||
        combined.contains('+2') ||
        combined.contains('intermediate') ||
        combined.contains('higher ed') ||
        combined.contains('college') ||
        combined.contains('university') ||
        RegExp(r'\b(b\.?tech|b\.?sc|b\.?com|b\.?a|bba|bca|mba|m\.?sc|sem|semester)\b')
            .hasMatch(combined)) {
      return AcademicWing.higherEd;
    }

    final match = _gradeNumberPattern.firstMatch(name);
    if (match != null) {
      final gradeNum = int.tryParse(match.group(1) ?? '');
      if (gradeNum != null) {
        if (gradeNum >= 1 && gradeNum <= 5) return AcademicWing.primary;
        if (gradeNum >= 6 && gradeNum <= 10) return AcademicWing.secondary;
        if (gradeNum >= 11 && gradeNum <= 12) return AcademicWing.higherEd;
      }
    }

    if (combined.contains('senior') ||
        combined.contains('science') ||
        combined.contains('commerce') ||
        combined.contains('arts') ||
        combined.contains('humanities')) {
      return AcademicWing.higherEd;
    }

    final inst = (institutionType ?? '').toLowerCase().trim();
    if (inst == 'college' || inst == 'university') {
      return AcademicWing.higherEd;
    }

    return AcademicWing.secondary;
  }

  static String? detectAcademicStream(Map<String, dynamic> cls) {
    final combined =
        '${asStr(cls['name'])} ${asStr(cls['section'])}'.toLowerCase();
    if (combined.contains('science') ||
        combined.contains('pcm') ||
        combined.contains('pcb')) {
      return 'Science';
    }
    if (combined.contains('commerce') || combined.contains('account')) {
      return 'Commerce';
    }
    if (combined.contains('arts') || combined.contains('humanities')) {
      return 'Arts';
    }
    if (combined.contains('computer') ||
        combined.contains('cse') ||
        combined.contains('tech')) {
      return 'Technology';
    }
    return null;
  }

  static ClassWingInfo toClassWingInfo(
    Map<String, dynamic> raw, {
    String? institutionType,
  }) {
    return ClassWingInfo(
      id: asInt(raw['id']) ?? 0,
      name: asStr(raw['name'], 'Class'),
      section: asStr(raw['section']),
      wing: classifyClassWing(raw, institutionType: institutionType),
      stream: detectAcademicStream(raw),
      shiftName: raw['shift_name']?.toString(),
      capacity: asInt(raw['capacity']) ?? 40,
      classTeacherId: asInt(raw['class_teacher_id']),
    );
  }

  static List<WingLeadershipSummary> buildWingSummaries({
    required List<dynamic> classes,
    required List<dynamic> students,
    required List<FacultyCrossWingProfile> faculty,
    List<dynamic> exams = const [],
    List<dynamic> timetableSlots = const [],
    String? institutionType,
  }) {
    final classMap = <int, ClassWingInfo>{};
    final wingClasses = <AcademicWing, List<ClassWingInfo>>{
      for (final w in AcademicWing.operationalWings) w: [],
    };

    for (final item in classes) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final info = toClassWingInfo(map, institutionType: institutionType);
      classMap[info.id] = info;
      wingClasses[info.wing]?.add(info);
    }

    final studentCounts = <AcademicWing, int>{
      for (final w in AcademicWing.operationalWings) w: 0,
    };
    for (final s in students) {
      if (s is! Map) continue;
      final cid = asInt(s['class_id']);
      final info = cid != null ? classMap[cid] : null;
      final wing = info?.wing ??
          classifyClassWing(
            {'name': s['class_name'] ?? ''},
            institutionType: institutionType,
          );
      studentCounts[wing] = (studentCounts[wing] ?? 0) + 1;
    }

    final slotCounts = <AcademicWing, int>{
      for (final w in AcademicWing.operationalWings) w: 0,
    };
    for (final slot in timetableSlots) {
      if (slot is! Map) continue;
      final cid = asInt(slot['class_id']);
      final info = cid != null ? classMap[cid] : null;
      if (info != null) {
        slotCounts[info.wing] = (slotCounts[info.wing] ?? 0) + 1;
      }
    }

    return AcademicWing.operationalWings.map((w) {
      final clsList = wingClasses[w] ?? const <ClassWingInfo>[];
      final clsIds = clsList.map((c) => c.id).toSet();
      final facCount = faculty.where((f) {
        if (f.wingsTaught.contains(w)) return true;
        return clsList.any((c) => c.classTeacherId == f.userId);
      }).length;

      final examCount = exams.length;
      final fallbackFacultyCount = clsIds.isEmpty ? 0 : facCount;

      return WingLeadershipSummary(
        wing: w,
        classCount: clsList.length,
        studentCount: studentCounts[w] ?? 0,
        facultyCount: fallbackFacultyCount,
        examCount: examCount,
        slotCount: slotCounts[w] ?? 0,
        classes: clsList,
      );
    }).toList();
  }

  /// Parses HH:MM (or "09:00 AM") into minutes since midnight.
  static int? parseMinutes(String value) {
    final trimmed = value.trim().toUpperCase();
    if (trimmed.isEmpty) return null;
    final isPm = trimmed.endsWith('PM');
    final isAm = trimmed.endsWith('AM');
    final clean = trimmed.replaceAll('AM', '').replaceAll('PM', '').trim();
    final parts = clean.split(':');
    if (parts.length != 2) return null;
    var h = int.tryParse(parts[0].trim());
    final m = int.tryParse(parts[1].trim());
    if (h == null || m == null || m < 0 || m > 59 || h < 0 || h > 23) {
      return null;
    }
    if (isPm && h < 12) h += 12;
    if (isAm && h == 12) h = 0;
    return h * 60 + m;
  }

  static double slotDurationHours(String start, String end) {
    final s = parseMinutes(start);
    final e = parseMinutes(end);
    if (s == null || e == null || e <= s) return 0.75;
    return (e - s) / 60.0;
  }

  static bool timesOverlap(String s1, String e1, String s2, String e2) {
    final a1 = parseMinutes(s1);
    final b1 = parseMinutes(e1);
    final a2 = parseMinutes(s2);
    final b2 = parseMinutes(e2);
    if (a1 == null || b1 == null || a2 == null || b2 == null) {
      return s1.trim() == s2.trim();
    }
    return (a1 > a2 ? a1 : a2) < (b1 < b2 ? b1 : b2);
  }

  /// Evaluates live clock time against scheduled timetable slots for today
  /// to compute the active or next upcoming Period Alert banner.
  static PeriodAlertStatus? findActiveOrNextPeriod(
    List<dynamic> allSlots, {
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    // Monday=1..Saturday=6 -> 0..5; Sunday=7 -> preview Monday(0)
    final targetDay = clock.weekday >= 1 && clock.weekday <= 6
        ? clock.weekday - 1
        : 0;
    final nowMinutes = clock.hour * 60 + clock.minute;

    final todaySlots = allSlots
        .whereType<Map>()
        .where((s) => asInt(s['day_of_week']) == targetDay)
        .map((s) => Map<String, dynamic>.from(s))
        .toList();
    if (todaySlots.isEmpty) return null;

    todaySlots.sort((a, b) {
      final am = parseMinutes(asStr(a['start_time'])) ?? 0;
      final bm = parseMinutes(asStr(b['start_time'])) ?? 0;
      return am.compareTo(bm);
    });

    if (clock.weekday >= 1 && clock.weekday <= 6) {
      for (final slot in todaySlots) {
        final s = parseMinutes(asStr(slot['start_time']));
        final e = parseMinutes(asStr(slot['end_time']));
        if (s != null && e != null && nowMinutes >= s && nowMinutes < e) {
          final remaining = e - nowMinutes;
          return PeriodAlertStatus(
            slot: slot,
            isLiveNow: true,
            minutesDelta: remaining,
            headline: 'LIVE NOW · Period ${slot['period_number'] ?? ''}',
            detail:
                '${slot['subject_name'] ?? 'Lecture'} (${slot['start_time']}–${slot['end_time']}) · ${remaining}m remaining · ${slot['room_number'] != null ? 'Room ${slot['room_number']}' : 'Assigned Room'}',
          );
        }
      }
      for (final slot in todaySlots) {
        final s = parseMinutes(asStr(slot['start_time']));
        if (s != null && s > nowMinutes) {
          final startsIn = s - nowMinutes;
          return PeriodAlertStatus(
            slot: slot,
            isLiveNow: false,
            minutesDelta: startsIn,
            headline: 'UP NEXT IN ${startsIn}M · Period ${slot['period_number'] ?? ''}',
            detail:
                '${slot['subject_name'] ?? 'Lecture'} at ${slot['start_time']} · ${slot['teacher_name'] ?? 'Faculty'} · ${slot['room_number'] != null ? 'Room ${slot['room_number']}' : 'Room TBD'}',
          );
        }
      }
    }

    final first = todaySlots.first;
    return PeriodAlertStatus(
      slot: first,
      isLiveNow: false,
      minutesDelta: 0,
      headline: 'NEXT SCHEDULED SESSION · Period ${first['period_number'] ?? ''}',
      detail:
          '${first['subject_name'] ?? 'Lecture'} (${first['start_time']}–${first['end_time']}) · ${first['teacher_name'] ?? 'Faculty'}',
    );
  }

  /// Aggregates Teachers + Timetable Slots + Subjects + Classes + Workload into
  /// Tier-4 Cross-Administrative Teaching profiles.
  static List<FacultyCrossWingProfile> buildCrossWingFaculty({
    required List<dynamic> teachers,
    List<dynamic> classes = const [],
    List<dynamic> subjects = const [],
    List<dynamic> timetableSlots = const [],
    List<dynamic> workload = const [],
    String? institutionType,
  }) {
    final classMap = <int, ClassWingInfo>{};
    for (final c in classes) {
      if (c is! Map) continue;
      final info = toClassWingInfo(
        Map<String, dynamic>.from(c),
        institutionType: institutionType,
      );
      classMap[info.id] = info;
    }

    final workloadByUserId = <int, Map<String, dynamic>>{};
    for (final w in workload) {
      if (w is! Map) continue;
      final wm = Map<String, dynamic>.from(w);
      final tid = asInt(wm['teacher_id']);
      if (tid != null) workloadByUserId[tid] = wm;
    }

    final slotsByUserId = <int, List<Map<String, dynamic>>>{};
    for (final sl in timetableSlots) {
      if (sl is! Map) continue;
      final sm = Map<String, dynamic>.from(sl);
      final tid = asInt(sm['teacher_id']);
      if (tid != null) slotsByUserId.putIfAbsent(tid, () => []).add(sm);
    }

    final subjectsByUserId = <int, List<Map<String, dynamic>>>{};
    for (final sub in subjects) {
      if (sub is! Map) continue;
      final sm = Map<String, dynamic>.from(sub);
      final tid = asInt(sm['teacher_id']);
      if (tid != null) subjectsByUserId.putIfAbsent(tid, () => []).add(sm);
    }

    final profiles = <FacultyCrossWingProfile>[];

    for (final t in teachers) {
      if (t is! Map) continue;
      final tm = Map<String, dynamic>.from(t);
      final profileId = asInt(tm['id']) ?? 0;
      final userId = asInt(tm['user_id']) ?? profileId;
      final tSlots = slotsByUserId[userId] ?? const <Map<String, dynamic>>[];
      final tSubjects =
          subjectsByUserId[userId] ?? const <Map<String, dynamic>>[];
      final wData = workloadByUserId[userId];

      final grouped = <String, FacultyClassAssignment>{};
      final subjectNameSet = <String>{};
      final wings = <AcademicWing>{};

      for (final slot in tSlots) {
        final cid = asInt(slot['class_id']);
        final clsInfo = cid != null ? classMap[cid] : null;
        final wing = clsInfo?.wing ??
            classifyClassWing(
              {'name': slot['class_name'] ?? ''},
              institutionType: institutionType,
            );
        final subName = asStr(slot['subject_name'], 'Scheduled Lecture');
        subjectNameSet.add(subName);
        if (clsInfo != null) wings.add(clsInfo.wing);

        final key = '${cid ?? 0}::$subName';
        final existing = grouped[key];
        grouped[key] = FacultyClassAssignment(
          classId: cid,
          className:
              clsInfo?.name ?? asStr(slot['class_name'], 'Class ${cid ?? ''}'),
          section: clsInfo?.section ?? '',
          wing: clsInfo?.wing ?? wing,
          subjectName: subName,
          periodsPerWeek: (existing?.periodsPerWeek ?? 0) + 1,
        );
      }

      for (final sub in tSubjects) {
        final subName = asStr(sub['name'], 'Subject');
        subjectNameSet.add(subName);
        final cid = asInt(sub['class_id']);
        final clsInfo = cid != null ? classMap[cid] : null;
        if (clsInfo != null) {
          wings.add(clsInfo.wing);
          final key = '$cid::$subName';
          if (!grouped.containsKey(key)) {
            grouped[key] = FacultyClassAssignment(
              classId: cid,
              className: clsInfo.name,
              section: clsInfo.section,
              wing: clsInfo.wing,
              subjectName: subName,
              periodsPerWeek: 0,
            );
          }
        }
      }

      for (final clsInfo in classMap.values) {
        if (clsInfo.classTeacherId == userId) {
          wings.add(clsInfo.wing);
          final key = '${clsInfo.id}::Class Advisor';
          if (!grouped.values.any((a) => a.classId == clsInfo.id)) {
            grouped[key] = FacultyClassAssignment(
              classId: clsInfo.id,
              className: clsInfo.name,
              section: clsInfo.section,
              wing: clsInfo.wing,
              subjectName: 'Class Teacher',
              periodsPerWeek: 0,
            );
          }
        }
      }

      final computedHours = tSlots.fold<double>(
        0.0,
        (sum, s) =>
            sum +
            slotDurationHours(asStr(s['start_time']), asStr(s['end_time'])),
      );
      final weeklyHours = wData != null
          ? asDouble(wData['weekly_hours_scheduled'], computedHours)
          : computedHours;
      final maxHours = asDouble(
        wData?['max_weekly_hours'] ?? tm['max_weekly_hours'],
        24.0,
      );
      final utilization = wData != null
          ? asDouble(
              wData['utilization_pct'],
              maxHours > 0 ? (weeklyHours / maxHours) * 100.0 : 0.0,
            )
          : (maxHours > 0 ? (weeklyHours / maxHours) * 100.0 : 0.0);
      final hourlyRate = asDouble(
        wData?['hourly_rate'] ?? tm['hourly_rate'],
        0.0,
      );
      final estComp = wData?['estimated_weekly_compensation'] != null
          ? asDouble(wData!['estimated_weekly_compensation'])
          : weeklyHours * hourlyRate;

      final distinctClassCount =
          grouped.values.map((e) => e.classId).whereType<int>().toSet().length;
      final isCrossAdmin = wings.length > 1 || distinctClassCount >= 3;

      profiles.add(
        FacultyCrossWingProfile(
          profileId: profileId,
          userId: userId,
          fullName: asStr(tm['full_name'], 'Faculty Member'),
          email: asStr(tm['email']),
          phone: tm['phone']?.toString(),
          employeeCode: asStr(tm['employee_code'], 'EMP-$profileId'),
          designation: asStr(tm['designation'], 'Faculty Member'),
          departmentName: asStr(tm['department_name'], 'General'),
          qualification: asStr(tm['qualification'], 'Graduate'),
          specialization: asStr(tm['specialization'], ''),
          employmentType: asStr(tm['employment_type'], 'permanent'),
          weeklyHoursScheduled: double.parse(weeklyHours.toStringAsFixed(1)),
          maxWeeklyHours: maxHours,
          utilizationPct: double.parse(utilization.toStringAsFixed(1)),
          isOverloaded:
              (wData?['is_overloaded'] == true) || weeklyHours > maxHours,
          hourlyRate: hourlyRate,
          estimatedWeeklyCompensation: estComp,
          assignments: grouped.values.toList(),
          wingsTaught: wings,
          isCrossAdministrative: isCrossAdmin,
          subjectNames: subjectNameSet.toList()..sort(),
          rawSlots: tSlots,
        ),
      );
    }

    return profiles;
  }

  static bool matchesDepartmentTrack(
    FacultyCrossWingProfile profile,
    String trackFilter,
  ) {
    if (trackFilter == 'All Faculty') return true;
    if (trackFilter == 'Cross-Wing Lecturers') {
      return profile.isCrossAdministrative;
    }

    final haystack = [
      profile.departmentName,
      profile.specialization,
      profile.designation,
      ...profile.subjectNames,
    ].join(' ').toLowerCase();

    switch (trackFilter) {
      case 'Mathematics':
        return haystack.contains('math') ||
            haystack.contains('calculus') ||
            haystack.contains('algebra') ||
            haystack.contains('geometry');
      case 'English & Humanities':
        return haystack.contains('english') ||
            haystack.contains('humanities') ||
            haystack.contains('history') ||
            haystack.contains('literature') ||
            haystack.contains('social') ||
            haystack.contains('civics') ||
            haystack.contains('geography');
      case 'Science & Chemistry':
        return haystack.contains('science') ||
            haystack.contains('chem') ||
            haystack.contains('phys') ||
            haystack.contains('bio');
      case 'Computer Science':
        return haystack.contains('computer') ||
            haystack.contains('coding') ||
            haystack.contains('cs') ||
            haystack.contains('it') ||
            haystack.contains('programming');
      default:
        return haystack.contains(trackFilter.toLowerCase());
    }
  }

  /// Tier 7 Automated Absent-Teacher Substitution Matcher:
  /// Finds conflict-free lecturers across ALL wings for a given day/time window.
  static List<SubstituteCandidate> findSubstituteCandidates({
    required List<FacultyCrossWingProfile> allFaculty,
    required List<dynamic> allTimetableSlots,
    required int absentTeacherUserId,
    required int dayOfWeek,
    required String startTime,
    required String endTime,
    String? subjectName,
    String? departmentName,
    AcademicWing? targetWing,
  }) {
    final neededHours = slotDurationHours(startTime, endTime);
    final busyTeacherIds = <int>{};

    for (final rawSlot in allTimetableSlots) {
      if (rawSlot is! Map) continue;
      final slot = Map<String, dynamic>.from(rawSlot);
      if (asInt(slot['day_of_week']) != dayOfWeek) continue;
      final tid = asInt(slot['teacher_id']);
      if (tid == null) continue;
      if (timesOverlap(
        startTime,
        endTime,
        asStr(slot['start_time']),
        asStr(slot['end_time']),
      )) {
        busyTeacherIds.add(tid);
      }
    }

    final subLower = (subjectName ?? '').toLowerCase();
    final deptLower = (departmentName ?? '').toLowerCase();

    final candidates = <SubstituteCandidate>[];
    for (final fac in allFaculty) {
      if (fac.userId == absentTeacherUserId) continue;
      final isFree = !busyTeacherIds.contains(fac.userId);
      final remaining =
          (fac.maxWeeklyHours - fac.weeklyHoursScheduled).clamp(-40.0, 80.0);

      var score = isFree ? 100 : -100;
      final reasons = <String>[];

      if (isFree) {
        reasons.add('Free slot');
      } else {
        reasons.add('Busy in another wing');
      }

      final facContext =
          '${fac.departmentName} ${fac.specialization} ${fac.subjectNames.join(' ')}'
              .toLowerCase();
      if (subLower.isNotEmpty && facContext.contains(subLower)) {
        score += 50;
        reasons.add('Subject match');
      } else if (deptLower.isNotEmpty &&
          deptLower != 'general' &&
          facContext.contains(deptLower)) {
        score += 35;
        reasons.add('Department match');
      }

      if (remaining >= neededHours) {
        score += 20;
        reasons.add('${remaining.toStringAsFixed(1)}h cap left');
      }

      if (targetWing != null && fac.wingsTaught.contains(targetWing)) {
        score += 10;
        reasons.add('${targetWing.shortLabel} familiar');
      }

      candidates.add(
        SubstituteCandidate(
          profile: fac,
          isFree: isFree,
          remainingWeeklyHours: remaining,
          matchScore: score,
          matchReason: reasons.join(' • '),
        ),
      );
    }

    candidates.sort((a, b) => b.matchScore.compareTo(a.matchScore));
    return candidates;
  }

  /// Tier 7 Payroll & Payslip Computation with itemized TDS, PF & Professional Tax.
  static PayrollPreview computePayrollPreview(FacultyCrossWingProfile profile) {
    final isHourly = profile.employmentType == 'visiting_lecturer' ||
        profile.employmentType == 'tutor' ||
        profile.hourlyRate > 0;

    double grossMonthly;
    String basisLabel;
    if (isHourly && profile.hourlyRate > 0) {
      final activeHours = profile.weeklyHoursScheduled > 0
          ? profile.weeklyHoursScheduled
          : 12.0;
      grossMonthly = activeHours * profile.hourlyRate * 4.0;
      basisLabel =
          'Hourly (${activeHours.toStringAsFixed(1)}h/wk × 4 wks @ ${profile.hourlyRate.toStringAsFixed(0)}/hr)';
    } else {
      final desig = profile.designation.toLowerCase();
      if (desig.contains('head') || desig.contains('hod')) {
        grossMonthly = 78000;
      } else if (desig.contains('senior') || desig.contains('professor')) {
        grossMonthly = 62000;
      } else if (desig.contains('assistant')) {
        grossMonthly = 44000;
      } else {
        grossMonthly = 52000;
      }
      basisLabel = 'Salaried (${profile.employmentType.toUpperCase()})';
    }

    final basic = grossMonthly * 0.50;
    final hra = grossMonthly * 0.25;
    final allowances = grossMonthly * 0.25;
    final isVisiting = profile.employmentType == 'visiting_lecturer' ||
        profile.employmentType == 'tutor';
    final tds = grossMonthly * (isVisiting ? 0.10 : 0.05);
    final pf = isVisiting ? 0.0 : (basic * 0.06);
    final profTax = grossMonthly >= 25000 ? 200.0 : 0.0;
    final totalDeductions = tds + pf + profTax;
    final net = grossMonthly - totalDeductions;

    return PayrollPreview(
      profile: profile,
      grossMonthly: grossMonthly,
      basicPay: basic,
      hra: hra,
      allowances: allowances,
      tdsDeduction: tds,
      pfDeduction: pf,
      professionalTax: profTax,
      taxDeduction: totalDeductions,
      netPay: net,
      payBasisLabel: basisLabel,
    );
  }

  /// Tier 8 Academic Transcript Aggregator over GET /api/exams/{id}/grades.
  static Map<String, dynamic> buildStudentTranscriptSummary(
    List<dynamic> grades,
  ) {
    final rows = grades.whereType<Map>().toList();
    if (rows.isEmpty) {
      return {
        'subject_count': 0,
        'total_marks': 0.0,
        'average_marks': 0.0,
        'overall_grade': 'N/A',
      };
    }
    var sum = 0.0;
    for (final g in rows) {
      sum += asDouble(g['marks_obtained'], 0.0);
    }
    final avg = sum / rows.length;
    final letter = avg >= 90
        ? 'A+'
        : (avg >= 80
            ? 'A'
            : (avg >= 70
                ? 'B+'
                : (avg >= 60 ? 'B' : (avg >= 45 ? 'C' : 'D'))));
    return {
      'subject_count': rows.length,
      'total_marks': double.parse(sum.toStringAsFixed(1)),
      'average_marks': double.parse(avg.toStringAsFixed(1)),
      'overall_grade': letter,
    };
  }

  /// Tier 8 Verifiable Credential Serial Generator.
  static String generateCredentialSerial({
    required String orgSlug,
    required String admissionOrRoll,
    required String kind,
    int year = 2026,
  }) {
    final slugPart = (orgSlug.isEmpty ? 'EDU' : orgSlug)
        .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
        .toUpperCase();
    final safeSlug = slugPart.length > 6 ? slugPart.substring(0, 6) : slugPart;
    final idPart = (admissionOrRoll.isEmpty ? '0001' : admissionOrRoll)
        .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
        .toUpperCase();
    final kindCode = kind.replaceAll(RegExp(r'[^a-zA-Z]'), '').toUpperCase();
    final shortKind =
        kindCode.length > 3 ? kindCode.substring(0, 3) : kindCode;
    return 'EDU-$safeSlug-$shortKind-$year-$idPart';
  }
}
