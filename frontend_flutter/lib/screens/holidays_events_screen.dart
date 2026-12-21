import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';

/// Holidays, custom holidays, sports events and cultural activities in one
/// month calendar. Staff with the events permission add and edit; everyone
/// else reads what is published for them.
class HolidaysEventsScreen extends StatefulWidget {
  const HolidaysEventsScreen({super.key, this.mode = 'holidays'});

  /// 'holidays' shows school and custom holidays only; 'events' shows sports,
  /// cultural, exam, meeting and other entries. Both read the same table.
  final String mode;

  @override
  State<HolidaysEventsScreen> createState() => _HolidaysEventsScreenState();
}

class _HolidaysEventsScreenState extends State<HolidaysEventsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);
  bool _loading = true;
  String? _error;
  List<dynamic> _events = [];
  Map<String, dynamic> _summary = {};
  DateTime? _selectedDay;
  bool _calendarView = true;

  static const Map<String, String> _typeLabels = {
    'holiday': 'Holiday',
    'custom_holiday': 'Custom holiday',
    'sports': 'Sports event',
    'cultural': 'Cultural activity',
    'exam': 'Exam',
    'meeting': 'Meeting',
    'other': 'Other',
  };

  static const Map<String, Color> _typeColors = {
    'holiday': Color(0xFF10B981),
    'custom_holiday': Color(0xFF0EA5E9),
    'sports': Color(0xFFF59E0B),
    'cultural': Color(0xFF8B5CF6),
    'exam': Color(0xFFEF4444),
    'meeting': Color(0xFF64748B),
    'other': Color(0xFF94A3B8),
  };

  String get _monthKey => DateFormat('yyyy-MM').format(_month);

  bool get _isHolidays => widget.mode == 'holidays';

  Set<String> get _modeTypes =>
      _isHolidays ? {'holiday', 'custom_holiday'} : {'sports', 'cultural', 'exam', 'meeting', 'other'};

  String get _screenTitle => _isHolidays ? 'Holidays' : 'Events';

  String? _typeFilter;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService().get('/events', queryParams: {'month': _monthKey}),
        ApiService().get('/events/summary', queryParams: {'month': _monthKey}),
      ]);
      if (!mounted) return;
      final all = (results[0] as List?) ?? [];
      setState(() {
        _events = all
            .where((e) => _modeTypes.contains((e['event_type'] ?? '').toString()))
            .toList();
        _summary = (results[1] as Map?)?.cast<String, dynamic>() ?? {};
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta, 1);
      _selectedDay = null;
    });
    _load();
  }

  void _toast(String message, {ToastType? type}) {
    if (!mounted) return;
    EduFlowToast.show(context, message, type: type);
  }

  DateTime _parseDate(dynamic value) {
    if (value is String && value.isNotEmpty) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return DateTime(parsed.year, parsed.month, parsed.day);
    }
    return DateTime.now();
  }

  bool _onDay(dynamic event, DateTime day) {
    final start = _parseDate(event['start_date']);
    final end = event['end_date'] == null ? start : _parseDate(event['end_date']);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  List<dynamic> _visibleEvents() => _typeFilter == null
      ? _events
      : _events.where((e) => (e['event_type'] ?? '').toString() == _typeFilter).toList();

  List<dynamic> _eventsOn(DateTime day) => _visibleEvents()
      .where((e) => _onDay(e, DateTime(day.year, day.month, day.day)))
      .toList();

  Future<void> _openForm({Map<String, dynamic>? existing, DateTime? initialDate}) async {
    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _EventFormDialog(
        existing: existing,
        initialDate: initialDate,
        allowedTypes: _modeTypes.toList(),
        defaultType: _isHolidays ? 'holiday' : 'sports',
      ),
    );
    if (body == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/events', body);
        _toast('Event added', type: ToastType.success);
      } else {
        await ApiService().put('/events/${existing['id']}', body);
        _toast('Event updated', type: ToastType.success);
      }
      await _load();
    } catch (e) {
      _toast(friendlyError(e), type: ToastType.error);
    }
  }

  Future<void> _delete(Map<String, dynamic> event) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this entry?'),
        content: Text('"${event['title']}" will be removed from the calendar.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().delete('/events/${event['id']}');
      _toast('Event deleted', type: ToastType.success);
      await _load();
    } catch (e) {
      _toast(friendlyError(e), type: ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('events.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add),
              label: Text(_isHolidays ? 'Add holiday' : 'Add event'),
            )
          : null,
      body: Column(
        children: [
          _monthHeader(),
          if (!_loading && _error == null) _summaryChips(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.error_outline, size: 40, color: Colors.redAccent),
                            const SizedBox(height: 10),
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 14),
                            FilledButton(onPressed: _load, child: const Text('Try again')),
                          ],
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_calendarView) _calendarGrid() else _monthList(canManage),
                            if (_calendarView && _selectedDay != null) ...[
                              const SizedBox(height: 10),
                              _dayPanel(_selectedDay!, canManage),
                            ],
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _monthHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Row(
        children: [
          IconButton(
            onPressed: () => _shiftMonth(-1),
            icon: const Icon(Icons.chevron_left),
            tooltip: 'Previous month',
          ),
          Expanded(
            child: Text(
              '$_screenTitle · ${DateFormat('MMMM yyyy').format(_month)}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            onPressed: () => _shiftMonth(1),
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Next month',
          ),
          const SizedBox(width: 4),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, icon: Icon(Icons.calendar_month_rounded), label: Text('Month')),
              ButtonSegment(value: false, icon: Icon(Icons.list_rounded), label: Text('List')),
            ],
            selected: {_calendarView},
            showSelectedIcon: false,
            onSelectionChanged: (selection) =>
                setState(() => _calendarView = selection.first),
          ),
        ],
      ),
    );
  }

  Widget _summaryChips() {
    Widget chip(String label, String value, Color color) => Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text('$label $value',
              style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        );
    final types = _events
        .map((e) => (e['event_type'] ?? '').toString())
        .where(_modeTypes.contains)
        .toSet()
        .toList()
      ..sort();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Row(
        children: [
          if (types.length > 1)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: DropdownButton<String>(
                value: _typeFilter,
                hint: const Text('All types', style: TextStyle(fontSize: 12)),
                underline: const SizedBox.shrink(),
                items: [
                  const DropdownMenuItem<String>(value: null, child: Text('All types')),
                  ...types.map((t) => DropdownMenuItem<String>(
                        value: t,
                        child: Text(_typeLabels[t] ?? t, style: const TextStyle(fontSize: 12)),
                      )),
                ],
                onChanged: (v) => setState(() => _typeFilter = v),
              ),
            ),
          chip('Holidays', '${_summary['holidays'] ?? 0}', _typeColors['holiday']!),
          chip('Sports', '${_summary['sports'] ?? 0}', _typeColors['sports']!),
          chip('Cultural', '${_summary['cultural'] ?? 0}', _typeColors['cultural']!),
          chip('Total', '${_summary['total'] ?? 0}', AppConstants.primaryIndigo),
        ],
      ),
    );
  }

  Widget _calendarGrid() {
    final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
    final firstWeekday = DateTime(_month.year, _month.month, 1).weekday; // 1 = Monday
    final leading = firstWeekday - 1;
    final cells = <Widget>[];

    for (var i = 0; i < leading; i++) {
      cells.add(const SizedBox.shrink());
    }
    for (var day = 1; day <= daysInMonth; day++) {
      final date = DateTime(_month.year, _month.month, day);
      final dayEvents = _eventsOn(date);
      final isSelected = _selectedDay != null &&
          _selectedDay!.year == date.year &&
          _selectedDay!.month == date.month &&
          _selectedDay!.day == date.day;
      final isToday = DateUtils.isSameDay(date, DateTime.now());
      cells.add(_dayCell(date, dayEvents, isSelected, isToday));
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Row(
              children: const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
                  .map((label) => Expanded(
                        child: Center(
                          child: Text(label,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                        ),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 6),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 0.86,
              children: cells,
            ),
          ],
        ),
      ),
    );
  }

  Widget _dayCell(DateTime date, List<dynamic> events, bool selected, bool isToday) {
    final isWeekend = date.weekday >= 6;
    final holiday = events.any((e) => e['is_holiday'] == true);
    return InkWell(
      onTap: () => setState(() => _selectedDay = date),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.all(2),
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        decoration: BoxDecoration(
          color: selected
              ? AppConstants.primaryIndigo.withValues(alpha: 0.14)
              : holiday
                  ? _typeColors['holiday']!.withValues(alpha: 0.10)
                  : null,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? AppConstants.primaryIndigo
                : isToday
                    ? AppConstants.primaryIndigo.withValues(alpha: 0.5)
                    : Colors.transparent,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${date.day}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                color: isWeekend ? Colors.red.shade400 : null,
              ),
            ),
            const SizedBox(height: 3),
            Wrap(
              spacing: 2,
              children: events
                  .take(3)
                  .map((e) => Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: _typeColors[(e['event_type'] ?? 'other').toString()] ??
                              _typeColors['other'],
                          shape: BoxShape.circle,
                        ),
                      ))
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dayPanel(DateTime day, bool canManage) {
    final events = _eventsOn(day);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(DateFormat('EEEE, d MMMM yyyy').format(day),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                if (canManage)
                  TextButton.icon(
                    onPressed: () => _openForm(existing: null, initialDate: day),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add on this day'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (events.isEmpty)
              Text('Nothing scheduled.', style: TextStyle(color: Colors.grey.shade600)),
            ...events.map((e) => _eventTile(e as Map<String, dynamic>, canManage)),
          ],
        ),
      ),
    );
  }

  Widget _monthList(bool canManage) {
    final listed = _visibleEvents();
    if (listed.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.event_busy_rounded, size: 48, color: Colors.grey.shade400),
              const SizedBox(height: 10),
              Text(_isHolidays ? 'No holidays this month.' : 'No events this month.',
                  style: TextStyle(color: Colors.grey.shade600)),
            ],
          ),
        ),
      );
    }
    return Column(
      children: listed
          .map((e) => _eventTile(e as Map<String, dynamic>, canManage))
          .toList(),
    );
  }

  Widget _eventTile(Map<String, dynamic> event, bool canManage) {
    final type = (event['event_type'] ?? 'other').toString();
    final color = _typeColors[type] ?? _typeColors['other']!;
    final start = _parseDate(event['start_date']);
    final end = event['end_date'] == null ? null : _parseDate(event['end_date']);
    final range = end == null || DateUtils.isSameDay(start, end)
        ? DateFormat('d MMM yyyy').format(start)
        : '${DateFormat('d MMM').format(start)} – ${DateFormat('d MMM yyyy').format(end)}';
    final time = (event['all_day'] == true || event['start_time'] == null)
        ? null
        : '${event['start_time']}${event['end_time'] != null ? ' – ${event['end_time']}' : ''}';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          radius: 16,
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(
            type == 'sports'
                ? Icons.sports_soccer_rounded
                : type == 'cultural'
                    ? Icons.theater_comedy_rounded
                    : type.contains('holiday')
                        ? Icons.beach_access_rounded
                        : type == 'exam'
                            ? Icons.assignment_rounded
                            : Icons.event_note_rounded,
            size: 17,
            color: color,
          ),
        ),
        title: Text('${event['title']}',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        subtitle: Text([
          _typeLabels[type] ?? type,
          range,
          if (time != null) time,
          if (event['audience'] != null && event['audience'] != 'all')
            'For ${event['audience']}',
          if (event['location'] != null && '${event['location']}'.isNotEmpty)
            '${event['location']}',
        ].join(' · ')),
        trailing: canManage
            ? PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') _openForm(existing: event);
                  if (value == 'delete') _delete(event);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              )
            : null,
      ),
    );
  }
}

class _EventFormDialog extends StatefulWidget {
  const _EventFormDialog({
    this.existing,
    this.initialDate,
    this.allowedTypes,
    this.defaultType,
  });

  final Map<String, dynamic>? existing;
  final DateTime? initialDate;
  final List<String>? allowedTypes;
  final String? defaultType;

  @override
  State<_EventFormDialog> createState() => _EventFormDialogState();
}

class _EventFormDialogState extends State<_EventFormDialog> {
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _location;
  late final TextEditingController _startTime;
  late final TextEditingController _endTime;

  String _type = 'holiday';
  String _audience = 'all';
  late DateTime _startDate;
  late DateTime _endDate;
  bool _allDay = true;
  bool _published = true;

  static const Map<String, String> _labels = {
    'holiday': 'Holiday',
    'custom_holiday': 'Custom holiday',
    'sports': 'Sports event',
    'cultural': 'Cultural activity',
    'exam': 'Exam',
    'meeting': 'Meeting',
    'other': 'Other',
  };

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _title = TextEditingController(text: e?['title']?.toString() ?? '');
    _description = TextEditingController(text: e?['description']?.toString() ?? '');
    _location = TextEditingController(text: e?['location']?.toString() ?? '');
    _startTime = TextEditingController(text: e?['start_time']?.toString() ?? '');
    _endTime = TextEditingController(text: e?['end_time']?.toString() ?? '');
    _type = (e?['event_type'] ?? widget.defaultType ?? 'holiday').toString();
    _audience = (e?['audience'] ?? 'all').toString();
    _allDay = e?['all_day'] as bool? ?? true;
    _published = e?['is_published'] as bool? ?? true;
    final fallback = widget.initialDate ?? DateTime.now();
    _startDate = _readDate(e?['start_date']) ?? fallback;
    _endDate = _readDate(e?['end_date']) ?? _startDate;
  }

  DateTime? _readDate(dynamic value) {
    if (value is String && value.isNotEmpty) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return DateTime(parsed.year, parsed.month, parsed.day);
    }
    return null;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _location.dispose();
    _startTime.dispose();
    _endTime.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(picked)) _endDate = picked;
      } else {
        _endDate = picked;
      }
    });
  }

  void _submit() {
    if (_title.text.trim().isEmpty) return;
    final body = <String, dynamic>{
      'title': _title.text.trim(),
      'event_type': _type,
      'start_date': DateFormat('yyyy-MM-dd').format(_startDate),
      'end_date': DateFormat('yyyy-MM-dd').format(_endDate),
      'all_day': _allDay,
      'audience': _audience,
      'is_published': _published,
      if (_description.text.trim().isNotEmpty) 'description': _description.text.trim(),
      if (_location.text.trim().isNotEmpty) 'location': _location.text.trim(),
      if (!_allDay && _startTime.text.trim().isNotEmpty) 'start_time': _startTime.text.trim(),
      if (!_allDay && _endTime.text.trim().isNotEmpty) 'end_time': _endTime.text.trim(),
    };
    Navigator.pop(context, body);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit holiday or event' : 'Add holiday or event'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _title,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _type,
                isExpanded: true,
                decoration:
                    const InputDecoration(labelText: 'Type', border: OutlineInputBorder()),
                items: _labels.entries
                    .where((entry) =>
                        widget.allowedTypes == null || widget.allowedTypes!.contains(entry.key))
                    .map((entry) => DropdownMenuItem<String>(
                          value: entry.key,
                          child: Text(entry.value),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => _type = v ?? 'holiday'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(isStart: true),
                      icon: const Icon(Icons.event, size: 18),
                      label: Text('From ${DateFormat('d MMM yyyy').format(_startDate)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(isStart: false),
                      icon: const Icon(Icons.event_available, size: 18),
                      label: Text('To ${DateFormat('d MMM yyyy').format(_endDate)}'),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _allDay,
                title: const Text('All day', style: TextStyle(fontSize: 13)),
                onChanged: (v) => setState(() => _allDay = v),
              ),
              if (!_allDay)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _startTime,
                        decoration: const InputDecoration(
                          labelText: 'Start (HH:MM)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _endTime,
                        decoration: const InputDecoration(
                          labelText: 'End (HH:MM)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _audience,
                isExpanded: true,
                decoration:
                    const InputDecoration(labelText: 'Visible to', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('Everyone')),
                  DropdownMenuItem(value: 'staff', child: Text('Staff only')),
                  DropdownMenuItem(value: 'students', child: Text('Students only')),
                  DropdownMenuItem(value: 'parents', child: Text('Parents only')),
                ],
                onChanged: (v) => setState(() => _audience = v ?? 'all'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _location,
                decoration: const InputDecoration(
                  labelText: 'Location (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _published,
                title: const Text('Publish to the calendar', style: TextStyle(fontSize: 13)),
                onChanged: (v) => setState(() => _published = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: Text(isEdit ? 'Save' : 'Add')),
      ],
    );
  }
}
