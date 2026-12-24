import 'student_form_controls.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'eduflow_keyboard_aware.dart';
import 'eduflow_scroll_fab.dart';
import 'eduflow_paginator.dart';
import 'rounded_expandable_search.dart';
import 'module_directory_row.dart';
import 'read_only_record_page.dart';

/// Full-screen directory: records stay visible on return from Add Room.
Future<void> showRoomsPage(
  BuildContext context, {
  required List<dynamic> rooms,
  required bool canManage,
  required Future<List<dynamic>?> Function(Map<String, dynamic>) onAdd,
}) =>
    Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) =>
            _RoomsPage(rooms: rooms, canManage: canManage, onAdd: onAdd)));

class _RoomsPage extends StatefulWidget {
  const _RoomsPage(
      {required this.rooms, required this.canManage, required this.onAdd});
  final List<dynamic> rooms;
  final bool canManage;
  final Future<List<dynamic>?> Function(Map<String, dynamic>) onAdd;
  @override
  State<_RoomsPage> createState() => _RoomsPageState();
}

class _RoomsPageState extends State<_RoomsPage> {
  late List<dynamic> _rooms = List.of(widget.rooms);
  String _query = '';
  bool _saving = false;
  int _page = 0, _pageSize = 10;
  Future<void> _add() async {
    if (!widget.canManage || _saving) return;
    final values = await showRoomForm(context);
    if (!mounted || values == null) return;
    setState(() => _saving = true);
    try {
      final refreshed = await widget.onAdd(values);
      if (!mounted || refreshed == null) return;
      setState(() => _rooms = List.of(refreshed));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final filtered = _rooms
        .whereType<Map>()
        .where((r) => [
              r['room_number'],
              r['building'],
              r['room_type'],
              r['capacity']
            ].any((v) => (v?.toString() ?? '').toLowerCase().contains(query)))
        .toList();
    final pages = filtered.isEmpty ? 1 : (filtered.length / _pageSize).ceil();
    final page = _page.clamp(0, pages - 1);
    final visible = filtered.skip(page * _pageSize).take(_pageSize).toList();
    return EduFlowScrollFabScope(
        child: Scaffold(
            appBar: AppBar(
                leading: EduFlowBackButton.maybe(context),
                title: const Text('Rooms')),
            body: EduFlowKeyboardAware(
                child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
              children: [
                RoundedExpandableSearch(
                    initiallyExpanded: true,
                    hintText: 'Search rooms…',
                    onChanged: (q) => setState(() {
                          _query = q;
                          _page = 0;
                        })),
                const SizedBox(height: 12),
                Text('${filtered.length} rooms',
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 8),
                if (filtered.isEmpty)
                  const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('No rooms found.')))
                else
                  for (final r in visible)
                    ModuleDirectoryRow(
                      title: (r['room_number'] ?? 'Room').toString(),
                      caption: (r['building'] ?? 'Room').toString(),
                      icon: Icons.meeting_room_outlined,
                      menuTooltip: 'Room actions',
                      onOpenWithIdentity: (identity) => showReadOnlyRecord(
                          context,
                          heading: 'Room details',
                          titleHeroTag: identity,
                          title: (r['room_number'] ?? 'Room').toString(),
                          icon: Icons.meeting_room_outlined,
                          fields: {
                            'Building': r['building'],
                            'Type': r['room_type'],
                            'Capacity': r['capacity'],
                          }),
                    ),
                if (filtered.length > _pageSize || filtered.length > 10)
                  EduFlowPaginator(
                      totalItems: filtered.length,
                      page: page,
                      pageSize: _pageSize,
                      onPageChanged: (p) => setState(() => _page = p),
                      onPageSizeChanged: (n) => setState(() {
                            _pageSize = n;
                            _page = 0;
                          })),
              ],
            )),
            floatingActionButton: widget.canManage
                ? EduFlowAdaptiveFab(
                    onPressed: _saving ? null : _add,
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const EduFlowIcon(Icons.add_rounded, size: 22),
                    label: const Text('Add room'))
                : null));
  }
}

/// Add a room. Returns the request body, or null if cancelled.
Future<Map<String, dynamic>?> showRoomForm(BuildContext context) {
  final number = TextEditingController();
  final building = TextEditingController();
  final capacity = TextEditingController(text: '40');
  final key = GlobalKey<FormState>();
  String type = 'classroom';
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => EduFlowDirtyGuard(
          dirty: number.text.isNotEmpty ||
              building.text.isNotEmpty ||
              capacity.text != '40' ||
              type != 'classroom',
          child: EduFlowFormSheet(
            onClose: () => Navigator.of(ctx).maybePop(),
            title: 'Add room',
            subtitle: 'Define classroom, lab, or hall specifications',
            icon: Icons.meeting_room_outlined,
            body: Form(
              key: key,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextFormField(
                  controller: number,
                  onChanged: (_) => set(() {}),
                  decoration: const InputDecoration(
                    label:
                        StudentFormLabel('Room number or name', required: true),
                    hintText: 'e.g. 101 or Physics Lab',
                    prefixIcon:
                        EduFlowIcon(Icons.meeting_room_outlined, size: 20),
                  ),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter a room number' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: building,
                  onChanged: (_) => set(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Building (optional)',
                    hintText: 'e.g. Science Block',
                    prefixIcon: EduFlowIcon(Icons.domain_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: capacity,
                  onChanged: (_) => set(() {}),
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Seats', required: true),
                    hintText: 'e.g. 40',
                    prefixIcon: EduFlowIcon(Icons.chair_outlined, size: 20),
                  ),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    return (n == null || n < 1 || n > 5000)
                        ? 'Enter 1 to 5000'
                        : null;
                  },
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: type,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Type',
                    prefixIcon: EduFlowIcon(Icons.category_outlined, size: 20),
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'classroom', child: Text('Classroom')),
                    DropdownMenuItem(value: 'lab', child: Text('Lab')),
                    DropdownMenuItem(value: 'hall', child: Text('Hall')),
                  ],
                  onChanged: (v) => set(() => type = v ?? 'classroom'),
                ),
              ]),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.of(ctx).maybePop(),
                  child: const Text('Cancel')),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  if (!key.currentState!.validate()) return;
                  final b = building.text.trim();
                  Navigator.pop(ctx, {
                    'room_number': number.text.trim(),
                    if (b.isNotEmpty) 'building': b,
                    'capacity': int.parse(capacity.text.trim()),
                    'room_type': type,
                  });
                },
                child: const Text('Save'),
              ),
            ],
          )),
    ),
  );
}
