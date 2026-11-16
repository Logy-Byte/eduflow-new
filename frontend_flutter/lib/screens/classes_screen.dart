import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../widgets/crud_dialogs.dart';
import '../widgets/room_forms.dart';
import '../core/friendly_error.dart';

class ClassesScreen extends StatefulWidget {
  const ClassesScreen({super.key});

  @override
  State<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends State<ClassesScreen> {
  List<dynamic> _classes = [];
  List<dynamic> _rooms = [];
  List<dynamic> _subjects = [];
  String? _loadError;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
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
    final add = await showRoomsDialog(context, rooms: _rooms, canManage: canManage);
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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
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
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _deleteClass(Map<String, dynamic> c) async {
    final ok = await confirmDelete(
      context,
      title: 'Delete class?',
      message: 'Delete ${c['name']} - ${c['section']}? This cannot be undone. '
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
    } catch (_) {
      // The form still opens. An existing teacher stays selected.
    }
    if (!mounted) return;
    final values = await showSubjectForm(context, initial: existing, classes: _classes, teachers: teachers);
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
      message: 'Delete ${s['name']}? This cannot be undone. '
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

  Widget _emptyOrError(String emptyText) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _loadError ?? emptyText,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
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

  Widget _subjectsTab(bool canManage) {
    if (_subjects.isEmpty) {
      return _emptyOrError(canManage
          ? 'No subjects yet. Tap Add subject to create one.'
          : 'No subjects yet.');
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
    final canManageClasses =
        context.watch<AuthProvider>().hasPermission('classes.manage');
    final canManageSubjects =
        context.watch<AuthProvider>().hasPermission('subjects.manage');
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
                if (onClasses ? !canManageClasses : !canManageSubjects)
                  return const SizedBox.shrink();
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
                      _classesTab(canManageClasses),
                      _subjectsTab(canManageSubjects),
                    ],
                  ),
          );
        },
      ),
    );
  }

  Widget _classesTab(bool canManage) {
    if (_classes.isEmpty) {
      return _emptyOrError(canManage
          ? 'No classes yet. Tap Add class to create one.'
          : 'No classes yet.');
    }
    return Padding(
      padding: const EdgeInsets.all(24),
      child: GridView.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 340,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          mainAxisExtent: 132,
        ),
        itemCount: _classes.length,
        itemBuilder: (context, i) {
          final c = _classes[i] as Map<String, dynamic>;
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Section ${c['section']}',
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11),
                            ),
                          ),
                          if (c['shift_name'] != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade50,
                                border:
                                    Border.all(color: Colors.amber.shade200),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                c['shift_name'],
                                style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.amber.shade900),
                              ),
                            ),
                          ],
                        ],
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
                                    value: 'edit', child: Text('Edit')),
                                PopupMenuItem(
                                    value: 'delete', child: Text('Delete')),
                              ],
                            )
                          : Icon(Icons.meeting_room_outlined,
                              color: Colors.grey.shade400, size: 20),
                    ],
                  ),
                  Text(
                    c['name'] ?? '',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Max Capacity: ${c['capacity'] ?? 40}',
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey.shade500),
                      ),
                      const Icon(Icons.check_circle_outline,
                          color: Colors.green, size: 16),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
