import '../core/responsive_layout.dart';
import '../widgets/eduflow_event_cover.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_record_title.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_pull_refresh.dart';
import '../widgets/eduflow_spring_switch.dart';
import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_date_picker.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_edit_guard.dart';
import '../widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import '../widgets/eduflow_ui_components.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/rounded_expandable_search.dart';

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
  int _loadGeneration = 0;
  String? _error;
  List<dynamic> _events = [];
  DateTime? _selectedDay;
  bool _calendarView = true;
  final _searchController = TextEditingController();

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
    'cultural': Color(0xFF3676BD),
    'exam': Color(0xFFEF4444),
    'meeting': Color(0xFF64748B),
    'other': Color(0xFF94A3B8),
  };

  String get _monthKey => DateFormat('yyyy-MM').format(_month);

  bool get _isHolidays => widget.mode == 'holidays';

  Set<String> get _modeTypes => _isHolidays
      ? {'holiday', 'custom_holiday'}
      : {'sports', 'cultural', 'exam', 'meeting', 'other'};

  String get _screenTitle => _isHolidays ? 'Holidays' : 'Events';

  String? _typeFilter;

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
    final generation = ++_loadGeneration;
    final monthKey = _monthKey;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final all =
          await ApiService().get('/events', queryParams: {'month': monthKey});
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _events = (all as List? ?? [])
            .where(
                (e) => _modeTypes.contains((e['event_type'] ?? '').toString()))
            .toList()
          ..sort((a, b) => '${a['start_date']} ${a['start_time'] ?? ''}'
              .compareTo('${b['start_date']} ${b['start_time'] ?? ''}'));
        if (_typeFilter != null &&
            !_events.any((e) => e['event_type']?.toString() == _typeFilter)) {
          _typeFilter = null;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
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
      _typeFilter = null;
    });
    _load();
  }

  Future<void> _chooseMonth() async {
    final picked = await showEduFlowDatePicker(
        context: context,
        initialDate: _selectedDay ?? _month,
        firstDate: DateTime(1900),
        lastDate: DateTime(2100, 12, 31),
        helpText: 'Choose year, month and date');
    if (!mounted || picked == null) return;
    final next = DateTime(picked.year, picked.month);
    final changed = next != _month;
    setState(() {
      _month = next;
      _selectedDay = DateUtils.dateOnly(picked);
      if (changed) _typeFilter = null;
    });
    if (changed) await _load();
  }

  void _toast(String message, {ToastType? type}) {
    if (!mounted) return;
    EduFlowToast.show(context, message, type: type);
  }

  DateTime _parseDate(dynamic value) {
    if (value is String && value.isNotEmpty) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null)
        return DateTime(parsed.year, parsed.month, parsed.day);
    }
    return DateTime.now();
  }

  bool _onDay(dynamic event, DateTime day) {
    final start = _parseDate(event['start_date']);
    final end =
        event['end_date'] == null ? start : _parseDate(event['end_date']);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  List<dynamic> _visibleEvents() => _typeFilter == null
      ? _events
      : _events
          .where((e) => (e['event_type'] ?? '').toString() == _typeFilter)
          .toList();

  List<dynamic> _eventsOn(DateTime day) => _visibleEvents()
      .where((e) => _onDay(e, DateTime(day.year, day.month, day.day)))
      .toList();

  Future<bool> _openForm(
      {Map<String, dynamic>? existing, DateTime? initialDate}) async {
    final body = await showEduFlowModal<Map<String, dynamic>>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (ctx) => _EventFormDialog(
        existing: existing,
        initialDate: initialDate,
        allowedTypes: _modeTypes.toList(),
        defaultType: _isHolidays ? 'holiday' : 'sports',
      ),
    );
    if (body == null ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('events.manage'))
      return false;
    try {
      if (existing == null) {
        await ApiService().post('/events', body);
        _toast('Event added', type: ToastType.success);
      } else {
        await ApiService().put('/events/${existing['id']}', body);
        _toast('Event updated', type: ToastType.success);
      }
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e), type: ToastType.error);
      return false;
    }
  }

  Future<bool> _delete(Map<String, dynamic> event) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this entry?'),
        content: Text('"${event['title']}" will be removed from the calendar.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const EduFlowActionLabel(
                icon: Icons.delete_outline, label: 'Delete'),
          ),
        ],
      ),
    );
    if (ok != true ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('events.manage'))
      return false;
    try {
      await ApiService().delete('/events/${event['id']}');
      _toast('Event deleted', type: ToastType.success);
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e), type: ToastType.error);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('events.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      floatingActionButtonLocation: const EduFlowBoundedFabLocation(1120),
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: () => _openForm(),
              icon: const EduFlowIcon(Icons.add),
              label: Text(_isHolidays ? 'Add holiday' : 'Add event'),
            )
          : null,
      body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: EduFlowResponsive.directoryMaxWidth),
              child: EduFlowPullRefresh(
                onRefresh: _load,
                child: Column(
                  children: [
                    // Use the same full-width, persistent 48dp directory search as
                    // Students and Faculty, above the records rather than inside them.
                    if (!_calendarView && _error == null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                        child: RoundedExpandableSearch(
                          key: const ValueKey('event-search'),
                          controller: _searchController,
                          initiallyExpanded: true,
                          hintText:
                              _isHolidays ? 'Search holidays' : 'Search events',
                          tooltip: 'Search calendar list',
                          onChanged: (q) => setState(() => _query = q),
                        ),
                      ),
                    _monthHeader(),
                    if (!_loading && _error == null) _summaryChips(),
                    Expanded(
                      child: _loading
                          ? const Center(child: EduFlowLoadingIndicator())
                          : _error != null
                              ? Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const EduFlowIcon(Icons.error_outline,
                                          size: 40, color: Colors.redAccent),
                                      const SizedBox(height: 10),
                                      Text(_error!,
                                          textAlign: TextAlign.center),
                                      const SizedBox(height: 14),
                                      FilledButton(
                                          onPressed: _load,
                                          child: const Text('Try again')),
                                    ],
                                  ),
                                )
                              : SingleChildScrollView(
                                  key: ValueKey('calendar-mode-$_calendarView'),
                                  padding: EdgeInsets.fromLTRB(
                                      _calendarView &&
                                              MediaQuery.sizeOf(context).width <
                                                  360
                                          ? 12
                                          : 16,
                                      4,
                                      _calendarView &&
                                              MediaQuery.sizeOf(context).width <
                                                  360
                                          ? 12
                                          : 16,
                                      AppShell.floatingFabPadding(context,
                                          hasFab: canManage)),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (_calendarView)
                                        _calendarGrid()
                                      else
                                        _monthList(canManage),
                                      if (_calendarView &&
                                          _selectedDay != null) ...[
                                        const SizedBox(height: 10),
                                        _dayPanel(_selectedDay!, canManage),
                                      ],
                                    ],
                                  ),
                                ),
                    ),
                  ],
                ),
              ))),
    );
  }

  Widget _monthHeader() {
    final month = Row(children: [
      IconButton(
          onPressed: () => _shiftMonth(-1),
          icon: const EduFlowIcon(Icons.chevron_left),
          tooltip: 'Previous month'),
      Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (context.findAncestorWidgetOfExactType<AppShell>() == null)
          Text(_screenTitle, style: Theme.of(context).textTheme.labelMedium),
        EduFlowMonthPickerButton(month: _month, onPressed: _chooseMonth)
      ])),
      IconButton(
          onPressed: () => _shiftMonth(1),
          icon: const EduFlowIcon(Icons.chevron_right),
          tooltip: 'Next month'),
    ]);
    final toggle = EduFlowFilterTabs<bool>(
      items: const [true, false],
      selectedItem: _calendarView,
      labelBuilder: (month) => month ? 'Month' : 'List',
      iconBuilder: (month) =>
          month ? Icons.calendar_month_rounded : Icons.list_rounded,
      onSelected: (month) {
        if (month == _calendarView) return;
        setState(() {
          _calendarView = month;
          _query = '';
          _searchController.clear();
        });
      },
    );
    return Padding(
        padding: EdgeInsets.fromLTRB(
            MediaQuery.sizeOf(context).width < 360 ? 12 : 16,
            12,
            MediaQuery.sizeOf(context).width < 360 ? 12 : 16,
            4),
        child: EduFlowCard(
            padding: const EdgeInsets.all(8),
            child: LayoutBuilder(
                builder: (context, bounds) => bounds.maxWidth < 490
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [month, const SizedBox(height: 6), toggle])
                    : Row(children: [
                        Expanded(child: month),
                        const SizedBox(width: 12),
                        toggle
                      ]))));
  }

  Widget _summaryChips() {
    final counts = <String, int>{};
    for (final e in _events) {
      final t = (e['event_type'] ?? '').toString();
      counts[t] = (counts[t] ?? 0) + 1;
    }
    Widget chip(String label, String value, Color color) => Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text('$label $value',
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.w600)),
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
              child: EduFlowFilterMenu<String>(
                items: ['__all_event_types__', ...types],
                selectedItem: _typeFilter ?? '__all_event_types__',
                labelBuilder: (type) => type == '__all_event_types__'
                    ? 'All types'
                    : (_typeLabels[type] ?? type),
                onSelected: (v) => setState(
                    () => _typeFilter = v == '__all_event_types__' ? null : v),
              ),
            ),
          if (types.length > 1)
            ..._modeTypes.where((t) => counts.containsKey(t)).map((t) => chip(
                _typeLabels[t] ?? t,
                '${counts[t]}',
                _typeColors[t] ?? Theme.of(context).colorScheme.primary)),
          chip('Total', '${_events.length}',
              Theme.of(context).colorScheme.primary),
        ],
      ),
    );
  }

  Widget _calendarGrid() {
    final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
    final firstWeekday =
        DateTime(_month.year, _month.month, 1).weekday; // 1 = Monday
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
                              style: TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w600)),
                        ),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 6),
            LayoutBuilder(builder: (context, constraints) {
              final cellWidth = constraints.maxWidth / 7;
              final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
              return GridView.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisExtent: (cellWidth / .86).clamp(48.0, 100.0) *
                      scale.clamp(1.0, 1.5),
                ),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: cells.length,
                itemBuilder: (_, index) => cells[index],
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _dayCell(
      DateTime date, List<dynamic> events, bool selected, bool isToday) {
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
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.14)
              : holiday
                  ? _typeColors['holiday']!.withValues(alpha: 0.10)
                  : null,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : isToday
                    ? Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.5)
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
                          color: _typeColors[
                                  (e['event_type'] ?? 'other').toString()] ??
                              _typeColors['other'],
                          shape: BoxShape.circle,
                        ),
                      ))
                  .toList(),
            ),
            if (events.isNotEmpty)
              Flexible(
                child: LayoutBuilder(builder: (context, bounds) {
                  if (bounds.maxWidth < 88) return const SizedBox.shrink();
                  final title = events.first['title']?.toString() ?? '';
                  return Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall),
                  );
                }),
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
                    onPressed: () =>
                        _openForm(existing: null, initialDate: day),
                    icon: const EduFlowIcon(Icons.add, size: 18),
                    label: const Text('Add on this day'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (events.isEmpty)
              Text('Nothing scheduled.',
                  style: TextStyle(color: Colors.grey.shade600)),
            ...events.map(
                (e) => _eventTile(Map<String, dynamic>.from(e), canManage)),
          ],
        ),
      ),
    );
  }

  String _query = '';
  Widget _monthList(bool canManage) {
    final q = _query.trim().toLowerCase();
    final listed = _visibleEvents()
        .whereType<Map>()
        .where((event) =>
            q.isEmpty ||
            [
              event['title'],
              event['location'],
              event['description'],
              event['event_type']
            ].any((v) => v?.toString().toLowerCase().contains(q) == true))
        .toList();
    if (listed.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Center(
          child: Column(
            children: [
              EduFlowIcon(Icons.event_busy_rounded,
                  size: 48, color: Colors.grey.shade400),
              const SizedBox(height: 10),
              Text(
                  q.isNotEmpty
                      ? 'No matching records.'
                      : _isHolidays
                          ? 'No holidays this month.'
                          : 'No events this month.',
                  style: TextStyle(color: Colors.grey.shade600)),
            ],
          ),
        ),
      );
    }
    return LayoutBuilder(builder: (context, bounds) {
      final columns = EduFlowResponsive.directoryColumns(
          bounds.maxWidth, MediaQuery.textScalerOf(context).scale(14),
          minimumCardWidth: 320, maxColumns: 3);
      final width =
          EduFlowResponsive.directoryCardWidth(bounds.maxWidth, columns);
      return Wrap(
        alignment: listed.length < columns
            ? WrapAlignment.start
            : WrapAlignment.center,
        spacing: EduFlowResponsive.directoryGap,
        runSpacing: 8,
        children: [
          for (final e in listed)
            SizedBox(
                width: width,
                child: _eventTile(Map<String, dynamic>.from(e), canManage)),
        ],
      );
    });
  }

  Widget _eventTile(Map<String, dynamic> event, bool canManage) {
    final type = (event['event_type'] ?? 'other').toString();
    final color = _typeColors[type] ?? _typeColors['other']!;
    final start = _parseDate(event['start_date']);
    final end =
        event['end_date'] == null ? null : _parseDate(event['end_date']);
    final range = end == null || DateUtils.isSameDay(start, end)
        ? DateFormat('d MMM yyyy').format(start)
        : '${DateFormat('d MMM').format(start)} – ${DateFormat('d MMM yyyy').format(end)}';
    final time = (event['all_day'] == true || event['start_time'] == null)
        ? null
        : '${event['start_time']}${event['end_time'] != null ? ' – ${event['end_time']}' : ''}';

    Future<void> openRecord() async {
      await showReadOnlyRecord(context,
          heading: 'Calendar details',
          titleHeroTag:
              event['id'] == null ? null : 'calendar-event-${event['id']}',
          title: '${event['title']}',
          icon: Icons.event_note_rounded,
          fields: {
            'Type': _typeLabels[type] ?? type,
            'Dates': range,
            'Time': time ?? (event['all_day'] == true ? 'All day' : null),
            'Location': event['location'],
            'Description': event['description'],
            'Audience':
                event['audience'] == 'all' ? 'Everyone' : event['audience']
          },
          canEdit: canManage,
          canDelete: canManage,
          onEdit: canManage ? () => _openForm(existing: event) : null,
          onDelete: canManage ? () => _delete(event) : null);
    }

    final Widget? menu = canManage
        ? PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'edit') _openForm(existing: event);
              if (value == 'delete') _delete(event);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'edit',
                  child: EduFlowActionLabel(
                      icon: Icons.edit_outlined, label: 'Edit')),
              PopupMenuItem(
                  value: 'delete',
                  child: EduFlowActionLabel(
                      icon: Icons.delete_outline, label: 'Delete')),
            ],
          )
        : null;
    final image = EduFlowEventCover.resolve(event);
    if (image != null) {
      return EduFlowEventCover(
        image: image,
        title: '${event['title']}',
        type: _typeLabels[type] ?? type,
        date: [range, if (time != null) time].join(' · '),
        color: color,
        description: event['description']?.toString(),
        location: event['location']?.toString(),
        heroTag: event['id'] == null ? null : 'calendar-event-${event['id']}',
        published: event['is_published'] != false,
        sampleCover: event['preview_cover_asset'] != null,
        menu: menu,
        onTap: openRecord,
      );
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: openRecord,
        leading: CircleAvatar(
          radius: 16,
          backgroundColor: color.withValues(alpha: 0.15),
          child: EduFlowIcon(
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
        title: EduFlowRecordTitle(
            title: '${event['title']}',
            tag: event['id'] == null ? null : 'calendar-event-${event['id']}',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            maxLines: 2),
        subtitle: Text([
          _typeLabels[type] ?? type,
          range,
          if (time != null) time,
          if (event['audience'] != null && event['audience'] != 'all')
            'For ${event['audience']}',
          if (event['location'] != null && '${event['location']}'.isNotEmpty)
            '${event['location']}',
        ].join(' · ')),
        trailing: menu,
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
  late List<Object?> _initialValues;
  List<Object?> get _values => [
        _title.text,
        _description.text,
        _location.text,
        _startTime.text,
        _endTime.text,
        _type,
        _audience,
        _startDate,
        _endDate,
        _allDay,
        _published
      ];
  bool get _dirty => !listEquals(_initialValues, _values);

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
    _description =
        TextEditingController(text: e?['description']?.toString() ?? '');
    _location = TextEditingController(text: e?['location']?.toString() ?? '');
    _startTime =
        TextEditingController(text: e?['start_time']?.toString() ?? '');
    _endTime = TextEditingController(text: e?['end_time']?.toString() ?? '');
    _type = (e?['event_type'] ?? widget.defaultType ?? 'holiday').toString();
    _audience = (e?['audience'] ?? 'all').toString();
    _allDay = e?['all_day'] as bool? ?? true;
    _published = e?['is_published'] as bool? ?? true;
    final fallback = widget.initialDate ?? DateTime.now();
    _startDate = _readDate(e?['start_date']) ?? fallback;
    _endDate = _readDate(e?['end_date']) ?? _startDate;
    _initialValues = List.of(_values);
  }

  DateTime? _readDate(dynamic value) {
    if (value is String && value.isNotEmpty) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null)
        return DateTime(parsed.year, parsed.month, parsed.day);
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
    final picked = await showEduFlowDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: isStart ? DateTime(2000) : _startDate,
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

  String? _formError;
  void _submit() {
    if (_title.text.trim().isEmpty || _endDate.isBefore(_startDate)) {
      setState(() => _formError = _title.text.trim().isEmpty
          ? 'Enter an event title.'
          : 'End date must not precede start date.');
      return;
    }
    final body = <String, dynamic>{
      'title': _title.text.trim(),
      'event_type': _type,
      'start_date': DateFormat('yyyy-MM-dd').format(_startDate),
      'end_date': DateFormat('yyyy-MM-dd').format(_endDate),
      'all_day': _allDay,
      'audience': _audience,
      'is_published': _published,
      if (_description.text.trim().isNotEmpty)
        'description': _description.text.trim(),
      if (_location.text.trim().isNotEmpty) 'location': _location.text.trim(),
      if (!_allDay && _startTime.text.trim().isNotEmpty)
        'start_time': _startTime.text.trim(),
      if (!_allDay && _endTime.text.trim().isNotEmpty)
        'end_time': _endTime.text.trim(),
    };
    Navigator.pop(context, body);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          title: isEdit ? 'Edit holiday or event' : 'Add holiday or event',
          icon: Icons.event_available_outlined,
          error: _formError,
          onClose: () => Navigator.of(context).maybePop(),
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _title,
                onChanged: (_) => setState(() => _formError = null),
                decoration: const InputDecoration(
                  labelText: 'Title *',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _type,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'Type', border: OutlineInputBorder()),
                items: _labels.entries
                    .where((entry) =>
                        widget.allowedTypes == null ||
                        widget.allowedTypes!.contains(entry.key))
                    .map((entry) => DropdownMenuItem<String>(
                          value: entry.key,
                          child: Text(entry.value),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => _type = v ?? 'holiday'),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, bounds) {
                Widget dateControl(bool start) => OutlinedButton.icon(
                      key: ValueKey(
                          start ? 'holiday-from-date' : 'holiday-to-date'),
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 12),
                          alignment: Alignment.centerLeft),
                      onPressed: () => _pickDate(isStart: start),
                      icon: EduFlowIcon(
                          start ? Icons.event : Icons.event_available,
                          size: 20),
                      label: Text(
                          '${start ? 'From' : 'To'} · ${DateFormat('d MMM yyyy').format(start ? _startDate : _endDate)}',
                          textAlign: TextAlign.start),
                    );
                if (bounds.maxWidth <
                    MediaQuery.textScalerOf(context).scale(420)) {
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        dateControl(true),
                        const SizedBox(height: 10),
                        dateControl(false)
                      ]);
                }
                return Row(children: [
                  Expanded(child: dateControl(true)),
                  const SizedBox(width: 10),
                  Expanded(child: dateControl(false))
                ]);
              }),
              EduFlowSpringSwitchTile(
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
                        onChanged: (_) => setState(() {}),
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
                        onChanged: (_) => setState(() {}),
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
                decoration: const InputDecoration(
                    labelText: 'Visible to', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('Everyone')),
                  DropdownMenuItem(value: 'staff', child: Text('Staff only')),
                  DropdownMenuItem(
                      value: 'students', child: Text('Students only')),
                  DropdownMenuItem(
                      value: 'parents', child: Text('Parents only')),
                ],
                onChanged: (v) => setState(() => _audience = v ?? 'all'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _location,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Location (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                onChanged: (_) => setState(() {}),
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              EduFlowSpringSwitchTile(
                contentPadding: EdgeInsets.zero,
                value: _published,
                title: const Text('Publish to the calendar',
                    style: TextStyle(fontSize: 13)),
                onChanged: (v) => setState(() => _published = v),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Cancel')),
            FilledButton.icon(
                icon: EduFlowIcon(
                    isEdit ? Icons.save_outlined : Icons.add_rounded),
                onPressed:
                    _title.text.trim().isEmpty || _endDate.isBefore(_startDate)
                        ? null
                        : _submit,
                label: Text(isEdit ? 'Save' : 'Add')),
          ],
        ));
  }
}
