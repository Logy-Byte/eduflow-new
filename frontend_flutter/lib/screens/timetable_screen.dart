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
import '../widgets/tier_architecture_widgets.dart';
import '../widgets/timetable_repeat_dialog.dart';
import '../widgets/timetable_slot_form.dart';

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
  int _selectedDay = 0; // 0=Mon ... 5=Sat
  bool _preferMatrixView = true;
  bool _isLoading = true;

  static const List<String> _daysShort = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat'
  ];
  static const List<String> _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday'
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
    setState(() => _isLoading = true);
    try {
      final Map<String, dynamic> params = {};
      if (_selectedClassId != null) params['class_id'] = _selectedClassId;
      if (_selectedShiftId != null) params['shift_id'] = _selectedShiftId;

      final resS = await ApiService().get('/timetable', queryParams: params);
      if (!mounted) return;
      setState(() {
        _allClassSlots = resS is List ? resS : [];
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showWorkloadDialog() {
    showDialog(
      context: context,
      builder: (ctx) => const _WorkloadDialog(),
    );
  }

  Future<void> _addSlot({int? dayOverride}) async {
    if (_selectedClassId == null) return;
    final targetDay = dayOverride ?? _selectedDay;
    try {
      final subjects = await ApiService().get('/subjects');
      final teachers = await ApiService().get('/teachers');
      if (!mounted) return;
      final forClass = (subjects is List ? subjects : [])
          .where((s) =>
              s['class_id'] == null || s['class_id'] == _selectedClassId)
          .toList();
      final data = await showTimetableSlotForm(
        context,
        subjects: forClass,
        teachers: teachers is List ? teachers : [],
        dayOfWeek: targetDay,
        classId: _selectedClassId,
        shiftId: _selectedShiftId,
      );
      if (data == null) return;
      await ApiService().post('/timetable', {
        ...data,
        'class_id': _selectedClassId,
        'day_of_week': targetDay,
        if (_selectedShiftId != null) 'shift_id': _selectedShiftId,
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
              child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().delete('/timetable/${slot['id']}');
      if (!mounted) return;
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

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('timetable.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    final canUseMatrix = screenWidth >= 1024;
    final showMatrix = canUseMatrix && _preferMatrixView;

    final visibleClasses = _classesForWing(auth.org?.institutionType);
    final daySlots = _allClassSlots
        .whereType<Map>()
        .where((s) => HierarchyAdapter.asInt(s['day_of_week']) == _selectedDay)
        .toList();
    final activeAlert =
        HierarchyAdapter.findActiveOrNextPeriod(_allClassSlots);

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: _addSlot,
              icon: const Icon(Icons.add),
              label: const Text('Add session'),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
                      'Timetables & Scheduling Engine',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: TierPalette.textPrimary(isDark),
                      ),
                    ),
                    Text(
                      'Period Allocations, Subject Routines & Daily Lecture Schedules',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: TierPalette.textSecondary(isDark),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (canUseMatrix)
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: true,
                            icon: Icon(Icons.grid_on_rounded, size: 16),
                            label: Text('Matrix'),
                          ),
                          ButtonSegment(
                            value: false,
                            icon: Icon(Icons.view_agenda_rounded, size: 16),
                            label: Text('Timeline'),
                          ),
                        ],
                        selected: {_preferMatrixView},
                        onSelectionChanged: (v) =>
                            setState(() => _preferMatrixView = v.first),
                      ),
                    if (canManage && _selectedClassId != null)
                      OutlinedButton.icon(
                        onPressed: () async {
                          final ok = await showRepeatDayTimetableDialog(
                            context,
                            classId: _selectedClassId!,
                            initialSourceDay: _selectedDay,
                          );
                          if (ok && mounted) await _loadSlots();
                        },
                        icon: const Icon(Icons.copy_all_rounded, size: 17),
                        label: const Text('Repeat Day'),
                      ),
                    if (canManage)
                      OutlinedButton.icon(
                        onPressed: _showWorkloadDialog,
                        icon: const Icon(Icons.analytics_outlined, size: 17),
                        label: const Text('Workload'),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (activeAlert != null) ...[
              LivePeriodAlertBanner(alert: activeAlert),
              const SizedBox(height: 12),
            ],

            EduFlowFilterTabs<AcademicWing>(
              items: [
                AcademicWing.general,
                ...AcademicWing.operationalWings,
              ],
              selectedItem: _selectedWing,
              labelBuilder: (w) => w.shortLabel,
              onSelected: (w) {
                setState(() {
                  _selectedWing = w;
                  _syncSelectedClassForWing(auth.org?.institutionType);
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
                        maxWidth: canUseMatrix ? 300 : double.infinity,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 2),
                        decoration: BoxDecoration(
                          color: TierPalette.surfaceCard(isDark),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: TierPalette.hairlineBorder(isDark)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int?>(
                            value: visibleClasses.any((c) =>
                                    HierarchyAdapter.asInt(c['id']) ==
                                    _selectedClassId)
                                ? _selectedClassId
                                : null,
                            isExpanded: true,
                            hint: const Text('Select Class / Batch'),
                            items: visibleClasses.map((c) {
                              return DropdownMenuItem<int?>(
                                value: HierarchyAdapter.asInt(c['id']),
                                child: Text(
                                  '${c['name']} - ${c['section']}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged: (id) {
                              setState(() => _selectedClassId = id);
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
                        maxWidth: canUseMatrix ? 240 : double.infinity,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 2),
                        decoration: BoxDecoration(
                          color: TierPalette.surfaceCard(isDark),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: TierPalette.hairlineBorder(isDark)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int?>(
                            value: _shifts.any((s) =>
                                    HierarchyAdapter.asInt(s['id']) ==
                                    _selectedShiftId)
                                ? _selectedShiftId
                                : null,
                            isExpanded: true,
                            hint: const Text('All Shifts'),
                            items: [
                              const DropdownMenuItem<int?>(
                                value: null,
                                child: Text('All Shifts',
                                    style: TextStyle(fontSize: 13)),
                              ),
                              ..._shifts.map((s) => DropdownMenuItem<int?>(
                                    value: HierarchyAdapter.asInt(s['id']),
                                    child: Text(
                                      '${s['name']}',
                                      style: const TextStyle(fontSize: 13),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  )),
                            ],
                            onChanged: (id) {
                              setState(() => _selectedShiftId = id);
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
                  children: List.generate(_daysShort.length, (idx) {
                    final isSelected = _selectedDay == idx;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => setState(() => _selectedDay = idx),
                          borderRadius: BorderRadius.circular(20),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 8),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? (isDark
                                      ? Theme.of(context).colorScheme.primary
                                      : const Color(0xFF2E236C))
                                  : TierPalette.pillSurface(isDark),
                              borderRadius: BorderRadius.circular(20),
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
                                    : TierPalette.textSecondary(isDark),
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

            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : showMatrix
                      ? _buildWeeklyMatrix(isDark, canManage)
                      : _buildDayTimeline(daySlots, isDark, canManage),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeeklyMatrix(bool isDark, bool canManage) {
    final slotMap = <String, Map<String, dynamic>>{};
    for (final raw in _allClassSlots) {
      if (raw is! Map) continue;
      final d = HierarchyAdapter.asInt(raw['day_of_week']) ?? -1;
      final p = HierarchyAdapter.asInt(raw['period_number']) ?? -1;
      if (d >= 0 && d < 6 && p >= 1 && p <= 8) {
        slotMap['$p::$d'] = Map<String, dynamic>.from(raw);
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: TierPalette.surfaceCard(isDark),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TierPalette.hairlineBorder(isDark)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const FixedColumnWidth(136),
            columnWidths: const {
              0: FixedColumnWidth(88),
            },
            border: TableBorder.symmetric(
              inside: BorderSide(color: TierPalette.hairlineBorder(isDark)),
            ),
            children: [
              TableRow(
                decoration: BoxDecoration(
                  color: TierPalette.subtleSurface(isDark),
                ),
                children: [
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Period',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ),
                  ..._daysShort.map(
                    (d) => Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        d,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 12.5),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ),
              for (var period = 1; period <= 8; period++)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'P$period',
                            style: TierPalette.tabular(
                              TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                          Text(
                            'Period $period',
                            style: TextStyle(
                              fontSize: 10,
                              color: TierPalette.textSecondary(isDark),
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (var day = 0; day < 6; day++)
                      _matrixCell(
                        slot: slotMap['$period::$day'],
                        day: day,
                        isDark: isDark,
                        canManage: canManage,
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _matrixCell({
    required Map<String, dynamic>? slot,
    required int day,
    required bool isDark,
    required bool canManage,
  }) {
    if (slot == null) {
      return SizedBox(
        height: 82,
        child: Center(
          child: canManage
              ? IconButton(
                  tooltip: 'Add period on ${_daysShort[day]}',
                  icon: Icon(
                    Icons.add_circle_outline_rounded,
                    size: 18,
                    color: TierPalette.textSecondary(isDark),
                  ),
                  onPressed: () => _addSlot(dayOverride: day),
                )
              : Text('—',
                  style: TextStyle(color: TierPalette.textSecondary(isDark))),
        ),
      );
    }

    final isLeisure = (slot['slot_type'] ?? 'regular') == 'leisure';
    final subColor = EduFlowColorHelper.subjectColor(
      slot['subject_id'] ?? slot['subject_name'],
      isLeisure: isLeisure,
    );
    return Container(
      height: 82,
      padding: const EdgeInsets.all(8),
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: TierPalette.softTint(subColor, isDark),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: subColor.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration:
                      BoxDecoration(color: subColor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    isLeisure
                        ? 'Leisure / Free'
                        : '${slot['subject_name'] ?? 'Subject'}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                      color: subColor,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (canManage)
                  GestureDetector(
                    onTap: () => _removeSlot(slot),
                    child: const Icon(Icons.close_rounded,
                        size: 13, color: Colors.redAccent),
                  ),
              ],
            ),
            Text(
              isLeisure
                  ? 'Free / Self-study'
                  : '${slot['teacher_name'] ?? 'Faculty'}',
              style: TextStyle(
                fontSize: 10.5,
                color: subColor,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              '${slot['start_time']}–${slot['end_time']} · ${slot['room_number'] ?? 'Room'}',
              style: TierPalette.tabular(
                TextStyle(
                    fontSize: 9.5, color: TierPalette.textSecondary(isDark)),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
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
            Icon(Icons.event_busy_outlined,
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
      physics: const BouncingScrollPhysics(),
      itemCount: slots.length,
      itemBuilder: (context, i) {
        final slot = slots[i];
        final isLast = i == slots.length - 1;
        final startTime = slot['start_time'] ?? '09:00';
        final endTime = slot['end_time'] ?? '09:45';
        final subjectName = slot['subject_name'] ?? 'Subject';
        final room = slot['room_number'] != null
            ? 'Room ${slot['room_number']}'
            : 'Assigned Room';
        final teacher = slot['teacher_name'] != null
            ? 'by ${slot['teacher_name']}'
            : 'Faculty TBD';

        return IntrinsicHeight(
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
                    );
                    return EduFlowCard(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 4,
                            height: 44,
                            margin: const EdgeInsets.only(right: 12),
                            decoration: BoxDecoration(
                              color: subColor,
                              borderRadius: BorderRadius.circular(4),
                            ),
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
                                          color: subColor,
                                        ),
                                      ),
                                    ),
                                    if (slot['period_number'] != null)
                                      EduFlowStatusBadge.event(
                                          label: 'P${slot['period_number']}'),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  room,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: TierPalette.textSecondary(isDark)),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  isLeisure ? 'Free / Self-study' : teacher,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: subColor,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (canManage)
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded,
                                  size: 18, color: Colors.red),
                              onPressed: () => _removeSlot(slot),
                            ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        );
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
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Faculty Workload & Utilization',
          style: TextStyle(fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: 500,
        height: 400,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                children: [
                  if (_conflicts.isNotEmpty) ...[
                    const Text('Schedule Conflicts Detected',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.red)),
                    const SizedBox(height: 8),
                    ..._conflicts.map((c) => ListTile(
                          dense: true,
                          leading: const Icon(Icons.warning, color: Colors.red),
                          title: Text('${c['teacher_name']} is double-booked'),
                          subtitle:
                              Text('Day: ${c['day']}, Period: ${c['period']}'),
                        )),
                    const Divider(),
                  ],
                  const Text('Weekly Hours & Cross-Wing Capacity',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (_teachers.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text('No faculty workload records yet.'),
                    )
                  else
                    ..._teachers.map((t) {
                      final name = t['full_name'] ?? t['name'] ?? 'Faculty';
                      final hrs = t['weekly_hours_scheduled'];
                      final maxHrs = t['max_weekly_hours'];
                      final lectures = t['lectures_per_week'] ??
                          t['weekly_periods'] ??
                          0;
                      final overloaded = t['is_overloaded'] == true;
                      return ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          backgroundColor: TierPalette.softTint(
                            overloaded
                                ? Colors.red
                                : AppConstants.primaryIndigo,
                            isDark,
                          ),
                          child: Icon(
                            overloaded ? Icons.warning_amber : Icons.person,
                            size: 16,
                            color: overloaded
                                ? Colors.red
                                : AppConstants.primaryIndigo,
                          ),
                        ),
                        title: Text('$name'),
                        subtitle: hrs != null
                            ? Text(
                                '$lectures lectures/wk · ${t['department'] ?? 'General'}')
                            : null,
                        trailing: Text(
                          hrs != null
                              ? '$hrs / ${maxHrs ?? 24} hrs'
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
