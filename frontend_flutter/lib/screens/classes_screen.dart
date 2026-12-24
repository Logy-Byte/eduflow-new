import '../core/responsive_layout.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_record_title.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/eduflow_pull_refresh.dart';
import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/app_shell.dart';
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
import '../widgets/rounded_expandable_search.dart';
import '../widgets/record_feedback_motion.dart';
import '../widgets/eduflow_paginator.dart';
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
  String _classQuery = '', _subjectQuery = '';
  int _classPage = 0,
      _subjectPage = 0,
      _classPageSize = 20,
      _subjectPageSize = 20;
  final _classSearch = TextEditingController(),
      _subjectSearch = TextEditingController();
  final Map<String, int> _shine = {};
  final Set<String> _removing = {}, _pendingDelete = {};
  int _revision = 0;
  @override
  void dispose() {
    _classSearch.dispose();
    _subjectSearch.dispose();
    super.dispose();
  }

  String _recordKey(String type, dynamic id) => '$type:$id';
  Widget _feedback(String type, dynamic id, Widget child) {
    if (id == null) return child;
    final key = _recordKey(type, id);
    return RecordFeedbackMotion(
        key: ValueKey(key),
        shineRevision: _shine[key] ?? 0,
        removing: _removing.contains(key),
        child: child);
  }

  void _updated(String type, dynamic id) {
    if (!mounted || id == null) return;
    final key = _recordKey(type, id), revision = ++_revision;
    setState(() => _shine[key] = revision);
    Future<void>.delayed(const Duration(milliseconds: 450), () {
      if (mounted && _shine[key] == revision)
        setState(() => _shine.remove(key));
    });
  }

  Future<void> _deleted(String type, dynamic id) async {
    final key = _recordKey(type, id);
    if (!mounted) return;
    final delay = RecordFeedbackMotion.removalDelay(context);
    setState(() => _removing.add(key));
    await Future<void>.delayed(delay);
    if (!mounted) return;
    setState(() {
      (type == 'class' ? _classes : _subjects)
          .removeWhere((r) => r is Map && r['id'] == id);
      _removing.remove(key);
    });
  }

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
    await showRoomsPage(context, rooms: _rooms, canManage: canManage,
        onAdd: (values) async {
      if (!mounted ||
          !context.read<AuthProvider>().hasPermission('classes.manage'))
        return null;
      try {
        await ApiService().post('/classes/rooms', values);
        _toast('Room added.');
        await _loadClasses();
        return mounted ? _rooms : null;
      } catch (e) {
        _toast(friendlyError(e));
        return null;
      }
    });
  }

  void _toast(String msg) {
    if (!mounted) return;
    EduFlowToast.show(context, msg);
  }

  Future<bool> _saveClass({Map<String, dynamic>? existing}) async {
    if (!context.read<AuthProvider>().hasPermission('classes.manage'))
      return false;
    final values = await showClassForm(context, initial: existing);
    if (values == null || !mounted) return false;
    try {
      if (existing == null) {
        await ApiService().post('/classes', values);
      } else {
        await ApiService().put('/classes/${existing['id']}', values);
      }
      _toast(existing == null ? 'Class added' : 'Class saved');
      await _loadClasses();
      if (existing != null) _updated('class', existing['id']);
      if (mounted) {
        await HierarchyProvider.maybeOf(context, listen: false)
            ?.refreshAll(force: true);
      }
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _deleteClass(Map<String, dynamic> c) async {
    if (!context.read<AuthProvider>().hasPermission('classes.manage'))
      return false;
    final ok = await confirmDelete(
      context,
      title: 'Delete class?',
      message: 'Delete ${c['name']} - ${c['section']}? This cannot be undone. '
          'It is blocked if students, subjects or other records still use it.',
    );
    if (!ok || !mounted || c['id'] == null) return false;
    final key = _recordKey('class', c['id']);
    if (!_pendingDelete.add(key)) return false;
    try {
      await ApiService().delete('/classes/${c['id']}');
      _toast('Class deleted');
      await _deleted('class', c['id']);
      if (mounted) await _loadClasses();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    } finally {
      _pendingDelete.remove(key);
    }
  }

  Future<bool> _saveSubject({Map<String, dynamic>? existing}) async {
    if (!context.read<AuthProvider>().hasPermission('subjects.manage'))
      return false;
    List<dynamic> teachers = const [];
    try {
      final res = await ApiService().get('/teachers');
      if (res is List) teachers = res;
    } catch (_) {}
    if (!mounted) return false;
    final values = await showSubjectForm(
      context,
      initial: existing,
      classes: _classes,
      teachers: teachers,
      supportsColor:
          _subjects.whereType<Map>().any((s) => s.containsKey('color_key')),
    );
    if (values == null ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('subjects.manage'))
      return false;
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
      if (existing != null) _updated('subject', existing['id']);
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _deleteSubject(Map<String, dynamic> s) async {
    if (!context.read<AuthProvider>().hasPermission('subjects.manage'))
      return false;
    final ok = await confirmDelete(
      context,
      title: 'Delete subject?',
      message: 'Delete ${s['name']}? This cannot be undone. '
          'It is blocked if timetable, assignments or exams still use it.',
    );
    if (!ok ||
        !mounted ||
        !context.read<AuthProvider>().hasPermission('subjects.manage'))
      return false;
    final key = _recordKey('subject', s['id']);
    if (!_pendingDelete.add(key)) return false;
    try {
      await ApiService().delete('/subjects/${s['id']}');
      _toast('Subject deleted');
      await _deleted('subject', s['id']);
      if (mounted) await _loadClasses();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    } finally {
      _pendingDelete.remove(key);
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
    final filtered = _subjects
        .whereType<Map>()
        .where((s) => [s['name'], s['code'], s['class_name'], s['teacher_name']]
            .join(' ')
            .toLowerCase()
            .contains(_subjectQuery))
        .toList();
    final subjectPage = _subjectPage
        .clamp(
            0, filtered.isEmpty ? 0 : (filtered.length - 1) ~/ _subjectPageSize)
        .toInt();
    if (subjectPage != _subjectPage) {
      final previous = _subjectPage;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _subjectPage == previous)
          setState(() => _subjectPage = subjectPage);
      });
    }
    final pageSubjects = filtered
        .skip(subjectPage * _subjectPageSize)
        .take(_subjectPageSize)
        .toList();
    return Column(children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Align(
              alignment: Alignment.centerLeft,
              child: Text('${filtered.length} subjects',
                  style: Theme.of(context).textTheme.bodySmall))),
      Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('No matching subjects.'))
              : EduFlowModuleListView.separated(
                  adaptiveDirectory: true,
                  fullWidthTrailingItems: filtered.length > 10 ? 1 : 0,
                  padding: EdgeInsets.fromLTRB(16, 12, 16,
                      AppShell.floatingFabPadding(context, hasFab: canManage)),
                  key: ValueKey('subjects-page-$subjectPage-$_subjectPageSize'),
                  itemCount:
                      pageSubjects.length + (filtered.length > 10 ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    if (i == pageSubjects.length)
                      return EduFlowPaginator(
                        totalItems: filtered.length,
                        page: subjectPage,
                        pageSize: _subjectPageSize,
                        onPageChanged: (page) =>
                            setState(() => _subjectPage = page),
                        onPageSizeChanged: (size) => setState(() {
                          _subjectPageSize = size;
                          _subjectPage = 0;
                        }),
                      );
                    final s = Map<String, dynamic>.from(pageSubjects[i]);
                    final name = (s['name'] ?? 'Subject').toString();
                    final color = EduFlowColorHelper.subjectColor(
                        s['id'] ?? name,
                        colorKey: s['color_key']);
                    final meta = [
                      if (s['code'] != null && s['code'].toString().isNotEmpty)
                        s['code'].toString(),
                      if (s['class_name'] != null) s['class_name'].toString()
                    ].join(' • ');
                    return _feedback(
                        'subject',
                        s['id'],
                        EduFlowCard(
                          onTap: () async {
                            await showReadOnlyRecord(context,
                                heading: 'Subject details',
                                titleHeroTag: s['id'] == null
                                    ? null
                                    : 'subject-${s['id']}',
                                title: name,
                                icon: Icons.menu_book_outlined,
                                fields: {
                                  'Code': s['code'],
                                  'Class': s['class_name'],
                                  'Teacher': s['teacher_name'],
                                  'Credits': s['credits'],
                                  'Syllabus': s['syllabus_description'],
                                  if (s.containsKey('color_key'))
                                    'Color': s['color_key'] ?? 'Automatic',
                                },
                                canEdit: canManage && s['id'] != null,
                                canDelete: canManage && s['id'] != null,
                                onEdit: canManage && s['id'] != null
                                    ? () => _saveSubject(existing: s)
                                    : null,
                                onDelete: canManage && s['id'] != null
                                    ? () => _deleteSubject(s)
                                    : null);
                          },
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          child: Row(children: [
                            CircleAvatar(
                                radius: 20,
                                backgroundColor: color.withValues(alpha: .10),
                                child: EduFlowIcon(Icons.menu_book_outlined,
                                    size: 20, color: color)),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  EduFlowRecordTitle(
                                      title: name,
                                      tag: s['id'] == null
                                          ? null
                                          : 'subject-${s['id']}',
                                      maxLines: 2,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14)),
                                  if (meta.isNotEmpty)
                                    Text(meta,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant)),
                                ])),
                            if (canManage && s['id'] != null)
                              PopupMenuButton<String>(
                                tooltip: 'Subject actions',
                                icon: const EduFlowIcon(Icons.more_vert_rounded,
                                    size: 22),
                                onSelected: (action) {
                                  if (action == 'edit')
                                    _saveSubject(existing: s);
                                  if (action == 'delete') _deleteSubject(s);
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                      value: 'edit',
                                      child: EduFlowActionLabel(
                                          icon: Icons.edit_outlined,
                                          label: 'Edit subject')),
                                  PopupMenuItem(
                                      value: 'delete',
                                      child: EduFlowActionLabel(
                                          icon: Icons.delete_outline,
                                          label: 'Delete subject')),
                                ],
                              ),
                          ]),
                        ));
                  },
                ))
    ]);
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
          final inShell =
              context.findAncestorWidgetOfExactType<AppShell>() != null;
          return Scaffold(
            appBar: inShell
                ? null
                : AppBar(
                    leading: EduFlowBackButton.maybe(context),
                    title: const Text('Classes & Subjects',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    actions: [
                      IconButton(
                        tooltip: 'Rooms',
                        icon: const EduFlowIcon(Icons.meeting_room_outlined),
                        onPressed: () => _openRooms(canManageClasses),
                      ),
                    ],
                  ),
            floatingActionButtonLocation: const EduFlowBoundedFabLocation(1120),
            floatingActionButton: AnimatedBuilder(
              animation: tabs,
              builder: (context, _) {
                final onClasses = tabs.index == 0;
                if (onClasses ? !canManageClasses : !canManageSubjects) {
                  return const SizedBox.shrink();
                }
                return EduFlowAdaptiveFab(
                  onPressed: () => onClasses ? _saveClass() : _saveSubject(),
                  icon: const EduFlowIcon(Icons.add),
                  label: Text(onClasses ? 'Add class' : 'Add subject'),
                );
              },
            ),
            body: EduFlowPullRefresh(
              onRefresh: _loadClasses,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: EduFlowResponsive.directoryMaxWidth),
                  child: _isLoading
                      ? const Center(child: EduFlowLoadingIndicator())
                      : Column(children: [
                          AnimatedBuilder(
                            animation: tabs,
                            builder: (context, _) {
                              final classes = tabs.index == 0;
                              return Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 12, 16, 4),
                                child: RoundedExpandableSearch(
                                  key: ValueKey(classes
                                      ? 'classes-root-search'
                                      : 'subjects-root-search'),
                                  controller:
                                      classes ? _classSearch : _subjectSearch,
                                  hintText: classes
                                      ? 'Search classes…'
                                      : 'Search subjects…',
                                  initiallyExpanded: true,
                                  onChanged: (q) => setState(() {
                                    if (classes) {
                                      _classQuery = q.trim().toLowerCase();
                                      _classPage = 0;
                                    } else {
                                      _subjectQuery = q.trim().toLowerCase();
                                      _subjectPage = 0;
                                    }
                                  }),
                                ),
                              );
                            },
                          ),
                          Row(children: [
                            const Expanded(
                                child: TabBar(tabs: [
                              Tab(text: 'Classes'),
                              Tab(text: 'Subjects')
                            ])),
                            if (inShell)
                              IconButton(
                                  tooltip: 'Rooms',
                                  icon: const EduFlowIcon(
                                      Icons.meeting_room_outlined),
                                  onPressed: () =>
                                      _openRooms(canManageClasses)),
                          ]),
                          Expanded(
                              child: TabBarView(children: [
                            _classesTab(canManageClasses,
                                auth.org?.institutionType, isDark),
                            _subjectsTab(canManageSubjects, isDark),
                          ])),
                        ]),
                ),
              ),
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
      if (![raw['name'], raw['section'], raw['shift_name'], raw['stream']]
          .join(' ')
          .toLowerCase()
          .contains(_classQuery)) return false;
      if (_selectedWing == AcademicWing.general) return true;
      final wing = HierarchyAdapter.classifyClassWing(
        Map<String, dynamic>.from(raw),
        institutionType: institutionType,
      );
      return wing == _selectedWing;
    }).toList();
    final classPage = _classPage
        .clamp(
            0,
            filteredClasses.isEmpty
                ? 0
                : (filteredClasses.length - 1) ~/ _classPageSize)
        .toInt();
    if (classPage != _classPage) {
      final previous = _classPage;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _classPage == previous)
          setState(() => _classPage = classPage);
      });
    }
    final pageClasses = filteredClasses
        .skip(classPage * _classPageSize)
        .take(_classPageSize)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: EduFlowFilterMenu<AcademicWing>(
            prefix: 'Wing',
            items: wingFilters,
            selectedItem: _selectedWing,
            labelBuilder: (w) => w.shortLabel,
            onSelected: (w) {
              setState(() {
                _selectedWing = w;
                _classPage = 0;
              });
              HierarchyProvider.maybeOf(context, listen: false)
                  ?.setActiveWingFilter(w);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
          child: Text(
            '${filteredClasses.length} ${filteredClasses.length == 1 ? 'class' : 'classes'} · ${_selectedWing == AcademicWing.general ? 'All wings' : _selectedWing.label}',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: TierPalette.textSecondary(isDark)),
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
              : EduFlowModuleListView.separated(
                  adaptiveDirectory: true,
                  fullWidthTrailingItems: filteredClasses.length > 10 ? 1 : 0,
                  padding: EdgeInsets.fromLTRB(16, 12, 16,
                      AppShell.floatingFabPadding(context, hasFab: canManage)),
                  key: ValueKey('classes-page-$classPage-$_classPageSize'),
                  itemCount: pageClasses.length +
                      (filteredClasses.length > 10 ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    if (i == pageClasses.length)
                      return EduFlowPaginator(
                        totalItems: filteredClasses.length,
                        page: classPage,
                        pageSize: _classPageSize,
                        onPageChanged: (page) =>
                            setState(() => _classPage = page),
                        onPageSizeChanged: (size) => setState(() {
                          _classPageSize = size;
                          _classPage = 0;
                        }),
                      );
                    final c = Map<String, dynamic>.from(pageClasses[i] as Map);
                    final info = HierarchyAdapter.toClassWingInfo(c,
                        institutionType: institutionType);
                    final cid = HierarchyAdapter.asInt(c['id']);
                    final name = (c['name'] ?? 'Class').toString();
                    final section = c['section']?.toString();
                    final capacity = c['capacity']?.toString();
                    final meta = [
                      if (section != null && section.isNotEmpty)
                        'Section $section',
                      if (capacity != null && capacity.isNotEmpty)
                        'Capacity $capacity'
                    ].join(' • ');
                    Future<void> open() async {
                      if (cid == null) return;
                      await Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => ClassDetailScreen(
                                    classId: cid,
                                    titleHeroTag: "class-title-$cid",
                                    title: section == null || section.isEmpty
                                        ? name
                                        : '$name - $section',
                                    onEdit: canManage
                                        ? (record) => _saveClass(existing: {
                                              ...c,
                                              ...record,
                                              'id': cid
                                            })
                                        : null,
                                    onDelete: canManage
                                        ? (record) => _deleteClass(
                                            {...c, ...record, 'id': cid})
                                        : null,
                                  )));
                      if (mounted) await _loadClasses();
                    }

                    return _feedback(
                        'class',
                        c['id'],
                        EduFlowCard(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          onTap: cid == null ? null : open,
                          child: Row(children: [
                            CircleAvatar(
                                radius: 20,
                                backgroundColor: info.wing.softBg(isDark),
                                child: EduFlowIcon(Icons.school_outlined,
                                    size: 20, color: info.wing.color)),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  EduFlowRecordTitle(
                                      title: name,
                                      tag: cid == null
                                          ? null
                                          : 'class-title-$cid',
                                      maxLines: 2,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14)),
                                  if (meta.isNotEmpty)
                                    Text(meta,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                                color:
                                                    TierPalette.textSecondary(
                                                        isDark))),
                                ])),
                            if (canManage && cid != null)
                              PopupMenuButton<String>(
                                tooltip: 'Class actions',
                                icon: const EduFlowIcon(Icons.more_vert_rounded,
                                    size: 22),
                                onSelected: (action) {
                                  if (action == 'edit') _saveClass(existing: c);
                                  if (action == 'delete') _deleteClass(c);
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                      value: 'edit',
                                      child: EduFlowActionLabel(
                                          icon: Icons.edit_outlined,
                                          label: 'Edit class')),
                                  PopupMenuItem(
                                      value: 'delete',
                                      child: EduFlowActionLabel(
                                          icon: Icons.delete_outline,
                                          label: 'Delete class')),
                                ],
                              ),
                            if (!canManage && cid != null)
                              EduFlowIcon(Icons.chevron_right_rounded,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                  size: 20),
                          ]),
                        ));
                  },
                ),
        ),
      ],
    );
  }
}
