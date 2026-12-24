import '../core/responsive_layout.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/service_directory_controls.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_pull_refresh.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/record_feedback_motion.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../state/hierarchy_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/tier_architecture_widgets.dart';
import '../widgets/timetable_repeat_dialog.dart';
import '../widgets/timetable_slot_form.dart';
import '../widgets/eduflow_thin_scrollbar.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  List<dynamic> _classes = [];
  List<dynamic> _shifts = [];
  List<dynamic> _allClassSlots = [];
  AcademicWing _selectedWing = AcademicWing.general;
  int? _selectedClassId;
  int? _selectedShiftId;
  int _selectedDay = DateTime.now().weekday - 1; // 0=Mon ... 6=Sun
  bool _preferMatrixView = true;
  bool _isLoading = true;
  int _slotRequest = 0;
  String _query = '';
  final _sessionSearch = TextEditingController();
  @override
  void dispose() {
    _sessionSearch.dispose();
    super.dispose();
  }

  final Set<dynamic> _removing = {}, _pendingDelete = {};
  bool _matches(Map slot) => [
        slot['subject_name'],
        slot['teacher_name'],
        slot['room_number'],
        slot['period_number'],
        if (slot['slot_type'] == 'leisure') 'break leisure free lunch',
      ].join(' ').toLowerCase().contains(_query);

  static const List<String> _daysShort = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun'
  ];
  static const List<String> _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday'
  ];

  @override
  void initState() {
    super.initState();
    final initialWing =
        HierarchyProvider.maybeOf(context, listen: false)?.activeWingFilter;
    if (initialWing != null) _selectedWing = initialWing;
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    setState(() => _isLoading = true);
    try {
      final resC = await ApiService().get('/classes');
      final resShifts =
          await ApiService().get('/shifts').catchError((_) => const []);
      if (!mounted) return;
      _shifts = resShifts is List ? resShifts : [];

      if (resC is List && resC.isNotEmpty) {
        _classes = resC;
        _syncSelectedClassForWing(
            context.read<AuthProvider>().org?.institutionType);
        await _loadSlots();
      } else {
        setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<dynamic> _classesForWing(String? institutionType) {
    if (_selectedWing == AcademicWing.general) return _classes;
    return _classes.where((c) {
      if (c is! Map) return false;
      return HierarchyAdapter.classifyClassWing(
            Map<String, dynamic>.from(c),
            institutionType: institutionType,
          ) ==
          _selectedWing;
    }).toList();
  }

  void _syncSelectedClassForWing(String? institutionType) {
    final visible = _classesForWing(institutionType);
    if (visible.isEmpty) {
      _selectedClassId = null;
      return;
    }
    final stillVisible = visible.any(
      (c) => c is Map && c['id'] == _selectedClassId,
    );
    if (!stillVisible) {
      _selectedClassId = HierarchyAdapter.asInt(visible.first['id']);
    }
  }

  Future<void> _loadSlots() async {
    final request = ++_slotRequest;
    if (_selectedClassId == null) {
      setState(() {
        _allClassSlots = [];
        _isLoading = false;
      });
      return;
    }
    setState(() => _isLoading = true);
    try {
      final Map<String, dynamic> params = {};
      if (_selectedClassId != null) params['class_id'] = _selectedClassId;
      if (_selectedShiftId != null) params['shift_id'] = _selectedShiftId;

      final resS = await ApiService().get('/timetable', queryParams: params);
      if (!mounted || request != _slotRequest) return;
      setState(() {
        _allClassSlots = resS is List ? resS : [];
        _isLoading = false;
      });
    } catch (_) {
      if (mounted && request == _slotRequest)
        setState(() {
          _allClassSlots = [];
          _isLoading = false;
        });
    }
  }

  void _showWorkloadDialog() {
    showEduFlowDataPage<void>(
      context: context,
      builder: (ctx) => const _WorkloadDialog(),
    );
  }

  Future<void> _addSlot(
      {int? dayOverride, int? periodOverride, bool breakSlot = false}) async {
    final classId = _selectedClassId;
    final shiftId = _selectedShiftId;
    if (classId == null ||
        !context.read<AuthProvider>().hasPermission('timetable.manage')) return;
    final targetDay = dayOverride ?? _selectedDay;
    try {
      final subjects = await ApiService().get('/subjects');
      final teachers = await ApiService().get('/teachers');
      if (!mounted) return;
      final forClass = (subjects is List ? subjects : [])
          .where((s) => s['class_id'] == null || s['class_id'] == classId)
          .toList();
      final data = await showTimetableSlotForm(
        context,
        subjects: forClass,
        teachers: teachers is List ? teachers : [],
        dayOfWeek: targetDay,
        initialPeriod: periodOverride ?? 1,
        initialLeisure: breakSlot,
        fullPage: true,
        classId: classId,
        shiftId: shiftId,
      );
      if (data == null ||
          !mounted ||
          !context.read<AuthProvider>().hasPermission('timetable.manage'))
        return;
      await ApiService().post('/timetable', {
        ...data,
        'class_id': classId,
        'day_of_week': targetDay,
        if (shiftId != null) 'shift_id': shiftId,
      });
      if (!mounted) return;
      EduFlowToast.showSuccess(context, 'Session added.');
      await _loadSlots();
      if (mounted) {
        await HierarchyProvider.maybeOf(context, listen: false)
            ?.refreshAll(force: true);
      }
    } catch (e) {
      if (mounted) {
        EduFlowToast.showError(context, friendlyError(e));
      }
    }
  }

  Future<void> _removeSlot(Map slot) async {
    if (!context.read<AuthProvider>().hasPermission('timetable.manage')) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove session'),
        content: Text(
            'Remove ${slot['subject_name'] ?? 'this session'} from the timetable?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const EduFlowActionLabel(
                  icon: Icons.delete_outline, label: 'Remove')),
        ],
      ),
    );
    if (ok != true ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('timetable.manage')) return;
    final id = slot['id'];
    if (id == null || !_pendingDelete.add(id)) return;
    try {
      await ApiService().delete('/timetable/${slot['id']}');
      if (!mounted) return;
      final delay = RecordFeedbackMotion.removalDelay(context);
      setState(() => _removing.add(id));
      await Future<void>.delayed(delay);
      if (!mounted) return;
      setState(() {
        _allClassSlots.removeWhere((r) => r is Map && r['id'] == id);
        _removing.remove(id);
      });
      await _loadSlots();
      if (mounted) {
        await HierarchyProvider.maybeOf(context, listen: false)
            ?.refreshAll(force: true);
      }
    } catch (e) {
      if (mounted) {
        EduFlowToast.showError(context, friendlyError(e));
      }
    } finally {
      _pendingDelete.remove(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('timetable.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    final canUseMatrix = screenWidth >= 1024;
    final showMatrix = _preferMatrixView;
    const dayCount = 7;

    final visibleClasses = _classesForWing(auth.org?.institutionType);
    final daySlots = _allClassSlots
        .whereType<Map>()
        .where((s) =>
            HierarchyAdapter.asInt(s['day_of_week']) == _selectedDay &&
            (showMatrix || _matches(s)))
        .toList();

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      floatingActionButtonLocation: const EduFlowBoundedFabLocation(1120),
      floatingActionButton: canManage && _selectedClassId != null
          ? EduFlowAdaptiveFab(
              onPressed: _addSlot,
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add session'),
            )
          : null,
      body: EduFlowPullRefresh(
        onRefresh: _loadInitial,
        child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: EduFlowResponsive.directoryMaxWidth),
              child: EduFlowThinScrollbar(
                  builder: (context, controller) => SingleChildScrollView(
                        controller: controller,
                        primary: false,
                        padding: EdgeInsets.fromLTRB(
                            16,
                            14,
                            16,
                            AppShell.floatingFabPadding(context,
                                hasFab: canManage && _selectedClassId != null)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ...[
                              RoundedExpandableSearch(
                                  controller: _sessionSearch,
                                  hintText: 'Search sessions…',
                                  initiallyExpanded: true,
                                  onChanged: (q) => setState(
                                      () => _query = q.trim().toLowerCase())),
                              const SizedBox(height: 10),
                            ],
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12,
                              runSpacing: 8,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "${daySlots.length} scheduled sessions on selected day",
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color:
                                            TierPalette.textSecondary(isDark),
                                      ),
                                    ),
                                  ],
                                ),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    EduFlowFilterTabs<bool>(
                                      items: const [true, false],
                                      selectedItem: _preferMatrixView,
                                      labelBuilder: (week) =>
                                          week ? 'Week' : 'Day',
                                      iconBuilder: (week) => week
                                          ? Icons.grid_on_rounded
                                          : Icons.view_agenda_rounded,
                                      onSelected: (v) =>
                                          setState(() => _preferMatrixView = v),
                                    ),
                                    if (canManage && _selectedClassId != null)
                                      OutlinedButton.icon(
                                        onPressed: () =>
                                            _addSlot(breakSlot: true),
                                        icon: const EduFlowIcon(
                                            Icons.free_breakfast_outlined,
                                            size: 17),
                                        label: const Text('Add break'),
                                      ),
                                    if (canManage && _selectedClassId != null)
                                      OutlinedButton.icon(
                                        onPressed: () async {
                                          final ok =
                                              await showRepeatDayTimetableDialog(
                                            context,
                                            classId: _selectedClassId!,
                                            initialSourceDay: _selectedDay,
                                          );
                                          if (ok && mounted) await _loadSlots();
                                        },
                                        icon: const EduFlowIcon(
                                            Icons.copy_all_rounded,
                                            size: 17),
                                        label: const Text('Repeat Day'),
                                      ),
                                    if (canManage)
                                      OutlinedButton.icon(
                                        onPressed: _showWorkloadDialog,
                                        icon: const EduFlowIcon(
                                            Icons.analytics_outlined,
                                            size: 17),
                                        label: const Text('Workload'),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            EduFlowFilterMenu<AcademicWing>(
                              prefix: 'Wing',
                              items: [
                                AcademicWing.general,
                                ...AcademicWing.operationalWings,
                              ],
                              selectedItem: _selectedWing,
                              labelBuilder: (w) => w.shortLabel,
                              onSelected: (w) {
                                setState(() {
                                  _selectedWing = w;
                                  _syncSelectedClassForWing(
                                      auth.org?.institutionType);
                                });
                                _loadSlots();
                              },
                            ),
                            const SizedBox(height: 12),
                            if (visibleClasses.isNotEmpty || _shifts.isNotEmpty)
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  if (visibleClasses.isNotEmpty)
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minWidth: 200,
                                        maxWidth: canUseMatrix
                                            ? 300
                                            : double.infinity,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 2),
                                        decoration: BoxDecoration(
                                          color:
                                              TierPalette.surfaceCard(isDark),
                                          borderRadius:
                                              BorderRadius.circular(24),
                                          border: Border.all(
                                              color: TierPalette.hairlineBorder(
                                                  isDark)),
                                        ),
                                        child: DropdownButtonHideUnderline(
                                          child: EduFlowSearchSelect<int?>(
                                            searchTitle: 'Select Class / Batch',
                                            decoration: const InputDecoration(
                                              border: InputBorder.none,
                                              enabledBorder: InputBorder.none,
                                              focusedBorder: InputBorder.none,
                                              contentPadding:
                                                  EdgeInsets.symmetric(
                                                      vertical: 8),
                                              filled: false,
                                            ),
                                            value: visibleClasses.any((c) =>
                                                    HierarchyAdapter.asInt(
                                                        c['id']) ==
                                                    _selectedClassId)
                                                ? _selectedClassId
                                                : null,
                                            isExpanded: true,
                                            hint: const Text(
                                                'Select Class / Batch'),
                                            items: visibleClasses.map((c) {
                                              return DropdownMenuItem<int?>(
                                                value: HierarchyAdapter.asInt(
                                                    c['id']),
                                                child: Text(
                                                  '${c['name']} - ${c['section']}',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 13),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              );
                                            }).toList(),
                                            onChanged: (id) {
                                              setState(
                                                  () => _selectedClassId = id);
                                              _loadSlots();
                                            },
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (_shifts.isNotEmpty)
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minWidth: 160,
                                        maxWidth: canUseMatrix
                                            ? 240
                                            : double.infinity,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 2),
                                        decoration: BoxDecoration(
                                          color:
                                              TierPalette.surfaceCard(isDark),
                                          borderRadius:
                                              BorderRadius.circular(24),
                                          border: Border.all(
                                              color: TierPalette.hairlineBorder(
                                                  isDark)),
                                        ),
                                        child: DropdownButtonHideUnderline(
                                          child: EduFlowSearchSelect<int?>(
                                            searchTitle: 'Select shift',
                                            decoration: const InputDecoration(
                                              border: InputBorder.none,
                                              enabledBorder: InputBorder.none,
                                              focusedBorder: InputBorder.none,
                                              contentPadding:
                                                  EdgeInsets.symmetric(
                                                      vertical: 8),
                                              filled: false,
                                            ),
                                            value: _shifts.any((s) =>
                                                    HierarchyAdapter.asInt(
                                                        s['id']) ==
                                                    _selectedShiftId)
                                                ? _selectedShiftId
                                                : null,
                                            isExpanded: true,
                                            hint: const Text('All Shifts'),
                                            items: [
                                              const DropdownMenuItem<int?>(
                                                value: null,
                                                child: Text('All Shifts',
                                                    style: TextStyle(
                                                        fontSize: 13)),
                                              ),
                                              ..._shifts.map((s) =>
                                                  DropdownMenuItem<int?>(
                                                    value:
                                                        HierarchyAdapter.asInt(
                                                            s['id']),
                                                    child: Text(
                                                      '${s['name']}',
                                                      style: const TextStyle(
                                                          fontSize: 13),
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  )),
                                            ],
                                            onChanged: (id) {
                                              setState(
                                                  () => _selectedShiftId = id);
                                              _loadSlots();
                                            },
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            const SizedBox(height: 12),
                            if (!showMatrix) ...[
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                physics: const BouncingScrollPhysics(),
                                child: Row(
                                  children: List.generate(dayCount, (idx) {
                                    final isSelected = _selectedDay == idx;
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          onTap: () => setState(
                                              () => _selectedDay = idx),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          child: AnimatedContainer(
                                            duration: const Duration(
                                                milliseconds: 200),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 18, vertical: 8),
                                            decoration: BoxDecoration(
                                              color: isSelected
                                                  ? (isDark
                                                      ? Theme.of(context)
                                                          .colorScheme
                                                          .primary
                                                      : const Color(0xFF1B4DA5))
                                                  : TierPalette.pillSurface(
                                                      isDark),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            child: Text(
                                              _daysShort[idx],
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: isSelected
                                                    ? FontWeight.w600
                                                    : FontWeight.w500,
                                                color: isSelected
                                                    ? Colors.white
                                                    : TierPalette.textSecondary(
                                                        isDark),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],
                            if (_isLoading)
                              const Padding(
                                  padding: EdgeInsets.all(24),
                                  child:
                                      Center(child: EduFlowLoadingIndicator()))
                            else if (showMatrix)
                              _buildWeeklyMatrix(isDark, canManage, dayCount)
                            else
                              _buildDayTimeline(daySlots, isDark, canManage),
                          ],
                        ),
                      )),
            )),
      ),
    );
  }

  String _slotTitle(Map slot) => slot['slot_type'] == 'leisure'
      ? 'Break / leisure'
      : (slot['subject_name'] ?? 'Subject').toString();

  Future<void> _openSlot(Map slot, bool canManage) async {
    final remove = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (ctx) => Scaffold(
              appBar: AppBar(
                  leading: EduFlowBackButton.maybe(ctx),
                  title: const Text('Session details'),
                  actions: [
                    if (canManage)
                      IconButton(
                          tooltip: 'Delete session',
                          icon: const EduFlowIcon(Icons.delete_outline_rounded),
                          onPressed: () => Navigator.pop(ctx, true)),
                  ]),
              body: SafeArea(
                  child: ListView(padding: const EdgeInsets.all(20), children: [
                Text(_slotTitle(slot),
                    style: Theme.of(ctx).textTheme.headlineSmall),
                const SizedBox(height: 12),
                for (final pair in <(String, Object?)>[
                  (
                    'Day',
                    _days[HierarchyAdapter.asInt(slot['day_of_week'])
                            ?.clamp(0, 6)
                            .toInt() ??
                        0]
                  ),
                  ('Period', slot['period_number']),
                  ('Start', slot['start_time']),
                  ('End', slot['end_time']),
                  ('Faculty', slot['teacher_name']),
                  ('Room', slot['room_number']),
                ])
                  ListTile(
                      title: Text(pair.$1),
                      subtitle: Text(pair.$2?.toString() ?? 'Not specified')),
              ])),
            )));
    if (remove == true && mounted) await _removeSlot(slot);
  }

  Widget _buildWeeklyMatrix(bool isDark, bool canManage, int dayCount) {
    final slotMap = <String, List<Map>>{};
    final periods = <int>{for (var p = 1; p <= 8; p++) p};
    for (final raw in _allClassSlots.whereType<Map>()) {
      final d = HierarchyAdapter.asInt(raw['day_of_week']) ?? -1;
      final p = HierarchyAdapter.asInt(raw['period_number']) ?? -1;
      if (d < 0 || d >= dayCount || p < 1) continue;
      periods.add(p);
      (slotMap['$p::$d'] ??= []).add(raw);
    }
    final orderedPeriods = periods.toList()..sort();
    bool breakRow(int period) {
      final values = [
        for (var day = 0; day < dayCount; day++) ...?slotMap['$period::$day']
      ];
      return values.isNotEmpty &&
          values.every((slot) => slot['slot_type'] == 'leisure');
    }

    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (MediaQuery.sizeOf(context).width < 1024)
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Swipe horizontally to see the full week.',
                style: theme.textTheme.bodySmall)),
      Container(
        decoration: BoxDecoration(
          color: TierPalette.surfaceCard(isDark),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: TierPalette.hairlineBorder(isDark)),
        ),
        clipBehavior: Clip.antiAlias,
        child: EduFlowThinScrollbar(
            builder: (context, controller) => SingleChildScrollView(
                  controller: controller,
                  primary: false,
                  scrollDirection: Axis.horizontal,
                  child: Table(
                    key: const ValueKey('weekly-timetable-grid'),
                    defaultColumnWidth: const FixedColumnWidth(144),
                    columnWidths: const {0: FixedColumnWidth(78)},
                    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                    border: TableBorder.symmetric(
                        inside: BorderSide(
                            color: TierPalette.hairlineBorder(isDark))),
                    children: [
                      TableRow(
                          decoration: BoxDecoration(
                              color: TierPalette.subtleSurface(isDark)),
                          children: [
                            const Padding(
                                padding: EdgeInsets.all(12),
                                child: Text('Period',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700))),
                            for (var day = 0; day < dayCount; day++)
                              TextButton(
                                onPressed: () =>
                                    setState(() => _selectedDay = day),
                                child: Text(_daysShort[day],
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: theme.colorScheme.onSurface)),
                              ),
                          ]),
                      for (final period in orderedPeriods)
                        TableRow(children: [
                          Padding(
                              padding: const EdgeInsets.all(10),
                              child: Text(
                                  breakRow(period)
                                      ? 'Break · P$period'
                                      : 'P$period',
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800))),
                          for (var day = 0; day < dayCount; day++)
                            _matrixCell(
                                slots: slotMap['$period::$day'] ?? const [],
                                day: day,
                                period: period,
                                isDark: isDark,
                                canManage: canManage),
                        ]),
                    ],
                  ),
                )),
      ),
    ]);
  }

  Widget _matrixCell(
      {required List<Map> slots,
      required int day,
      required int period,
      required bool isDark,
      required bool canManage}) {
    final visible = slots.where(_matches).toList();
    if (visible.isEmpty)
      return SizedBox(
          height: 72,
          child: Center(
            child: canManage &&
                    slots.isEmpty &&
                    period <= 8 &&
                    _selectedClassId != null
                ? IconButton(
                    key: ValueKey('timetable-add-$day-$period'),
                    tooltip: 'Add period $period on ${_days[day]}',
                    onPressed: () =>
                        _addSlot(dayOverride: day, periodOverride: period),
                    icon: const EduFlowIcon(Icons.add_circle_outline_rounded,
                        size: 20))
                : Text('—',
                    style: TextStyle(color: TierPalette.textSecondary(isDark))),
          ));
    return Column(children: [
      for (final slot in visible)
        RecordFeedbackMotion(
          key: ValueKey('matrix-slot-${slot['id']}'),
          removing: _removing.contains(slot['id']),
          child: Padding(
              padding: const EdgeInsets.all(5),
              child: Material(
                color: TierPalette.softTint(
                    EduFlowColorHelper.subjectColor(
                        slot['subject_id'] ?? slot['subject_name'],
                        isLeisure: slot['slot_type'] == 'leisure',
                        colorKey: slot['subject_color_key']),
                    isDark),
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _openSlot(slot, canManage),
                  child: Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(minHeight: 72),
                    padding: const EdgeInsets.all(8),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_slotTitle(slot),
                              style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                  color:
                                      Theme.of(context).colorScheme.onSurface)),
                          if (slot['teacher_name'] != null)
                            Text('${slot['teacher_name']}',
                                style: Theme.of(context).textTheme.bodySmall),
                          Text(
                              '${slot['start_time'] ?? '—'}–${slot['end_time'] ?? '—'}',
                              style: Theme.of(context).textTheme.bodySmall),
                        ]),
                  ),
                ),
              )),
        ),
    ]);
  }

  Widget _buildDayTimeline(
    List<Map> slots,
    bool isDark,
    bool canManage,
  ) {
    if (slots.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EduFlowIcon(Icons.event_busy_outlined,
                size: 48, color: TierPalette.textSecondary(isDark)),
            const SizedBox(height: 12),
            Text(
              'No sessions scheduled for ${_days[_selectedDay]}.',
              style: TextStyle(color: TierPalette.textSecondary(isDark)),
            ),
          ],
        ),
      );
    }

    final primary = Theme.of(context).colorScheme.primary;
    return ListView.builder(
      shrinkWrap: true,
      primary: false,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: slots.length,
      itemBuilder: (context, i) {
        final slot = slots[i];
        final isLast = i == slots.length - 1;
        final startTime = (slot['start_time'] ?? '—').toString();
        final endTime = (slot['end_time'] ?? '—').toString();
        final subjectName = _slotTitle(slot);
        final room = slot['room_number'] != null
            ? 'Room ${slot['room_number']}'
            : 'Assigned Room';
        final teacher = slot['teacher_name'] != null
            ? 'by ${slot['teacher_name']}'
            : 'Faculty TBD';

        return RecordFeedbackMotion(
            key: ValueKey('timeline-slot-${slot['id']}'),
            removing: _removing.contains(slot['id']),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 72,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            startTime,
                            style: TierPalette.tabular(
                              TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 11.5,
                                color: TierPalette.textPrimary(isDark),
                              ),
                            ),
                          ),
                          Text(
                            '- $endTime',
                            style: TierPalette.tabular(
                              TextStyle(
                                fontSize: 10.5,
                                color: TierPalette.textSecondary(isDark),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Column(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        margin: const EdgeInsets.only(top: 10),
                        decoration: BoxDecoration(
                          color: primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: TierPalette.surfaceCard(isDark),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: primary.withValues(alpha: 0.35),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                      if (!isLast)
                        Expanded(
                          child: Container(
                            width: 2,
                            color: TierPalette.hairlineBorder(isDark),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Builder(builder: (context) {
                        final isLeisure =
                            (slot['slot_type'] ?? 'regular') == 'leisure';
                        final subColor = EduFlowColorHelper.subjectColor(
                          slot['subject_id'] ?? subjectName,
                          isLeisure: isLeisure,
                          colorKey: slot['subject_color_key'],
                        );
                        return EduFlowCard(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                margin: const EdgeInsets.only(right: 10),
                                decoration: BoxDecoration(
                                    color:
                                        TierPalette.softTint(subColor, isDark),
                                    borderRadius: BorderRadius.circular(10)),
                                child: EduFlowIcon(Icons.schedule_rounded,
                                    color: subColor, size: 17),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            isLeisure
                                                ? 'Leisure / Free Period'
                                                : subjectName,
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurface,
                                            ),
                                          ),
                                        ),
                                        if (slot['period_number'] != null)
                                          EduFlowStatusBadge.event(
                                              label:
                                                  'P${slot['period_number']}'),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      room,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: TierPalette.textSecondary(
                                              isDark)),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      isLeisure ? 'Free / Self-study' : teacher,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Session details',
                                icon: const EduFlowIcon(
                                    Icons.chevron_right_rounded),
                                onPressed: () => _openSlot(slot, canManage),
                              ),
                            ],
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              ),
            ));
      },
    );
  }
}

class _WorkloadDialog extends StatefulWidget {
  const _WorkloadDialog();

  @override
  State<_WorkloadDialog> createState() => _WorkloadDialogState();
}

class _WorkloadDialogState extends State<_WorkloadDialog> {
  bool _loading = true;
  List<dynamic> _teachers = [];
  List<dynamic> _conflicts = [];
  String _query = '';
  int _page = 0, _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final res = await ApiService().get('/timetable/workload');
      if (!mounted) return;
      if (res is List) {
        setState(() {
          _teachers = res;
          _conflicts = [];
          _loading = false;
        });
      } else if (res is Map) {
        setState(() {
          _teachers = res['teachers'] is List ? res['teachers'] : [];
          _conflicts = res['conflicts'] is List ? res['conflicts'] : [];
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rows = filterServiceDirectory(
        _teachers, _query, ['full_name', 'name', 'department']);
    final page = _page
        .clamp(0, rows.isEmpty ? 0 : (rows.length - 1) ~/ _pageSize)
        .toInt();
    return EduFlowDataPage(
      title: const Text('Faculty Workload & Utilization',
          style: TextStyle(fontWeight: FontWeight.bold)),
      body: SizedBox.expand(
        child: _loading
            ? const Center(child: EduFlowLoadingIndicator())
            : ListView(
                children: [
                  ServiceDirectorySearch(
                      hint: 'Search faculty workload…',
                      onChanged: (q) => setState(() {
                            _query = q;
                            _page = 0;
                          })),
                  const SizedBox(height: 12),
                  if (_conflicts.isNotEmpty) ...[
                    const Text('Schedule Conflicts Detected',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.red)),
                    const SizedBox(height: 8),
                    ..._conflicts.map((c) => ListTile(
                          dense: true,
                          leading: const EduFlowIcon(Icons.warning,
                              color: Colors.red),
                          title: Text('${c['teacher_name']} is double-booked'),
                          subtitle:
                              Text('Day: ${c['day']}, Period: ${c['period']}'),
                        )),
                    const Divider(),
                  ],
                  const Text('Weekly Hours & Cross-Wing Capacity',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text('No matching faculty workload records.'),
                    )
                  else
                    ...rows.skip(page * _pageSize).take(_pageSize).map((t) {
                      final name = t['full_name'] ?? t['name'] ?? 'Faculty';
                      final hrs = t['weekly_hours_scheduled'];
                      final maxHrs = t['max_weekly_hours'];
                      final lectures =
                          t['lectures_per_week'] ?? t['weekly_periods'];
                      final overloaded = t['is_overloaded'] == true;
                      return ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          backgroundColor: TierPalette.softTint(
                            overloaded
                                ? Colors.red
                                : Theme.of(context).colorScheme.primary,
                            isDark,
                          ),
                          child: EduFlowIcon(
                            overloaded ? Icons.warning_amber : Icons.person,
                            size: 16,
                            color: overloaded
                                ? Colors.red
                                : Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        title: Text('$name'),
                        subtitle: hrs != null
                            ? Text(
                                '${lectures == null ? 'Lecture count unavailable' : '$lectures lectures/wk'} · ${t['department'] ?? 'General'}')
                            : null,
                        trailing: Text(
                          hrs != null
                              ? '$hrs${maxHrs == null ? '' : ' / $maxHrs'} hrs/wk'
                              : lectures == null
                                  ? 'Not available'
                                  : '$lectures periods/wk',
                          style: TierPalette.tabular(
                            TextStyle(
                              fontWeight: FontWeight.bold,
                              color: overloaded ? Colors.red : null,
                            ),
                          ),
                        ),
                      );
                    }),
                  if (rows.isNotEmpty)
                    EduFlowPaginator(
                        totalItems: rows.length,
                        page: page,
                        pageSize: _pageSize,
                        onPageChanged: (p) => setState(() => _page = p),
                        onPageSizeChanged: (n) => setState(() {
                              _pageSize = n;
                              _page = 0;
                            })),
                ],
              ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}
