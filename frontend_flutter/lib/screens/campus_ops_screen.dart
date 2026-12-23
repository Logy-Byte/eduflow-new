import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

/// Campus operations: discipline incidents, parent-teacher meetings and surveys.
class CampusOpsScreen extends StatefulWidget {
  const CampusOpsScreen({super.key});

  @override
  State<CampusOpsScreen> createState() => _CampusOpsScreenState();
}

class _CampusOpsScreenState extends State<CampusOpsScreen> {
  static const _tabs = ['Incidents', 'PTM slots', 'Surveys'];
  static const _severities = ['minor', 'moderate', 'serious'];

  String _tab = 'Incidents';
  bool _isLoading = true;
  String _statusFilter = 'All';
  List<dynamic> _incidents = [];
  List<dynamic> _slots = [];
  List<dynamic> _surveys = [];
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _staff = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      if (_tab == 'Incidents') {
        final res = await ApiService().get('/campus/incidents', queryParams: {
          if (_statusFilter != 'All') 'status': _statusFilter.toLowerCase(),
        });
        if (!mounted) return;
        setState(() {
          _incidents = res is List ? res : [];
          _isLoading = false;
        });
      } else if (_tab == 'PTM slots') {
        final res = await ApiService().get('/campus/ptm/slots');
        if (!mounted) return;
        setState(() {
          _slots = res is List ? res : [];
          _isLoading = false;
        });
      } else {
        final res = await ApiService().get('/campus/surveys');
        if (!mounted) return;
        setState(() {
          _surveys = res is List ? res : [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  /// Students and staff are loaded once and reused by every dialog on this screen.
  Future<void> _loadPeople() async {
    if (_students.isNotEmpty && _staff.isNotEmpty) return;
    try {
      final results = await Future.wait([
        ApiService().get('/students'),
        ApiService().get('/users'),
      ]);
      if (!mounted) return;
      setState(() {
        _students = (results[0] is List ? results[0] as List : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _staff = (results[1] is List ? results[1] as List : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
      });
    } catch (e) {
      if (!mounted) return;
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<void> _reportIncident() async {
    await _loadPeople();
    if (!mounted) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _IncidentDialog(
        students: _students,
        severities: _severities,
      ),
    );
    if (values == null) return;
    try {
      await ApiService().post('/campus/incidents', values);
      _toast('Incident recorded');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _resolveIncident(Map<String, dynamic> incident) async {
    final closing = incident['status'] != 'closed';
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _ResolveIncidentDialog(
        closing: closing,
        actionTaken: incident['action_taken']?.toString() ?? '',
      ),
    );
    if (values == null) return;
    try {
      await ApiService().put(
          '/campus/incidents/${incident['id']}', values);
      _toast(closing ? 'Incident closed' : 'Incident reopened');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _requestSlot() async {
    await _loadPeople();
    if (!mounted) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _SlotDialog(students: _students, staff: _staff),
    );
    if (values == null) return;
    try {
      await ApiService().post('/campus/ptm/slots', values);
      _toast('Slot requested');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _decideSlot(Map<String, dynamic> slot, String status) async {
    try {
      await ApiService().put('/campus/ptm/slots/${slot['id']}', {'status': status});
      _toast('Slot $status');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _newSurvey() async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => const _SurveyDialog(),
    );
    if (values == null) return;
    try {
      await ApiService().post('/campus/surveys', values);
      _toast('Survey created');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _surveySummary(Map<String, dynamic> survey) async {
    try {
      final res = await ApiService().get('/campus/surveys/${survey['id']}/summary');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => _SurveySummaryDialog(survey: survey, summary: res),
      );
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  static String _day(dynamic value) {
    if (value == null) return '';
    return value.toString().split('T').first;
  }

  static Color _severityColour(String severity) {
    switch (severity) {
      case 'serious':
        return Colors.red;
      case 'moderate':
        return Colors.orange;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    final canRunSurveys = auth.hasPermission('settings.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Campus operations',
      subtitle: 'Incidents, parent-teacher meetings and surveys',
      icon: Icons.apartment_rounded,
      onReload: _load,
      floatingActionButton: _fabFor(canManage, canRunSurveys),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EduFlowFilterTabs<String>(
              items: _tabs,
              selectedItem: _tab,
              labelBuilder: (t) => t,
              onSelected: (t) {
                setState(() => _tab = t);
                _load();
              },
            ),
            if (_tab == 'Incidents') ...[
              const SizedBox(height: 12),
              EduFlowFilterTabs<String>(
                items: const ['All', 'Open', 'Closed'],
                selectedItem: _statusFilter,
                labelBuilder: (t) => t,
                onSelected: (t) {
                  setState(() => _statusFilter = t);
                  _load();
                },
              ),
            ],
            const SizedBox(height: 16),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _tab == 'Incidents'
                      ? _incidentsList(canManage, isDark)
                      : _tab == 'PTM slots'
                          ? _slotsList(canManage, isDark)
                          : _surveysList(canRunSurveys, isDark),
            ),
          ],
        ),
      ),
    );
  }

  Widget? _fabFor(bool canManage, bool canRunSurveys) {
    if (_tab == 'Incidents' && canManage) {
      return FloatingActionButton.extended(
        onPressed: _reportIncident,
        icon: const Icon(Icons.add),
        label: const Text('Report an incident'),
      );
    }
    if (_tab == 'PTM slots') {
      return FloatingActionButton.extended(
        onPressed: _requestSlot,
        icon: const Icon(Icons.add),
        label: const Text('Request a slot'),
      );
    }
    if (_tab == 'Surveys' && canRunSurveys) {
      return FloatingActionButton.extended(
        onPressed: _newSurvey,
        icon: const Icon(Icons.add),
        label: const Text('New survey'),
      );
    }
    return null;
  }

  Widget _empty(String message, bool isDark) {
    return Center(
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
            fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
      ),
    );
  }

  Widget _incidentsList(bool canManage, bool isDark) {
    if (_incidents.isEmpty) {
      return _empty(
          'No incidents recorded here. An incident is the student, what happened, how serious it was and what the school did about it.',
          isDark);
    }
    return ListView.separated(
      itemCount: _incidents.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final incident = _incidents[i] as Map<String, dynamic>;
        final severity = incident['severity']?.toString() ?? 'minor';
        final colour = _severityColour(severity);
        final closed = incident['status'] == 'closed';
        return EduFlowModuleCard(
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: colour.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.report_gmailerrorred_rounded,
                  color: colour, size: 20),
            ),
            title: Text(
              '${incident['student_name'] ?? 'Student ${incident['student_id']}'}'
              '${incident['class_name'] != null ? ' · ${incident['class_name']}' : ''}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text([
                  _day(incident['incident_date']),
                  if (incident['category'] != null)
                    incident['category'].toString(),
                  severity,
                ].join(' · ')),
                if (incident['description'] != null)
                  Text(incident['description'].toString(),
                      style: const TextStyle(fontSize: 12)),
                if (incident['action_taken'] != null)
                  Text('Action: ${incident['action_taken']}',
                      style: const TextStyle(fontSize: 12)),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (closed ? Colors.green : Colors.orange)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(closed ? 'Closed' : 'Open',
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: closed ? Colors.green : Colors.orange)),
                ),
                if (canManage)
                  IconButton(
                    tooltip: closed ? 'Reopen' : 'Close with an action taken',
                    icon: Icon(closed
                        ? Icons.lock_open_rounded
                        : Icons.check_circle_outline_rounded),
                    onPressed: () => _resolveIncident(incident),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _slotsList(bool canManage, bool isDark) {
    if (_slots.isEmpty) {
      return _empty(
          'No parent-teacher slots yet. A slot is a teacher, a student, a date and a time, and the teacher or the office confirms it.',
          isDark);
    }
    return ListView.separated(
      itemCount: _slots.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final slot = _slots[i] as Map<String, dynamic>;
        final status = slot['status']?.toString() ?? 'requested';
        final colour = status == 'confirmed'
            ? Colors.green
            : status == 'cancelled'
                ? Colors.red
                : status == 'completed'
                    ? Colors.blue
                    : Colors.orange;
        return EduFlowModuleCard(
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: colour.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.event_available_rounded, color: colour, size: 20),
            ),
            title: Text(
              '${slot['student_name'] ?? 'Student ${slot['student_id']}'}'
              '${slot['teacher_name'] != null ? ' with ${slot['teacher_name']}' : ''}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text([
              _day(slot['meeting_date']),
              '${slot['start_time']} - ${slot['end_time']}',
              if (slot['notes'] != null) slot['notes'].toString(),
            ].join(' · ')),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: colour.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(status,
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: colour)),
                ),
                if (canManage && status != 'cancelled') ...[
                  if (status == 'requested')
                    TextButton(
                      onPressed: () => _decideSlot(slot, 'confirmed'),
                      child: const Text('Confirm'),
                    ),
                  if (status == 'confirmed')
                    TextButton(
                      onPressed: () => _decideSlot(slot, 'completed'),
                      child: const Text('Done'),
                    ),
                  IconButton(
                    tooltip: 'Cancel',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => _decideSlot(slot, 'cancelled'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _surveysList(bool canRunSurveys, bool isDark) {
    if (_surveys.isEmpty) {
      return _empty(
          'No surveys yet. A survey is a short set of questions sent to parents, students or staff, with the answers tallied here.',
          isDark);
    }
    return ListView.separated(
      itemCount: _surveys.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final survey = _surveys[i] as Map<String, dynamic>;
        final open = survey['is_open'] == true;
        return EduFlowModuleCard(
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: (open ? Colors.green : Colors.grey).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.poll_rounded,
                  color: open ? Colors.green : Colors.grey, size: 20),
            ),
            title: Text(survey['title']?.toString() ?? 'Survey',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text([
              survey['audience']?.toString() ?? 'parents',
              '${survey['question_count'] ?? 0} question(s)',
              '${survey['response_count'] ?? 0} response(s)',
              open ? 'open' : 'closed',
            ].join(' · ')),
            trailing: canRunSurveys
                ? TextButton(
                    onPressed: () => _surveySummary(survey),
                    child: const Text('Results'),
                  )
                : null,
          ),
        );
      },
    );
  }
}

class _IncidentDialog extends StatefulWidget {
  const _IncidentDialog({required this.students, required this.severities});

  final List<Map<String, dynamic>> students;
  final List<String> severities;

  @override
  State<_IncidentDialog> createState() => _IncidentDialogState();
}

class _IncidentDialogState extends State<_IncidentDialog> {
  final _formKey = GlobalKey<FormState>();
  final _search = TextEditingController();
  final _category = TextEditingController();
  final _description = TextEditingController();
  final _action = TextEditingController();
  int? _studentId;
  String _severity = 'minor';
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _search.dispose();
    _category.dispose();
    _description.dispose();
    _action.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filtered {
    final term = _search.text.trim().toLowerCase();
    if (term.isEmpty) return widget.students;
    return widget.students.where((s) {
      final name = s['full_name']?.toString().toLowerCase() ?? '';
      final roll = s['roll_number']?.toString().toLowerCase() ?? '';
      return name.contains(term) || roll.contains(term);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Report an incident'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _search,
                decoration: const InputDecoration(
                  labelText: 'Search students',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 130,
                child: _filtered.isEmpty
                    ? const Center(
                        child: Text('No students match that search.',
                            style: TextStyle(fontSize: 13)))
                    : ListView.builder(
                        itemCount: _filtered.length,
                        itemBuilder: (context, i) {
                          final student = _filtered[i];
                          final id = student['id'] as int;
                          return RadioListTile<int>(
                            dense: true,
                            value: id,
                            // ignore: deprecated_member_use
                            groupValue: _studentId,
                            title: Text(
                                student['full_name']?.toString() ?? '',
                                style: const TextStyle(fontSize: 13)),
                            // ignore: deprecated_member_use
                            onChanged: (v) => setState(() => _studentId = v),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _severity,
                      decoration: const InputDecoration(labelText: 'Severity'),
                      items: widget.severities
                          .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                          .toList(),
                      onChanged: (v) => setState(() => _severity = v ?? 'minor'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _date,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) setState(() => _date = picked);
                      },
                      icon: const Icon(Icons.calendar_today_rounded, size: 16),
                      label: Text(_date.toIso8601String().split('T').first),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _category,
                decoration: const InputDecoration(
                    labelText: 'Category', hintText: 'e.g. Uniform, Lateness'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _description,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'What happened'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _action,
                maxLines: 2,
                decoration:
                    const InputDecoration(labelText: 'Action taken (optional)'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            if (_studentId == null) {
              EduFlowToast.show(context, 'Choose the student');
              return;
            }
            Navigator.pop(context, {
              'student_id': _studentId,
              'severity': _severity,
              'incident_date': _date.toIso8601String().split('T').first,
              if (_category.text.trim().isNotEmpty)
                'category': _category.text.trim(),
              if (_description.text.trim().isNotEmpty)
                'description': _description.text.trim(),
              if (_action.text.trim().isNotEmpty)
                'action_taken': _action.text.trim(),
            });
          },
          child: const Text('Record incident'),
        ),
      ],
    );
  }
}

class _ResolveIncidentDialog extends StatefulWidget {
  const _ResolveIncidentDialog({required this.closing, required this.actionTaken});

  final bool closing;
  final String actionTaken;

  @override
  State<_ResolveIncidentDialog> createState() => _ResolveIncidentDialogState();
}

class _ResolveIncidentDialogState extends State<_ResolveIncidentDialog> {
  late final _action = TextEditingController(text: widget.actionTaken);

  @override
  void dispose() {
    _action.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.closing ? 'Close this incident' : 'Reopen this incident'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.closing)
              const Text(
                'Say what the school did about it. That is what a parent or an inspector reads later.',
                style: TextStyle(fontSize: 12),
              ),
            if (widget.closing) const SizedBox(height: 12),
            TextField(
              controller: _action,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Action taken'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, {
            'status': widget.closing ? 'closed' : 'open',
            if (_action.text.trim().isNotEmpty)
              'action_taken': _action.text.trim(),
          }),
          child: Text(widget.closing ? 'Close incident' : 'Reopen'),
        ),
      ],
    );
  }
}

class _SlotDialog extends StatefulWidget {
  const _SlotDialog({required this.students, required this.staff});

  final List<Map<String, dynamic>> students;
  final List<Map<String, dynamic>> staff;

  @override
  State<_SlotDialog> createState() => _SlotDialogState();
}

class _SlotDialogState extends State<_SlotDialog> {
  final _formKey = GlobalKey<FormState>();
  final _start = TextEditingController(text: '09:00');
  final _end = TextEditingController(text: '09:15');
  final _notes = TextEditingController();
  int? _teacherId;
  int? _studentId;
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _start.dispose();
    _end.dispose();
    _notes.dispose();
    super.dispose();
  }

  static String? _timeCheck(String? value) {
    final text = (value ?? '').trim();
    final match = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(text);
    return match ? null : 'Use 24-hour HH:MM, e.g. 09:15';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Request a parent-teacher slot'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: _teacherId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Teacher'),
                  items: widget.staff
                      .map((person) => DropdownMenuItem<int>(
                            value: person['id'] as int,
                            child: Text(
                                person['full_name']?.toString() ?? 'Staff',
                                overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _teacherId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: _studentId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Student'),
                  items: widget.students
                      .map((student) => DropdownMenuItem<int>(
                            value: student['id'] as int,
                            child: Text(
                              [
                                student['full_name']?.toString() ?? 'Student',
                                if (student['class_name'] != null)
                                  student['class_name'].toString(),
                              ].join(' · '),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _studentId = v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _date,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) setState(() => _date = picked);
                        },
                        icon: const Icon(Icons.calendar_today_rounded, size: 16),
                        label: Text(_date.toIso8601String().split('T').first),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _start,
                        decoration: const InputDecoration(labelText: 'Start'),
                        validator: _timeCheck,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _end,
                        decoration: const InputDecoration(labelText: 'End'),
                        validator: _timeCheck,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _notes,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Notes (optional)'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            if (_teacherId == null || _studentId == null) {
              EduFlowToast.show(context, 'Choose a teacher and a student');
              return;
            }
            Navigator.pop(context, {
              'teacher_user_id': _teacherId,
              'student_id': _studentId,
              'meeting_date': _date.toIso8601String().split('T').first,
              'start_time': _start.text.trim(),
              'end_time': _end.text.trim(),
              if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
            });
          },
          child: const Text('Request slot'),
        ),
      ],
    );
  }
}

class _SurveyDialog extends StatefulWidget {
  const _SurveyDialog();

  @override
  State<_SurveyDialog> createState() => _SurveyDialogState();
}

class _SurveyDialogState extends State<_SurveyDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _questions = TextEditingController();
  String _audience = 'parents';

  @override
  void dispose() {
    _title.dispose();
    _questions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New survey'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Give the survey a title' : null,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _audience,
                decoration: const InputDecoration(labelText: 'Who is it for'),
                items: const [
                  DropdownMenuItem(value: 'parents', child: Text('Parents')),
                  DropdownMenuItem(value: 'students', child: Text('Students')),
                  DropdownMenuItem(value: 'staff', child: Text('Staff')),
                ],
                onChanged: (v) => setState(() => _audience = v ?? 'parents'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _questions,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Questions, one per line',
                  hintText: 'How was the term?\nWould you recommend us?',
                ),
                validator: (v) => (v ?? '')
                        .split('\n')
                        .where((line) => line.trim().isNotEmpty)
                        .isEmpty
                    ? 'Add at least one question'
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'title': _title.text.trim(),
              'audience': _audience,
              'questions': _questions.text
                  .split('\n')
                  .map((line) => line.trim())
                  .where((line) => line.isNotEmpty)
                  .toList(),
            });
          },
          child: const Text('Create survey'),
        ),
      ],
    );
  }
}

class _SurveySummaryDialog extends StatelessWidget {
  const _SurveySummaryDialog({required this.survey, required this.summary});

  final Map<String, dynamic> survey;
  final dynamic summary;

  @override
  Widget build(BuildContext context) {
    final data = summary is Map<String, dynamic>
        ? summary as Map<String, dynamic>
        : <String, dynamic>{};
    final tally = data['tally'] is Map ? data['tally'] as Map : const {};
    return AlertDialog(
      title: Text(survey['title']?.toString() ?? 'Survey'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${data['response_count'] ?? 0} response(s)',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              if (tally.isEmpty)
                const Text('No answers yet.',
                    style: TextStyle(fontSize: 13))
              else
                ...tally.entries.map((entry) {
                  final answers =
                      entry.value is Map ? entry.value as Map : const {};
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(entry.key.toString(),
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.bold)),
                        ...answers.entries.map((a) => Text(
                            '${a.key} · ${a.value}',
                            style: const TextStyle(fontSize: 12))),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
