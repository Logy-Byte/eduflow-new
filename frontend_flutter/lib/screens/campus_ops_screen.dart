import '../widgets/eduflow_date_picker.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/eduflow_scroll_fab.dart';
import '../widgets/eduflow_search_select.dart';
import '../widgets/eduflow_icon.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_edit_guard.dart';

import 'package:flutter/material.dart';
import '../widgets/student_form_controls.dart';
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
  String _query = '';
  final _searchController = TextEditingController();
  final _searchKey = GlobalKey<RoundedExpandableSearchState>();
  List<dynamic> get _shownIncidents => _incidents
      .where((r) =>
          _query.trim().isEmpty ||
          (r is Map &&
              [r['student_name'], r['class_name'], r['category'], r['severity']]
                  .any((v) =>
                      v
                          ?.toString()
                          .toLowerCase()
                          .contains(_query.trim().toLowerCase()) ==
                      true)))
      .toList();
  List<dynamic> get _shownSlots => _slots
      .where((r) =>
          _query.trim().isEmpty ||
          (r is Map &&
              [r['student_name'], r['teacher_name'], r['status']].any((v) =>
                  v
                      ?.toString()
                      .toLowerCase()
                      .contains(_query.trim().toLowerCase()) ==
                  true)))
      .toList();
  List<dynamic> get _shownSurveys => _surveys
      .where((r) =>
          _query.trim().isEmpty ||
          (r is Map &&
              [r['title'], r['audience']].any((v) =>
                  v
                      ?.toString()
                      .toLowerCase()
                      .contains(_query.trim().toLowerCase()) ==
                  true)))
      .toList();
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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      if (_tab == 'Incidents') {
        final res = await ApiService().get(
          '/campus/incidents',
          queryParams: {
            if (_statusFilter != 'All') 'status': _statusFilter.toLowerCase(),
          },
        );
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
    final values = await showEduFlowForm<Map<String, dynamic>>(
      context: context,
      builder: (ctx) =>
          _IncidentDialog(students: _students, severities: _severities),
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

  Future<bool> _resolveIncident(Map<String, dynamic> incident) async {
    final closing = incident['status'] != 'closed';
    final values = await showEduFlowForm<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _ResolveIncidentDialog(
        closing: closing,
        actionTaken: incident['action_taken']?.toString() ?? '',
        studentName: incident['student_name']?.toString() ?? 'Student',
        incidentDate: _day(incident['incident_date']),
      ),
    );
    if (values == null) return false;
    try {
      await ApiService().put('/campus/incidents/${incident['id']}', values);
      _toast(closing ? 'Incident closed' : 'Incident reopened');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<void> _requestSlot() async {
    await _loadPeople();
    if (!mounted) return;
    final values = await showEduFlowForm<Map<String, dynamic>>(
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

  Future<bool> _decideSlot(Map<String, dynamic> slot, String status) async {
    try {
      await ApiService().put('/campus/ptm/slots/${slot['id']}', {
        'status': status,
      });
      _toast('Slot $status');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<void> _newSurvey() async {
    final values = await showEduFlowForm<Map<String, dynamic>>(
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
      final res = await ApiService().get(
        '/campus/surveys/${survey['id']}/summary',
      );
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
      refreshEnabled: !_isLoading,
      floatingActionButton: _fabFor(canManage, canRunSurveys),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: LayoutBuilder(builder: (context, constraints) {
          // A short/landscape content pane cannot spend four vertical rows on
          // controls. Size against this pane (not the overall display): the
          // same search, record count, tabs and filter share two rows only
          // when they can fit, preserving an unobstructed scroll extent.
          final shortWide =
              constraints.maxHeight < 360 && constraints.maxWidth >= 560;
          final search = RoundedExpandableSearch(
            key: _searchKey,
            controller: _searchController,
            initiallyExpanded: true,
            hintText: 'Search campus records…',
            tooltip: 'Search campus records',
            onChanged: (q) => setState(() => _query = q),
          );
          final count = Text(
            'Records: ${(_tab == 'Incidents' ? _shownIncidents : _tab == 'PTM slots' ? _shownSlots : _shownSurveys).length}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          );
          final tabs = EduFlowFilterTabs<String>(
            items: _tabs,
            selectedItem: _tab,
            labelBuilder: (t) => t,
            onSelected: (t) {
              setState(() => _tab = t);
              _load();
            },
          );
          final status = EduFlowFilterMenu<String>(
            items: const ['All', 'Open', 'Closed'],
            selectedItem: _statusFilter,
            labelBuilder: (t) => t,
            onSelected: (t) {
              setState(() => _statusFilter = t);
              _load();
            },
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (shortWide)
                Row(
                  children: [
                    Expanded(flex: 3, child: search),
                    if (!_isLoading) ...[
                      const SizedBox(width: 12),
                      Flexible(
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: count,
                        ),
                      ),
                    ],
                  ],
                )
              else ...[
                search,
                const SizedBox(height: 10),
                if (!_isLoading) count,
              ],
              SizedBox(height: shortWide ? 8 : 10),
              if (shortWide && _tab == 'Incidents')
                Row(
                  children: [
                    Expanded(flex: 3, child: tabs),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: status,
                      ),
                    ),
                  ],
                )
              else ...[
                tabs,
                if (_tab == 'Incidents') ...[
                  const SizedBox(height: 12),
                  status,
                ],
              ],
              SizedBox(height: shortWide ? 8 : 16),
              Expanded(
                child: _isLoading
                    ? const Center(child: EduFlowLoadingIndicator())
                    : _tab == 'Incidents'
                        ? _incidentsList(canManage, isDark)
                        : _tab == 'PTM slots'
                            ? _slotsList(canManage, isDark)
                            : _surveysList(canRunSurveys, isDark),
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget? _fabFor(bool canManage, bool canRunSurveys) {
    if (_tab == 'Incidents' && canManage) {
      return EduFlowAdaptiveFab(
        onPressed: _reportIncident,
        icon: const EduFlowIcon(Icons.add),
        label: const Text('Report an incident'),
      );
    }
    if (_tab == 'PTM slots') {
      return EduFlowAdaptiveFab(
        onPressed: _requestSlot,
        icon: const EduFlowIcon(Icons.add),
        label: const Text('Request a slot'),
      );
    }
    if (_tab == 'Surveys' && canRunSurveys) {
      return EduFlowAdaptiveFab(
        onPressed: _newSurvey,
        icon: const EduFlowIcon(Icons.add),
        label: const Text('New survey'),
      );
    }
    return null;
  }

  Widget _empty(String message, bool isDark) => ServiceDirectoryEmpty(
        icon: _tab == 'Incidents'
            ? Icons.report_gmailerrorred_rounded
            : _tab == 'PTM slots'
                ? Icons.event_available_rounded
                : Icons.poll_rounded,
        title: _query.trim().isNotEmpty
            ? 'No matching records.'
            : 'No records yet',
        message: _query.trim().isNotEmpty ? null : message,
      );

  Widget _incidentsList(bool canManage, bool isDark) {
    if (_shownIncidents.isEmpty) {
      return _empty(
        'No incidents recorded here. An incident is the student, what happened, how serious it was and what the school did about it.',
        isDark,
      );
    }
    return EduFlowPagedModuleList(
      key: const ValueKey('campus-incidents'),
      resetKey: '$_query:$_statusFilter',
      totalItems: _shownIncidents.length,
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (context, i) {
        final incident = _shownIncidents[i] as Map<String, dynamic>;
        final rawSeverity = incident['severity']?.toString() ?? '';
        final severity = switch (rawSeverity) {
          'low' || 'minor' => 'Minor',
          'medium' || 'moderate' => 'Moderate',
          'high' || 'serious' => 'Serious',
          _ => rawSeverity.isEmpty ? 'Not recorded' : rawSeverity
        };
        final closed = incident['status'] == 'closed';
        final title =
            '${incident['student_name'] ?? 'Student name unavailable'}';
        final recordActions = <ModuleDirectoryAction>[
          if (canManage)
            ModuleDirectoryAction(
                closed
                    ? Icons.lock_open_rounded
                    : Icons.check_circle_outline_rounded,
                closed ? 'Reopen' : 'Close with an action taken',
                () => _resolveIncident(incident),
                runFromDetail: () => _resolveIncident(incident))
        ];
        void open([Object? identity]) => showReadOnlyRecord(context,
            titleHeroTag: identity,
            heading: 'Incident details',
            title: title,
            icon: Icons.report_gmailerrorred_rounded,
            fields: {
              'Class': incident['class_name'],
              'Date': _day(incident['incident_date']),
              'Category': incident['category'],
              'Severity': severity,
              'Description': incident['description'],
              'Action taken': incident['action_taken'],
              'Status': closed ? 'Closed' : 'Open',
            },
            actions: recordActions);
        return ModuleDirectoryRow(
          title: title,
          icon: Icons.report_gmailerrorred_rounded,
          caption:
              '${closed ? 'Closed' : 'Open'} · ${incident['category'] ?? severity}',
          captionColor: isDark
              ? (closed ? Colors.green.shade300 : Colors.orange.shade300)
              : (closed ? Colors.green.shade800 : Colors.orange.shade900),
          menuTooltip: 'Incident actions',
          onOpenWithIdentity: open,
          actions: recordActions,
        );
      },
    );
  }

  Widget _slotsList(bool canManage, bool isDark) {
    if (_shownSlots.isEmpty) {
      return _empty(
        'No parent-teacher slots yet. A slot is a teacher, a student, a date and a time, and the teacher or the office confirms it.',
        isDark,
      );
    }
    return EduFlowPagedModuleList(
      key: const ValueKey('campus-slots'),
      resetKey: '$_query:$_statusFilter',
      totalItems: _shownSlots.length,
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (context, i) {
        final slot = _shownSlots[i] as Map<String, dynamic>;
        final status = slot['status']?.toString() ?? 'requested';
        final title = '${slot['student_name'] ?? 'Student name unavailable'}';
        final recordActions = <ModuleDirectoryAction>[
          if (canManage &&
              (status == 'requested' || status == 'confirmed')) ...[
            if (status == 'requested')
              ModuleDirectoryAction(Icons.check_circle_outline_rounded,
                  'Confirm', () => _decideSlot(slot, 'confirmed'),
                  runFromDetail: () => _decideSlot(slot, 'confirmed')),
            if (status == 'confirmed')
              ModuleDirectoryAction(Icons.check_rounded, 'Done',
                  () => _decideSlot(slot, 'completed'),
                  runFromDetail: () => _decideSlot(slot, 'completed')),
            ModuleDirectoryAction(Icons.close_rounded, 'Cancel appointment',
                () => _decideSlot(slot, 'cancelled'),
                destructive: true,
                runFromDetail: () => _decideSlot(slot, 'cancelled')),
          ]
        ];
        void open([Object? identity]) => showReadOnlyRecord(context,
            titleHeroTag: identity,
            heading: 'Parent-teacher slot',
            title: title,
            icon: Icons.event_available_rounded,
            fields: {
              'Teacher': slot['teacher_name'],
              'Date': _day(slot['meeting_date']),
              'Time': '${slot['start_time'] ?? ''} – ${slot['end_time'] ?? ''}',
              'Notes': slot['notes'],
              'Status': status,
            },
            actions: recordActions);
        return ModuleDirectoryRow(
          title: title,
          icon: Icons.event_available_rounded,
          caption:
              '${_day(slot['meeting_date'])} · ${slot['start_time'] ?? ''} · $status',
          captionColor: status == 'cancelled'
              ? (isDark ? Colors.red.shade300 : Colors.red.shade800)
              : status == 'confirmed' || status == 'completed'
                  ? (isDark ? Colors.green.shade300 : Colors.green.shade800)
                  : null,
          menuTooltip: 'Slot actions',
          onOpenWithIdentity: open,
          actions: recordActions,
        );
      },
    );
  }

  Widget _surveysList(bool canRunSurveys, bool isDark) {
    if (_shownSurveys.isEmpty) {
      return _empty(
        'No surveys yet. A survey is a short set of questions sent to parents, students or staff, with the answers tallied here.',
        isDark,
      );
    }
    return EduFlowPagedModuleList(
      key: const ValueKey('campus-surveys'),
      resetKey: '$_query:$_statusFilter',
      totalItems: _shownSurveys.length,
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (context, i) {
        final survey = _shownSurveys[i] as Map<String, dynamic>;
        final open = survey['is_open'] == true;
        final title = survey['title']?.toString() ?? 'Survey';
        final recordActions = <ModuleDirectoryAction>[
          if (canRunSurveys)
            ModuleDirectoryAction(
                Icons.poll_rounded, 'Results', () => _surveySummary(survey),
                runFromDetail: () async {
              await _surveySummary(survey);
              return false;
            })
        ];
        void openDetails([Object? identity]) => showReadOnlyRecord(context,
            titleHeroTag: identity,
            heading: 'Survey details',
            title: title,
            icon: Icons.poll_rounded,
            fields: {
              'Audience': survey['audience'] ?? 'parents',
              'Questions': survey['question_count'] ?? 0,
              'Responses': survey['response_count'] ?? 0,
              'Status': open ? 'Open' : 'Closed',
            },
            actions: recordActions);
        return ModuleDirectoryRow(
          title: title,
          icon: Icons.poll_rounded,
          caption:
              '${open ? 'Open' : 'Closed'} · ${survey['response_count'] ?? 0} response(s)',
          captionColor: open
              ? (isDark ? Colors.green.shade300 : Colors.green.shade800)
              : null,
          menuTooltip: 'Survey actions',
          onOpenWithIdentity: openDetails,
          actions: recordActions,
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
  final _category = TextEditingController();
  final _description = TextEditingController();
  final _action = TextEditingController();
  int? _studentId;
  String _severity = 'minor';
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _category.dispose();
    _description.dispose();
    _action.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = _studentId != null &&
        _category.text.trim().isNotEmpty &&
        _description.text.trim().isNotEmpty;
    return EduFlowDirtyGuard(
        dirty: _studentId != null ||
            _severity != 'minor' ||
            [_category, _description, _action].any((c) => c.text.isNotEmpty) ||
            !DateUtils.isSameDay(_date, DateTime.now()),
        child: EduFlowFormSheet(
          title: 'Report an incident',
          icon: Icons.fact_check_outlined,
          body: Form(
            key: _formKey,
            onChanged: () => setState(() {}),
            autovalidateMode: AutovalidateMode.onUnfocus,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                EduFlowSearchSelect<int>(
                  value: _studentId,
                  validator: (v) => v == null ? 'Choose the student' : null,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  decoration: const InputDecoration(
                      label:
                          StudentFormLabel('Choose a student', required: true),
                      prefixIcon: EduFlowIcon(Icons.person_search_outlined)),
                  items: widget.students
                      .map((student) => DropdownMenuItem<int>(
                            value: student['id'] as int,
                            child: Text([
                              student['full_name']?.toString() ?? 'Student',
                              if (student['roll_number'] != null)
                                'roll ${student['roll_number']}',
                            ].join(' · ')),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _studentId = v),
                ),
                const SizedBox(height: 8),
                EduFlowSearchSelect<String>(
                  initialValue: _severity,
                  decoration: const InputDecoration(labelText: 'Severity'),
                  items: widget.severities
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) => setState(() => _severity = v ?? 'minor'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showEduFlowDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) setState(() => _date = picked);
                  },
                  icon: const EduFlowIcon(
                    Icons.calendar_today_rounded,
                    size: 16,
                  ),
                  label: Text(_date.toIso8601String().split('T').first),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _category,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Category', required: true),
                    hintText: 'e.g. Uniform, Lateness',
                  ),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter a category' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _description,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      label: StudentFormLabel('What happened', required: true)),
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Describe what happened'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _action,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Action taken (optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              icon: const EduFlowIcon(Icons.fact_check_outlined),
              onPressed: !valid
                  ? null
                  : () {
                      if (!_formKey.currentState!.validate()) return;
                      if (_studentId == null) {
                        EduFlowToast.show(context, 'Choose the student');
                        return;
                      }
                      Navigator.pop(context, {
                        'student_id': _studentId,
                        'severity': _severity,
                        'incident_date':
                            _date.toIso8601String().split('T').first,
                        if (_category.text.trim().isNotEmpty)
                          'category': _category.text.trim(),
                        if (_description.text.trim().isNotEmpty)
                          'description': _description.text.trim(),
                        if (_action.text.trim().isNotEmpty)
                          'action_taken': _action.text.trim(),
                      });
                    },
              label: const Text('Record incident'),
            ),
          ],
        ));
  }
}

class _ResolveIncidentDialog extends StatefulWidget {
  const _ResolveIncidentDialog({
    required this.closing,
    required this.actionTaken,
    required this.studentName,
    required this.incidentDate,
  });

  final bool closing;
  final String actionTaken, studentName, incidentDate;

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
    return EduFlowDirtyGuard(
        dirty: _action.text != widget.actionTaken,
        child: EduFlowFormSheet(
          title:
              widget.closing ? 'Close this incident' : 'Reopen this incident',
          icon: Icons.fact_check_outlined,
          subtitle: '${widget.studentName} · ${widget.incidentDate}',
          body: Column(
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
                onChanged: (_) => setState(() {}),
                maxLines: 3,
                decoration: InputDecoration(
                    label: StudentFormLabel('Action taken',
                        required: widget.closing)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              icon: const EduFlowIcon(Icons.check_rounded),
              onPressed: widget.closing && _action.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(context, {
                        'status': widget.closing ? 'closed' : 'open',
                        if (_action.text.trim().isNotEmpty)
                          'action_taken': _action.text.trim(),
                      }),
              label: Text(widget.closing ? 'Close incident' : 'Reopen'),
            ),
          ],
        ));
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

  Future<void> _pickTime(TextEditingController controller) async {
    final parts = controller.text.split(':');
    final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(
            hour: int.tryParse(parts.first) ?? 9,
            minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0));
    if (picked == null || !mounted) return;
    setState(() => controller.text =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
  }

  @override
  Widget build(BuildContext context) {
    final valid = _teacherId != null &&
        _studentId != null &&
        _timeCheck(_start.text) == null &&
        _timeCheck(_end.text) == null &&
        _end.text.compareTo(_start.text) > 0;
    return EduFlowDirtyGuard(
        dirty: _teacherId != null ||
            _studentId != null ||
            _notes.text.isNotEmpty ||
            _start.text != '09:00' ||
            _end.text != '09:15' ||
            !DateUtils.isSameDay(_date, DateTime.now()),
        child: EduFlowFormSheet(
          title: 'Request a parent-teacher slot',
          icon: Icons.fact_check_outlined,
          body: Form(
            key: _formKey,
            onChanged: () => setState(() {}),
            autovalidateMode: AutovalidateMode.onUnfocus,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EduFlowSearchSelect<int>(
                    initialValue: _teacherId,
                    validator: (v) => v == null ? 'Choose a teacher' : null,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        label: StudentFormLabel('Teacher', required: true)),
                    items: widget.staff
                        .map(
                          (person) => DropdownMenuItem<int>(
                            value: person['id'] as int,
                            child: Text(
                              person['full_name']?.toString() ?? 'Staff',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _teacherId = v),
                  ),
                  const SizedBox(height: 10),
                  EduFlowSearchSelect<int>(
                    initialValue: _studentId,
                    validator: (v) => v == null ? 'Choose a student' : null,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        label: StudentFormLabel('Student', required: true)),
                    items: widget.students
                        .map(
                          (student) => DropdownMenuItem<int>(
                            value: student['id'] as int,
                            child: Text(
                              [
                                student['full_name']?.toString() ?? 'Student',
                                if (student['class_name'] != null)
                                  student['class_name'].toString(),
                              ].join(' · '),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _studentId = v),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showEduFlowDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) setState(() => _date = picked);
                    },
                    icon: const EduFlowIcon(
                      Icons.calendar_today_rounded,
                      size: 16,
                    ),
                    label: Text(_date.toIso8601String().split('T').first),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: _start,
                          readOnly: true,
                          onTap: () => _pickTime(_start),
                          decoration: const InputDecoration(
                              label: StudentFormLabel('Start', required: true)),
                          validator: _timeCheck,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: _end,
                          readOnly: true,
                          onTap: () => _pickTime(_end),
                          decoration: const InputDecoration(
                              label: StudentFormLabel('End', required: true)),
                          validator: (v) =>
                              _timeCheck(v) ??
                              ((v ?? '').compareTo(_start.text) <= 0
                                  ? 'End after start'
                                  : null),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _notes,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              icon: const EduFlowIcon(Icons.event_available_rounded),
              onPressed: !valid
                  ? null
                  : () {
                      if (!_formKey.currentState!.validate()) return;
                      if (_teacherId == null || _studentId == null) {
                        EduFlowToast.show(
                            context, 'Choose a teacher and a student');
                        return;
                      }
                      Navigator.pop(context, {
                        'teacher_user_id': _teacherId,
                        'student_id': _studentId,
                        'meeting_date':
                            _date.toIso8601String().split('T').first,
                        'start_time': _start.text.trim(),
                        'end_time': _end.text.trim(),
                        if (_notes.text.trim().isNotEmpty)
                          'notes': _notes.text.trim(),
                      });
                    },
              label: const Text('Request slot'),
            ),
          ],
        ));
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
    final questions = _questions.text
        .split('\n')
        .map((q) => q.trim())
        .where((q) => q.isNotEmpty)
        .toList();
    final valid = _title.text.trim().isNotEmpty && questions.isNotEmpty;
    return EduFlowDirtyGuard(
        dirty: _title.text.isNotEmpty ||
            _questions.text.isNotEmpty ||
            _audience != 'parents',
        child: EduFlowFormSheet(
          title: 'New survey',
          icon: Icons.fact_check_outlined,
          body: Form(
            key: _formKey,
            onChanged: () => setState(() {}),
            autovalidateMode: AutovalidateMode.onUnfocus,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _title,
                  decoration: const InputDecoration(
                      label: StudentFormLabel('Title', required: true)),
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Give the survey a title'
                      : null,
                ),
                const SizedBox(height: 10),
                EduFlowSearchSelect<String>(
                  initialValue: _audience,
                  decoration: const InputDecoration(labelText: 'Who is it for'),
                  items: const [
                    DropdownMenuItem(value: 'parents', child: Text('Parents')),
                    DropdownMenuItem(
                        value: 'students', child: Text('Students')),
                    DropdownMenuItem(value: 'staff', child: Text('Staff')),
                  ],
                  onChanged: (v) => setState(() => _audience = v ?? 'parents'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _questions,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Questions, one per line',
                        required: true),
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
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              icon: const EduFlowIcon(Icons.add_rounded),
              onPressed: !valid
                  ? null
                  : () {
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
              label: const Text('Create survey'),
            ),
          ],
        ));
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
    final tally = <dynamic, dynamic>{
      if (data['tally'] is Map) ...data['tally'] as Map
    };
    final questions = survey['questions'];
    if (questions is List) {
      for (final question in questions) {
        final label = question is Map
            ? question['text'] ?? question['question']
            : question;
        if (label != null) tally.putIfAbsent(label, () => const {});
      }
    }
    final expected =
        int.tryParse('${survey['question_count']}') ?? tally.length;
    return AlertDialog(
      title: Text(survey['title']?.toString() ?? 'Survey'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${data['response_count'] ?? 0} response(s)',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (expected > tally.length)
                Text(
                    '${expected - tally.length} additional question results were not supplied.'),
              if (tally.isEmpty)
                const Text('No answers yet.', style: TextStyle(fontSize: 13))
              else
                ...tally.entries.map((entry) {
                  final answers =
                      entry.value is Map ? entry.value as Map : const {};
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.key.toString(),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (answers.isEmpty) const Text('No answers yet.'),
                        ...answers.entries.map(
                          (a) => Text(
                            '${a.key} · ${a.value}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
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
