import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../state/hierarchy_provider.dart';
import '../widgets/crud_dialogs.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/room_forms.dart';
import 'class_detail_screen.dart';

class ClassesScreen extends StatefulWidget {
  const ClassesScreen({super.key});

  @override
  State<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends State<ClassesScreen> {
  List<dynamic> _classes = [];
  List<dynamic> _rooms = [];
  List<dynamic> _subjects = [];
  AcademicWing _selectedWing = AcademicWing.general;
  String? _loadError;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    final initialWing =
        HierarchyProvider.maybeOf(context, listen: false)?.activeWingFilter;
    if (initialWing != null) {
      _selectedWing = initialWing;
    }
    _loadClasses();
  }

  Future<void> _loadClasses() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final resC = await ApiService().get('/classes');
      final resR = await ApiService().get('/classes/rooms');
      final resS = await ApiService().get('/subjects');
      if (!mounted) return;
      setState(() {
        _classes = resC is List ? resC : [];
        _rooms = resR is List ? resR : [];
        _subjects = resS is List ? resS : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = friendlyError(e);
      });
    }
  }

  Future<void> _openRooms(bool canManage) async {
    final add =
        await showRoomsDialog(context, rooms: _rooms, canManage: canManage);
    if (!add || !mounted) return;
    final values = await showRoomForm(context);
    if (values == null) return;
    try {
      await ApiService().post('/classes/rooms', values);
      _toast('Room added.');
      await _loadClasses();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    EduFlowToast.show(context, msg);
  }

  Future<void> _saveClass({Map<String, dynamic>? existing}) async {
    final values = await showClassForm(context, initial: existing);
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/classes', values);
      } else {
        await ApiService().put('/classes/${existing['id']}', values);
      }
      _toast(existing == null ? 'Class added' : 'Class saved');
      await _loadClasses();
      if (mounted) {
        await HierarchyProvider.maybeOf(context, listen: false)
            ?.refreshAll(force: true);
      }
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _deleteClass(Map<String, dynamic> c) async {
    final ok = await confirmDelete(
      context,
      title: 'Delete class?',
      message:
          'Delete ${c['name']} - ${c['section']}? This cannot be undone. '
          'It is blocked if students, subjects or other records still use it.',
    );
    if (!ok) return;
    try {
      await ApiService().delete('/classes/${c['id']}');
      _toast('Class deleted');
      await _loadClasses();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _saveSubject({Map<String, dynamic>? existing}) async {
    List<dynamic> teachers = const [];
    try {
      final res = await ApiService().get('/teachers');
      if (res is List) teachers = res;
    } catch (_) {}
    if (!mounted) return;
    final values = await showSubjectForm(
      context,
      initial: existing,
      classes: _classes,
      teachers: teachers,
    );
    if (values == null) return;
    try {
      if (existing == null) {
        final ids = values['class_ids'];
        final base = Map<String, dynamic>.from(values)..remove('class_ids');
        if (ids is List && ids.isNotEmpty) {
          for (final id in ids) {
            await ApiService().post('/subjects', {...base, 'class_id': id});
          }
        } else {
          await ApiService().post('/subjects', base);
        }
      } else {
        await ApiService().put('/subjects/${existing['id']}', values);
      }
      _toast(existing == null ? 'Subject added' : 'Subject saved');
      await _loadClasses();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _deleteSubject(Map<String, dynamic> s) async {
    final ok = await confirmDelete(
      context,
      title: 'Delete subject?',
      message:
          'Delete ${s['name']}? This cannot be undone. '
          'It is blocked if timetable, assignments or exams still use it.',
    );
    if (!ok) return;
    try {
      await ApiService().delete('/subjects/${s['id']}');
      _toast('Subject deleted');
      await _loadClasses();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Widget _emptyOrError(String emptyText, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _loadError ?? emptyText,
              textAlign: TextAlign.center,
              style: TextStyle(color: TierPalette.textSecondary(isDark)),
            ),
            if (_loadError != null) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                  onPressed: _loadClasses, child: const Text('Try again')),
            ],
          ],
        ),
      ),
    );
  }

  Widget _subjectsTab(bool canManage, bool isDark) {
    if (_subjects.isEmpty) {
      return _emptyOrError(
          canManage
              ? 'No subjects yet. Tap Add subject to create one.'
              : 'No subjects yet.',
          isDark);
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _subjects.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final s = _subjects[i] as Map<String, dynamic>;
        final parts = <String>[
          if (s['code'] != null) '${s['code']}',
          if (s['class_name'] != null) '${s['class_name']}',
          if (s['teacher_name'] != null) '${s['teacher_name']}',
          'Credits ${s['credits'] ?? 1}',
        ];
        return Card(
          child: ListTile(
            title: Text(s['name'] ?? '',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(parts.join('  |  ')),
            trailing: canManage
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Edit subject',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _saveSubject(existing: s),
                      ),
                      IconButton(
                        tooltip: 'Delete subject',
                        icon: Icon(Icons.delete_outline,
                            color: Colors.red.shade700),
                        onPressed: () => _deleteSubject(s),
                      ),
                    ],
                  )
                : null,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManageClasses = auth.hasPermission('classes.manage');
    final canManageSubjects = auth.hasPermission('subjects.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DefaultTabController(
      length: 2,
      child: Builder(
        builder: (context) {
          final tabs = DefaultTabController.of(context);
          return Scaffold(
            appBar: AppBar(
              title: const Text('Classes & Subjects',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              actions: [
                IconButton(
                  tooltip: 'Rooms',
                  icon: const Icon(Icons.meeting_room_outlined),
                  onPressed: () => _openRooms(canManageClasses),
                ),
              ],
              bottom: const TabBar(
                  tabs: [Tab(text: 'Classes'), Tab(text: 'Subjects')]),
            ),
            floatingActionButton: AnimatedBuilder(
              animation: tabs,
              builder: (context, _) {
                final onClasses = tabs.index == 0;
                if (onClasses ? !canManageClasses : !canManageSubjects) {
                  return const SizedBox.shrink();
                }
                return FloatingActionButton.extended(
                  onPressed: () => onClasses ? _saveClass() : _saveSubject(),
                  icon: const Icon(Icons.add),
                  label: Text(onClasses ? 'Add class' : 'Add subject'),
                );
              },
            ),
            body: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    children: [
                      _classesTab(
                          canManageClasses, auth.org?.institutionType, isDark),
                      _subjectsTab(canManageSubjects, isDark),
                    ],
                  ),
          );
        },
      ),
    );
  }

  Widget _classesTab(bool canManage, String? institutionType, bool isDark) {
    if (_classes.isEmpty) {
      return _emptyOrError(
          canManage
              ? 'No classes yet. Tap Add class to create one.'
              : 'No classes yet.',
          isDark);
    }

    final wingFilters = [
      AcademicWing.general,
      ...AcademicWing.operationalWings,
    ];

    final filteredClasses = _classes.where((raw) {
      if (raw is! Map) return false;
      if (_selectedWing == AcademicWing.general) return true;
      final wing = HierarchyAdapter.classifyClassWing(
        Map<String, dynamic>.from(raw),
        institutionType: institutionType,
      );
      return wing == _selectedWing;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: EduFlowFilterTabs<AcademicWing>(
            items: wingFilters,
            selectedItem: _selectedWing,
            labelBuilder: (w) => w.shortLabel,
            onSelected: (w) {
              setState(() => _selectedWing = w);
              HierarchyProvider.maybeOf(context, listen: false)
                  ?.setActiveWingFilter(w);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
          child: Text(
            _selectedWing == AcademicWing.general
                ? 'Primary (1–5 · Sections A–D) · Secondary (6–10 · Sections A–D) · Senior/College (11–12 · Science, Commerce, Arts)'
                : '${_selectedWing.principalTitle} • ${_selectedWing.gradeBand}',
            style: TextStyle(
              fontSize: 11.5,
              color: TierPalette.textSecondary(isDark),
            ),
          ),
        ),
        Expanded(
          child: filteredClasses.isEmpty
              ? Center(
                  child: Text(
                    'No classes in ${_selectedWing.label}.',
                    style: TextStyle(color: TierPalette.textSecondary(isDark)),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(16),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 360,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    mainAxisExtent: 172,
                  ),
                  itemCount: filteredClasses.length,
                  itemBuilder: (context, i) {
                    final c = Map<String, dynamic>.from(
                        filteredClasses[i] as Map);
                    final info = HierarchyAdapter.toClassWingInfo(
                      c,
                      institutionType: institutionType,
                    );
                    final cid = HierarchyAdapter.asInt(c['id']);
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: cid == null
                            ? null
                            : () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ClassDetailScreen(
                                      classId: cid,
                                      title:
                                          '${c['name'] ?? ''} - ${c['section'] ?? ''}',
                                    ),
                                  ),
                                ).then((_) => _loadClasses()),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary
                                              .withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          'Section ${c['section'] ?? 'A'}',
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: info.wing.softBg(isDark),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          info.wing.shortLabel,
                                          style: TextStyle(
                                            color: info.wing.color,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 10.5,
                                          ),
                                        ),
                                      ),
                                      if (info.stream != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: TierPalette.softTint(
                                                const Color(0xFF7C3AED),
                                                isDark),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            info.stream!,
                                            style: TextStyle(
                                              color: isDark
                                                  ? const Color(0xFFC4B5FD)
                                                  : const Color(0xFF6D28D9),
                                              fontWeight: FontWeight.w700,
                                              fontSize: 10.5,
                                            ),
                                          ),
                                        ),
                                      if (c['shift_name'] != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: TierPalette.softTint(
                                                TierPalette.facultyAmber,
                                                isDark),
                                            border: Border.all(
                                              color: TierPalette.facultyAmber
                                                  .withValues(alpha: 0.35),
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            '${c['shift_name']}',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: isDark
                                                  ? const Color(0xFFFCD34D)
                                                  : const Color(0xFFB45309),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                canManage
                                    ? PopupMenuButton<String>(
                                        tooltip: 'Class actions',
                                        padding: EdgeInsets.zero,
                                        onSelected: (v) => v == 'edit'
                                            ? _saveClass(existing: c)
                                            : _deleteClass(c),
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(
                                              value: 'edit',
                                              child: Text('Edit')),
                                          PopupMenuItem(
                                              value: 'delete',
                                              child: Text('Delete')),
                                        ],
                                      )
                                    : Icon(Icons.meeting_room_outlined,
                                        color:
                                            TierPalette.textSecondary(isDark),
                                        size: 20),
                              ],
                            ),
                            Text(
                              c['name'] ?? '',
                              style: const TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.bold),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    'Max Capacity: ${c['capacity'] ?? 40}',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color:
                                            TierPalette.textSecondary(isDark)),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Icon(Icons.check_circle_outline,
                                    color: info.wing.color, size: 16),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
