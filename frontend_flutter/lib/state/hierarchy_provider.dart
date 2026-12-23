import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_service.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';

/// Client-side state coordinator for EduFlow's 8-Tier architecture.
/// Binds exclusively to existing FastAPI endpoints plus local SharedPreferences
/// state for workflow logs that do not alter the backend DB schema.
class HierarchyProvider extends ChangeNotifier {
  static const String _prefsKey = 'eduflow_tier_ops_state_v2';

  AcademicWing? _activeWingFilter;
  bool _isLoading = false;
  DateTime? _lastSyncedAt;
  String? _biometricSyncedAt;

  List<dynamic> _classes = [];
  List<dynamic> _teachers = [];
  List<dynamic> _subjects = [];
  List<dynamic> _timetableSlots = [];
  List<dynamic> _workload = [];
  List<dynamic> _students = [];
  List<dynamic> _exams = [];
  List<dynamic> _shifts = [];

  // Client-side persisted Tier 7 & Tier 8 operational logs (Zero-DB-Touch)
  List<Map<String, dynamic>> _attendancePunches = [];
  List<Map<String, dynamic>> _leaveRequests = [];
  List<Map<String, dynamic>> _substitutionLogs = [];
  Map<String, double> _syllabusProgress = {};
  Map<String, String> _lessonObjectives = {};
  Map<String, List<String>> _subjectResources = {};
  List<Map<String, dynamic>> _dutyAllocations = [];
  List<Map<String, dynamic>> _reimbursements = [];
  List<Map<String, dynamic>> _appraisals = [];
  List<Map<String, dynamic>> _feedbackSurveys = [];
  Map<String, Map<String, String>> _studentKycStatus = {};
  List<Map<String, dynamic>> _issuedCredentials = [];
  List<Map<String, dynamic>> _sportsRosters = [];
  List<Map<String, dynamic>> _sportsMatches = [];
  List<Map<String, dynamic>> _peSessions = [];
  List<Map<String, dynamic>> _clubEnrollments = [];
  List<Map<String, dynamic>> _clubEvents = [];

  bool _localLoaded = false;
  Future<void>? _remoteRefresh;
  bool _disposed = false;
  int _remoteGeneration = 0;
  Object? _remoteScope;

  /// Safe lookup so isolated widget tests that only mount AuthProvider never crash.
  static HierarchyProvider? maybeOf(
    BuildContext context, {
    bool listen = true,
  }) {
    try {
      return Provider.of<HierarchyProvider>(context, listen: listen);
    } on ProviderNotFoundException {
      return null;
    }
  }

  AcademicWing? get activeWingFilter => _activeWingFilter;
  bool get isLoading => _isLoading;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get biometricSyncedAt => _biometricSyncedAt;

  List<dynamic> get classes => _classes;
  List<dynamic> get teachers => _teachers;
  List<dynamic> get subjects => _subjects;
  List<dynamic> get timetableSlots => _timetableSlots;
  List<dynamic> get workload => _workload;
  List<dynamic> get students => _students;
  List<dynamic> get exams => _exams;
  List<dynamic> get shifts => _shifts;

  List<Map<String, dynamic>> get attendancePunches => _attendancePunches;
  List<Map<String, dynamic>> get leaveRequests => _leaveRequests;
  List<Map<String, dynamic>> get substitutionLogs => _substitutionLogs;
  Map<String, double> get syllabusProgress => _syllabusProgress;
  Map<String, String> get lessonObjectives => _lessonObjectives;
  Map<String, List<String>> get subjectResources => _subjectResources;
  List<Map<String, dynamic>> get dutyAllocations => _dutyAllocations;
  List<Map<String, dynamic>> get reimbursements => _reimbursements;
  List<Map<String, dynamic>> get appraisals => _appraisals;
  List<Map<String, dynamic>> get feedbackSurveys => _feedbackSurveys;
  List<Map<String, dynamic>> get issuedCredentials => _issuedCredentials;
  List<Map<String, dynamic>> get sportsRosters => _sportsRosters;
  List<Map<String, dynamic>> get sportsMatches => _sportsMatches;
  List<Map<String, dynamic>> get peSessions => _peSessions;
  List<Map<String, dynamic>> get clubEnrollments => _clubEnrollments;
  List<Map<String, dynamic>> get clubEvents => _clubEvents;

  void setActiveWingFilter(AcademicWing? wing) {
    final resolved = wing == AcademicWing.general ? null : wing;
    if (_activeWingFilter == resolved) return;
    _activeWingFilter = resolved;
    notifyListeners();
  }

  List<FacultyCrossWingProfile> crossWingFaculty({String? institutionType}) {
    return HierarchyAdapter.buildCrossWingFaculty(
      teachers: _teachers,
      classes: _classes,
      subjects: _subjects,
      timetableSlots: _timetableSlots,
      workload: _workload,
      institutionType: institutionType,
    );
  }

  List<WingLeadershipSummary> wingSummaries({String? institutionType}) {
    final fac = crossWingFaculty(institutionType: institutionType);
    return HierarchyAdapter.buildWingSummaries(
      classes: _classes,
      students: _students,
      faculty: fac,
      exams: _exams,
      timetableSlots: _timetableSlots,
      institutionType: institutionType,
    );
  }

  Future<void> ensureLocalLoaded() async {
    if (_localLoaded) return;
    _localLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;

      _biometricSyncedAt = decoded['biometricSyncedAt']?.toString();
      _attendancePunches = _asMapList(decoded['attendancePunches']);
      _leaveRequests = _asMapList(decoded['leaveRequests']);
      _substitutionLogs = _asMapList(decoded['substitutionLogs']);
      _dutyAllocations = _asMapList(decoded['dutyAllocations']);
      _reimbursements = _asMapList(decoded['reimbursements']);
      _appraisals = _asMapList(decoded['appraisals']);
      _feedbackSurveys = _asMapList(decoded['feedbackSurveys']);
      _issuedCredentials = _asMapList(decoded['issuedCredentials']);
      _sportsRosters = _asMapList(decoded['sportsRosters']);
      _sportsMatches = _asMapList(decoded['sportsMatches']);
      _peSessions = _asMapList(decoded['peSessions']);
      _clubEnrollments = _asMapList(decoded['clubEnrollments']);
      _clubEvents = _asMapList(decoded['clubEvents']);

      if (decoded['syllabusProgress'] is Map) {
        _syllabusProgress = (decoded['syllabusProgress'] as Map).map(
          (k, v) => MapEntry(k.toString(), HierarchyAdapter.asDouble(v, 0.0)),
        );
      }
      if (decoded['lessonObjectives'] is Map) {
        _lessonObjectives = (decoded['lessonObjectives'] as Map).map(
          (k, v) => MapEntry(k.toString(), v.toString()),
        );
      }
      if (decoded['subjectResources'] is Map) {
        _subjectResources = (decoded['subjectResources'] as Map).map(
          (k, v) => MapEntry(
            k.toString(),
            v is List ? v.map((e) => e.toString()).toList() : <String>[],
          ),
        );
      }
      if (decoded['studentKycStatus'] is Map) {
        _studentKycStatus = (decoded['studentKycStatus'] as Map).map(
          (k, v) => MapEntry(
            k.toString(),
            v is Map
                ? v.map((ik, iv) => MapEntry(ik.toString(), iv.toString()))
                : <String, String>{},
          ),
        );
      }
      if (!_disposed) notifyListeners();
    } catch (_) {
      // Safe fallback in test harnesses without SharedPreferences
    }
  }

  List<Map<String, dynamic>> _asMapList(dynamic raw) {
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _saveLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode({
          'biometricSyncedAt': _biometricSyncedAt,
          'attendancePunches': _attendancePunches,
          'leaveRequests': _leaveRequests,
          'substitutionLogs': _substitutionLogs,
          'syllabusProgress': _syllabusProgress,
          'lessonObjectives': _lessonObjectives,
          'subjectResources': _subjectResources,
          'dutyAllocations': _dutyAllocations,
          'reimbursements': _reimbursements,
          'appraisals': _appraisals,
          'feedbackSurveys': _feedbackSurveys,
          'studentKycStatus': _studentKycStatus,
          'issuedCredentials': _issuedCredentials,
          'sportsRosters': _sportsRosters,
          'sportsMatches': _sportsMatches,
          'peSessions': _peSessions,
          'clubEnrollments': _clubEnrollments,
          'clubEvents': _clubEvents,
        }),
      );
    } catch (_) {}
  }

  Future<List<dynamic>> _safeGetList(String path) async {
    try {
      final res = await ApiService().get(path);
      return res is List ? res : const [];
    } catch (_) {
      return const [];
    }
  }

  /// Invalidate only API-backed datasets when the signed-in workspace changes.
  /// MainNavigationHub is remounted for that scope; old in-flight requests must
  /// not repopulate the new workspace. Local workflow records are unchanged.
  void syncRemoteScope(Object scope) {
    if (_remoteScope == scope) return;
    _remoteScope = scope;
    _remoteGeneration++;
    _remoteRefresh = null;
    _isLoading = false;
    _lastSyncedAt = null;
    _activeWingFilter = null;
    _classes = [];
    _teachers = [];
    _subjects = [];
    _timetableSlots = [];
    _workload = [];
    _students = [];
    _exams = [];
    _shifts = [];
  }

  /// Refresh hierarchy once for concurrent callers. Retained snapshots remain
  /// visible while data is fetched; consumers await the same operation.
  Future<void> refreshAll({bool force = false}) {
    if (_remoteRefresh != null) return _remoteRefresh!;
    if (!force &&
        _lastSyncedAt != null &&
        DateTime.now().difference(_lastSyncedAt!).inSeconds < 15 &&
        _classes.isNotEmpty) return Future.value();
    final generation = _remoteGeneration;
    final result = _refreshRemote(generation);
    _remoteRefresh = result.whenComplete(() {
      if (generation == _remoteGeneration) _remoteRefresh = null;
    });
    return _remoteRefresh!;
  }

  Future<void> _refreshRemote(int generation) async {
    await ensureLocalLoaded();
    if (_disposed || generation != _remoteGeneration) return;
    _isLoading = true;
    notifyListeners();
    final results = await Future.wait<List<dynamic>>([
      _safeGetList('/classes'),
      _safeGetList('/teachers'),
      _safeGetList('/subjects'),
      _safeGetList('/timetable'),
      _safeGetList('/timetable/workload'),
      _safeGetList('/students'),
      _safeGetList('/exams'),
      _safeGetList('/shifts'),
    ]);
    if (_disposed || generation != _remoteGeneration) return;
    _classes = results[0];
    _teachers = results[1];
    _subjects = results[2];
    _timetableSlots = results[3];
    _workload = results[4];
    _students = results[5];
    _exams = results[6];
    _shifts = results[7];
    _lastSyncedAt = DateTime.now();
    _isLoading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _remoteGeneration++;
    super.dispose();
  }

  // ---- Tier 7 Operational Mutations ----

  Future<void> recordBiometricSync() async {
    await ensureLocalLoaded();
    _biometricSyncedAt = DateTime.now().toIso8601String();
    notifyListeners();
    await _saveLocal();
  }

  Future<void> recordStaffPunch({
    required String staffName,
    required String type,
    String? shiftName,
    String source = 'App Check-In',
  }) async {
    await ensureLocalLoaded();
    _attendancePunches.insert(0, {
      'staff_name': staffName,
      'type': type,
      'shift_name': shiftName ?? 'Regular Shift',
      'source': source,
      'timestamp': DateTime.now().toIso8601String(),
    });
    if (_attendancePunches.length > 30) {
      _attendancePunches = _attendancePunches.sublist(0, 30);
    }
    notifyListeners();
    await _saveLocal();
  }

  Future<void> submitLeaveRequest({
    required String facultyName,
    required String leaveType,
    required String dateRange,
    required String reason,
  }) async {
    await ensureLocalLoaded();
    _leaveRequests.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'faculty_name': facultyName,
      'leave_type': leaveType,
      'date_range': dateRange,
      'reason': reason,
      'status': 'pending',
    });
    notifyListeners();
    await _saveLocal();
  }

  Future<void> updateLeaveStatus(int id, String status) async {
    await ensureLocalLoaded();
    for (final item in _leaveRequests) {
      if (item['id'] == id) {
        item['status'] = status;
        break;
      }
    }
    notifyListeners();
    await _saveLocal();
  }

  Future<void> logSubstitution({
    required String absentTeacher,
    required String substituteTeacher,
    required String className,
    required String subjectName,
    required String dayLabel,
    required String timeWindow,
    required String notificationChannel,
  }) async {
    await ensureLocalLoaded();
    _substitutionLogs.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'absent_teacher': absentTeacher,
      'substitute_teacher': substituteTeacher,
      'class_name': className,
      'subject_name': subjectName,
      'day': dayLabel,
      'time': timeWindow,
      'channel': notificationChannel,
      'created_at': DateTime.now().toIso8601String(),
    });
    notifyListeners();
    await _saveLocal();
  }

  Future<void> setSyllabusProgress(String subjectId, double progress) async {
    await ensureLocalLoaded();
    _syllabusProgress[subjectId] = progress.clamp(0.0, 1.0);
    notifyListeners();
    await _saveLocal();
  }

  Future<void> setLessonObjective(String subjectId, String objective) async {
    await ensureLocalLoaded();
    _lessonObjectives[subjectId] = objective;
    notifyListeners();
    await _saveLocal();
  }

  Future<void> addSubjectResource(String subjectId, String resource) async {
    await ensureLocalLoaded();
    final list = List<String>.from(_subjectResources[subjectId] ?? const []);
    list.insert(0, resource);
    _subjectResources[subjectId] = list;
    notifyListeners();
    await _saveLocal();
  }

  Future<void> addDutyAllocation({
    required String facultyName,
    required String dutyTitle,
    required String scheduleLabel,
  }) async {
    await ensureLocalLoaded();
    _dutyAllocations.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'faculty_name': facultyName,
      'duty_title': dutyTitle,
      'schedule_label': scheduleLabel,
    });
    notifyListeners();
    await _saveLocal();
  }

  Future<void> addReimbursement({
    required String staffName,
    required String category,
    required double amount,
    required String note,
  }) async {
    await ensureLocalLoaded();
    _reimbursements.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'staff_name': staffName,
      'category': category,
      'amount': amount,
      'note': note,
      'status': 'submitted',
    });
    notifyListeners();
    await _saveLocal();
  }

  Future<void> updateReimbursementStatus(int id, String status) async {
    await ensureLocalLoaded();
    for (final item in _reimbursements) {
      if (item['id'] == id) {
        item['status'] = status;
        break;
      }
    }
    notifyListeners();
    await _saveLocal();
  }

  Future<void> addAppraisal({
    required String facultyName,
    required double pedagogy,
    required double punctuality,
    required double collaboration,
    required String note,
  }) async {
    await ensureLocalLoaded();
    final avg = ((pedagogy + punctuality + collaboration) / 3.0);
    _appraisals.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'faculty_name': facultyName,
      'pedagogy': pedagogy,
      'punctuality': punctuality,
      'collaboration': collaboration,
      'score': double.parse(avg.toStringAsFixed(1)),
      'note': note,
    });
    notifyListeners();
    await _saveLocal();
  }

  Future<void> submitFeedbackSurvey({
    required String respondentRole,
    required int rating,
    required String comment,
  }) async {
    await ensureLocalLoaded();
    _feedbackSurveys.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'role': respondentRole,
      'rating': rating,
      'comment': comment,
      'created_at': DateTime.now().toIso8601String(),
    });
    notifyListeners();
    await _saveLocal();
  }

  // ---- Tier 8 Operational Mutations ----

  Map<String, String> kycStatusForStudent(String studentKey) {
    return _studentKycStatus[studentKey] ??
        const {
          'Birth Certificate': 'pending',
          'Transfer Certificate': 'pending',
          'Address Proof': 'pending',
          'Photo ID': 'pending',
        };
  }

  Map<String, bool> kycForStudent(String studentKey) {
    final map = kycStatusForStudent(studentKey);
    return map.map((k, v) => MapEntry(k, v == 'verified'));
  }

  Future<void> setStudentKycStatus(
    String studentKey,
    String docName,
    String status,
  ) async {
    await ensureLocalLoaded();
    final current = Map<String, String>.from(kycStatusForStudent(studentKey));
    current[docName] = status;
    _studentKycStatus[studentKey] = current;
    notifyListeners();
    await _saveLocal();
  }

  Future<void> toggleStudentKycDoc(String studentKey, String docName) async {
    final current = kycStatusForStudent(studentKey)[docName] ?? 'pending';
    await setStudentKycStatus(
      studentKey,
      docName,
      current == 'verified' ? 'pending' : 'verified',
    );
  }

  Future<void> recordCredential({
    required String studentName,
    required String classLabel,
    required String type,
    required String serial,
  }) async {
    await ensureLocalLoaded();
    _issuedCredentials.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'student_name': studentName,
      'class_label': classLabel,
      'type': type,
      'serial': serial,
      'issued_at': DateTime.now().toIso8601String(),
    });
    notifyListeners();
    await _saveLocal();
  }

  Future<void> addSportsMembership({
    required String sport,
    required String studentName,
    required String role,
  }) async {
    await ensureLocalLoaded();
    _sportsRosters.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'sport': sport,
      'student_name': studentName,
      'role': role,
    });
    notifyListeners();
    await _saveLocal();
  }

  Future<void> addSportsMatch({
    required String title,
    required String dateLabel,
    required String venue,
  }) async {
    await ensureLocalLoaded();
    _sportsMatches.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'title': title,
      'date_label': dateLabel,
      'venue': venue,
    });
    notifyListeners();
    await _saveLocal();
  }

  Future<void> addPeSession({
    required String activity,
    required String schedule,
    required String coach,
  }) async {
    await ensureLocalLoaded();
    _peSessions.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'activity': activity,
      'schedule': schedule,
      'coach': coach,
    });
    notifyListeners();
    await _saveLocal();
  }

  Future<void> addClubEnrollment({
    required String clubName,
    required String studentName,
    required String achievement,
  }) async {
    await ensureLocalLoaded();
    _clubEnrollments.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'club': clubName,
      'student_name': studentName,
      'achievement': achievement,
    });
    notifyListeners();
    await _saveLocal();
  }

  Future<void> addClubEvent({
    required String title,
    required String clubName,
    required String dateLabel,
  }) async {
    await ensureLocalLoaded();
    _clubEvents.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'title': title,
      'club': clubName,
      'date_label': dateLabel,
      'registered': true,
    });
    notifyListeners();
    await _saveLocal();
  }
}
