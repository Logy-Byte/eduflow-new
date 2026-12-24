import '../core/responsive_layout.dart';
import '../widgets/eduflow_date_picker.dart';
import 'package:intl/intl.dart';
import '../widgets/eduflow_edit_guard.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import 'package:flutter/material.dart';
import '../widgets/student_form_controls.dart';
import '../widgets/eduflow_spring_switch.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_icon.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_search_select.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/read_only_record_page.dart';

/// Arranged covers use the shared directory and protected create sheet.
class SubstitutionScreen extends StatefulWidget {
  const SubstitutionScreen({super.key});
  @override
  State<SubstitutionScreen> createState() => _SubstitutionScreenState();
}

class _SubstitutionScreenState extends State<SubstitutionScreen> {
  bool _isLoading = true, _busy = false;
  DateTime _date = DateTime.now();
  String _query = '';
  List<Map<String, dynamic>> _staff = [], _arranged = [];
  String get _isoDate => _date.toIso8601String().split('T').first;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _toast(String message) {
    if (mounted) EduFlowToast.show(context, message);
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    final date = _isoDate;
    try {
      final results = await Future.wait([
        ApiService().get('/users'),
        ApiService().get('/substitutions', queryParams: {'cover_date': date}),
      ]);
      if (!mounted || date != _isoDate) return;
      setState(() {
        _staff = (results[0] is List ? results[0] as List : [])
            .cast<Map<String, dynamic>>();
        _arranged = (results[1] is List ? results[1] as List : [])
            .cast<Map<String, dynamic>>();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || date != _isoDate) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  bool _canArrange() {
    if (!mounted || _busy) return false;
    final auth = context.read<AuthProvider>();
    return auth.hasPermission('timetable.manage') ||
        auth.hasPermission('settings.manage');
  }

  Future<void> _add() async {
    if (!_canArrange()) return;
    final result = await showEduFlowForm<Map<String, dynamic>>(
        context: context,
        builder: (_) => _CoverForm(date: _isoDate, staff: _staff));
    if (!mounted || result == null || !_canArrange()) return;
    setState(() => _busy = true);
    try {
      await ApiService().post('/substitutions', result);
      _toast(result['notify'] == true
          ? 'Cover saved and the class told'
          : 'Cover saved');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _remove(Map<String, dynamic> row) async {
    bool allowed() {
      if (!mounted || _busy) return false;
      final auth = context.read<AuthProvider>();
      return auth.hasPermission('timetable.manage') ||
          auth.hasPermission('settings.manage');
    }

    if (!allowed()) return false;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              scrollable: true,
              title: const Text('Remove cover?'),
              content: Text(
                  'Remove the arranged cover for ${row['absent_teacher_name'] ?? 'this teacher'} (period ${row['period_number'] ?? 'not specified'})?'),
              actions: [
                TextButton.icon(
                    onPressed: () => Navigator.pop(ctx, false),
                    icon: const EduFlowIcon(Icons.close_rounded, size: 18),
                    label: const Text('Cancel')),
                FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: Theme.of(ctx).colorScheme.error,
                        foregroundColor: Theme.of(ctx).colorScheme.onError),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      EduFlowIcon(Icons.delete_outline, size: 18),
                      SizedBox(width: 8),
                      Flexible(child: Text('Remove cover'))
                    ])),
              ],
            ));
    if (confirmed != true || !allowed()) return false;
    setState(() => _busy = true);
    try {
      await ApiService().delete('/substitutions/${row['id']}');
      _toast('Cover removed');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canArrange = auth.hasPermission('timetable.manage') ||
        auth.hasPermission('settings.manage');
    final shown = _arranged
        .where((row) => [
              'absent_teacher_name',
              'substitute_teacher_name',
              'class_name',
              'subject_name',
              'period_number'
            ].any((key) => '${row[key] ?? ''}'
                .toLowerCase()
                .contains(_query.toLowerCase().trim())))
        .toList();
    return EduFlowModuleScaffold(
        maxContentWidth: EduFlowResponsive.directoryMaxWidth,
        title: 'Teacher substitution',
        subtitle: 'Cover when a teacher is away, and the class told',
        icon: Icons.swap_horiz_rounded,
        onReload: _load,
        refreshEnabled: !_isLoading && !_busy,
        floatingActionButton: canArrange
            ? EduFlowAdaptiveFab(
                onPressed: _busy || _isLoading ? null : _add,
                icon: const EduFlowIcon(Icons.add),
                label: const Text('Arrange cover'))
            : null,
        body: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              RoundedExpandableSearch(
                  initiallyExpanded: true,
                  hintText: 'Search cover…',
                  tooltip: 'Search cover',
                  onChanged: (q) => setState(() => _query = q)),
              const SizedBox(height: 10),
              Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showEduFlowDatePicker(
                              context: context,
                              initialDate: _date,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2100));
                          if (!mounted || picked == null) return;
                          setState(() => _date = picked);
                          await _load();
                        },
                        icon: const EduFlowIcon(Icons.calendar_today_rounded,
                            size: 18),
                        label: Text(DateFormat('dd MMM yyyy').format(_date))),
                    if (!_isLoading)
                      Text('Records: ${shown.length}',
                          style: Theme.of(context).textTheme.bodySmall),
                  ]),
              const SizedBox(height: 12),
              Expanded(
                  child: _isLoading
                      ? const Center(child: EduFlowLoadingIndicator())
                      : shown.isEmpty
                          ? ServiceDirectoryEmpty(
                              icon: Icons.swap_horiz_rounded,
                              title: _query.isEmpty
                                  ? 'No cover arranged for this day yet.'
                                  : 'No matching covers')
                          : EduFlowPagedModuleList(
                              resetKey: '$_date:$_query',
                              totalItems: shown.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (_, i) {
                                final row = shown[i];
                                final title =
                                    '${row['absent_teacher_name'] ?? 'Teacher'} away · ${row['substitute_teacher_name'] ?? ''} covers';
                                final recordActions = <ModuleDirectoryAction>[
                                  if (canArrange)
                                    ModuleDirectoryAction(Icons.delete_outline,
                                        'Remove cover', () => _remove(row),
                                        destructive: true,
                                        runFromDetail: () => _remove(row))
                                ];
                                void open([Object? identity]) =>
                                    showReadOnlyRecord(context,
                                        titleHeroTag: identity,
                                        heading: 'Substitution details',
                                        title: title,
                                        icon: Icons.person_pin_circle_rounded,
                                        fields: {
                                          'Class': row['class_name'],
                                          'Subject': row['subject_name'],
                                          'Period': row['period_number'],
                                          'Time':
                                              '${row['start_time'] ?? ''}–${row['end_time'] ?? ''}',
                                          'Date': DateFormat('dd MMM yyyy')
                                              .format(DateTime.tryParse(
                                                      '${row['cover_date']}') ??
                                                  _date),
                                          'Notification':
                                              row['notified'] == true
                                                  ? 'Class told'
                                                  : 'Not notified',
                                        },
                                        actions: recordActions);
                                return ModuleDirectoryRow(
                                  title: title,
                                  icon: Icons.person_pin_circle_rounded,
                                  caption:
                                      'Period ${row['period_number'] ?? ''}',
                                  menuTooltip: 'Cover actions',
                                  onOpenWithIdentity: open,
                                  actions: recordActions,
                                );
                              })),
            ])));
  }
}

class _CoverForm extends StatefulWidget {
  const _CoverForm({required this.date, required this.staff});
  final String date;
  final List<Map<String, dynamic>> staff;
  @override
  State<_CoverForm> createState() => _CoverFormState();
}

class _CoverFormState extends State<_CoverForm> {
  int? _absentId;
  final _absentKey = GlobalKey<FormFieldState<int>>();
  bool _coverRequiredError = false;
  bool _notify = false, _busy = false, _dirty = false;
  bool get _valid =>
      _absentId != null &&
      _coverChoice.values.any((id) => id != null && id != _absentId);
  final _reason = TextEditingController();
  List<Map<String, dynamic>> _periods = [];
  final Map<int, int?> _coverChoice = {};
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _findPeriods() async {
    _absentKey.currentState?.validate();
    if (_absentId == null) {
      EduFlowToast.show(context, 'Choose the teacher who is away');
      return;
    }
    final id = _absentId;
    setState(() => _busy = true);
    try {
      final res = await ApiService()
          .get('/substitutions/absent/$id?cover_date=${widget.date}');
      if (!mounted || id != _absentId) return;
      setState(() {
        _periods =
            (res is Map && res['periods'] is List ? res['periods'] as List : [])
                .cast<Map<String, dynamic>>();
        _coverChoice.clear();
        _coverRequiredError = false;
      });
      if (_periods.isEmpty)
        EduFlowToast.show(context, 'That teacher has no periods on this day');
    } catch (e) {
      if (mounted) EduFlowToast.show(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final covers = _coverChoice.entries
        .where((e) => e.value != null && e.value != _absentId)
        .map((e) =>
            {'timetable_slot_id': e.key, 'substitute_teacher_id': e.value})
        .toList();
    if (covers.isEmpty) {
      _absentKey.currentState?.validate();
      setState(() => _coverRequiredError = true);
      EduFlowToast.show(context, 'Name who covers at least one period');
      return;
    }
    if (_notify) {
      final consent = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('Tell the affected classes?'),
                  content: Text(
                      'Save ${covers.length} chosen cover period(s) and send a notice to the affected classes.'),
                  actions: [
                    TextButton.icon(
                        onPressed: () => Navigator.pop(ctx, false),
                        icon: const EduFlowIcon(Icons.close_rounded, size: 18),
                        label: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Save and notify'))
                  ]));
      if (consent != true || !mounted) return;
    }
    Navigator.pop(context, {
      'absent_teacher_id': _absentId,
      'cover_date': widget.date,
      'reason': _reason.text.trim().isEmpty ? null : _reason.text.trim(),
      'notify': _notify,
      'covers': covers
    });
  }

  @override
  Widget build(BuildContext context) => EduFlowDirtyGuard(
      dirty: _dirty,
      saving: _busy,
      child: EduFlowFormSheet(
          onClose: () => Navigator.of(context).maybePop(),
          title: 'Arrange cover',
          subtitle: DateTime.tryParse(widget.date) == null
              ? widget.date
              : DateFormat('dd MMM yyyy').format(DateTime.parse(widget.date)),
          icon: Icons.swap_horiz_rounded,
          body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                EduFlowSearchSelect<int>(
                    key: _absentKey,
                    validator: (v) =>
                        v == null ? 'Choose the teacher who is away' : null,
                    searchTitle: 'Choose teacher',
                    value: _absentId,
                    decoration: const InputDecoration(
                        label: StudentFormLabel('Teacher who is away',
                            required: true)),
                    items: widget.staff
                        .map((p) => DropdownMenuItem<int>(
                            value: p['id'] as int,
                            child: Text(p['full_name']?.toString() ?? 'Staff')))
                        .toList(),
                    onChanged: _busy
                        ? null
                        : (v) => setState(() {
                              _dirty = true;
                              _absentId = v;
                              _periods = [];
                              _coverChoice.clear();
                              _coverRequiredError = false;
                            })),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                    onPressed: _busy ? null : _findPeriods,
                    icon: const EduFlowIcon(Icons.search_rounded, size: 18),
                    label: const Text('Find periods')),
                const SizedBox(height: 12),
                TextField(
                    controller: _reason,
                    onChanged: (_) => setState(() => _dirty = true),
                    decoration: const InputDecoration(
                        labelText: 'Reason (optional)',
                        hintText: 'e.g. training, official duty')),
                EduFlowSpringSwitchTile(
                    contentPadding: EdgeInsets.zero,
                    value: _notify,
                    onChanged: (v) => setState(() {
                          _dirty = true;
                          _notify = v;
                        }),
                    title: const Text('Tell the affected classes')),
                for (final period in _periods) ...[
                  const SizedBox(height: 10),
                  Text(
                      'Period ${period['period_number']} · ${period['start_time']}–${period['end_time']}${period['class_name'] != null ? ' · ${period['class_name']}' : ''}${period['subject_name'] != null ? ' · ${period['subject_name']}' : ''}'),
                  const SizedBox(height: 6),
                  if (period['already_covered'] == true)
                    const Text('Already covered')
                  else
                    EduFlowSearchSelect<int>(
                        value: _coverChoice[period['timetable_slot_id']],
                        decoration:
                            const InputDecoration(labelText: 'Covered by'),
                        items: (period['free_teachers'] is List
                                ? period['free_teachers'] as List
                                : const [])
                            .where((raw) => raw['id'] != _absentId)
                            .map((raw) => DropdownMenuItem<int>(
                                value: raw['id'] as int,
                                child: Text(
                                    raw['full_name']?.toString() ?? 'Staff')))
                            .toList(),
                        onChanged: (v) => setState(() {
                              _dirty = true;
                              _coverChoice[period['timetable_slot_id'] as int] =
                                  v;
                              _coverRequiredError = _coverRequiredError &&
                                  !_coverChoice.values.any((c) => c != null);
                            })),
                ],
                AnimatedSize(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  child: _coverRequiredError
                      ? Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text('Name who covers at least one period',
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                  fontSize: 12)))
                      : const SizedBox.shrink(),
                ),
              ]),
          actions: [
            TextButton(
                onPressed:
                    _busy ? null : () => Navigator.of(context).maybePop(),
                child: const Text('Cancel')),
            FilledButton.icon(
                onPressed: _busy || !_valid ? null : _save,
                icon: const EduFlowIcon(Icons.check_rounded, size: 18),
                label: const Text('Save cover'))
          ]));
}
