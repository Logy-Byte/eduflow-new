import '../core/responsive_layout.dart';
import '../widgets/eduflow_record_title.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/eduflow_pull_refresh.dart';
import '../widgets/eduflow_ui_components.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/hostel_forms.dart';

/// Hostel: the blocks, their rooms, and who sleeps where.
class HostelScreen extends StatefulWidget {
  const HostelScreen({super.key});

  @override
  State<HostelScreen> createState() => _HostelScreenState();
}

class _HostelScreenState extends State<HostelScreen> {
  bool _isLoading = true;
  List<dynamic> _blocks = [];
  String _query = "";
  List<dynamic> get _shown => filterServiceDirectory(
      _blocks, _query, ["name", "warden_name", "gender"]);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/hostel/blocks');
      if (!mounted) return;
      setState(() {
        _blocks = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<void> _saveBlock({Map<String, dynamic>? existing}) async {
    final values = await showHostelBlockForm(context, initial: existing);
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/hostel/blocks', values);
        _toast('Block added');
      } else {
        await ApiService().patch('/hostel/blocks/${existing['id']}', values);
        _toast('Block saved');
      }
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _openBlock(Map<String, dynamic> block) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HostelBlockScreen(
        blockId: block['id'] as int,
        blockName: block['name']?.toString() ?? 'Block',
        titleHeroTag: 'hostel-block-${block['id']}',
      ),
    ));
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      maxContentWidth: EduFlowResponsive.directoryMaxWidth,
      title: 'Hostel',
      subtitle: 'Blocks, rooms, beds and student assignments',
      icon: Icons.apartment_rounded,
      refreshEnabled: !_isLoading,
      onReload: _load,
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: () => _saveBlock(),
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add block'),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(children: [
          ServiceDirectorySearch(
              hint: 'Search hostel blocks…',
              onChanged: (v) => setState(() => _query = v)),
          const SizedBox(height: 12),
          Expanded(
            child: _isLoading
                ? const Center(child: EduFlowLoadingIndicator())
                : _shown.isEmpty && _query.trim().isNotEmpty
                    ? const ServiceDirectoryEmpty(
                        icon: Icons.search, title: "No matching blocks")
                    : _blocks.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  EduFlowIcon(Icons.apartment_rounded,
                                      size: 44,
                                      color: isDark
                                          ? Colors.white38
                                          : Colors.black26),
                                  const SizedBox(height: 12),
                                  const Text('No hostel blocks yet',
                                      style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  Text(
                                    canManage
                                        ? 'Add the first block, then its rooms. A room brings its beds with it, and a bed is where a student sleeps.'
                                        : 'Once a block is added it shows here with its rooms and beds.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: isDark
                                            ? Colors.white60
                                            : Colors.black54),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : EduFlowModuleListView.separated(
                            adaptiveDirectory: true,
                            itemCount: _shown.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) {
                              final block = _shown[i] as Map<String, dynamic>;
                              final total = (block['beds_total'] as num?) ?? 0;
                              final occupied =
                                  (block['beds_occupied'] as num?) ?? 0;
                              return EduFlowModuleCard(
                                child: ServiceRecordTile(
                                  onTap: () => _openBlock(block),
                                  leading: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: EduFlowIcon(Icons.apartment_rounded,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary),
                                  ),
                                  title: EduFlowRecordTitle(
                                      title:
                                          block['name']?.toString() ?? 'Block',
                                      tag: block['id'] == null
                                          ? null
                                          : 'hostel-block-${block['id']}',
                                      maxLines: 2,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold)),
                                  dense: true,
                                  subtitle: Text(
                                      '${block['room_count'] ?? 0} ${block['room_count'] == 1 ? 'room' : 'rooms'} · $occupied of $total beds occupied'),
                                  trailing: canManage
                                      ? PopupMenuButton<String>(
                                          icon: const EduFlowIcon(
                                              Icons.more_vert_rounded),
                                          tooltip: 'Block actions',
                                          padding: EdgeInsets.zero,
                                          onSelected: (v) => v == 'edit'
                                              ? _saveBlock(existing: block)
                                              : null,
                                          itemBuilder: (_) => const [
                                            PopupMenuItem(
                                                value: 'edit',
                                                child: EduFlowActionLabel(
                                                    icon: Icons.edit_outlined,
                                                    label: 'Edit')),
                                          ],
                                        )
                                      : null,
                                ),
                              );
                            },
                          ),
          ),
        ]),
      ),
    );
  }
}

/// One block: its rooms in order, every bed, and who is in it.
class HostelBlockScreen extends StatefulWidget {
  final int blockId;
  final String blockName;
  final Object? titleHeroTag;

  const HostelBlockScreen({
    super.key,
    required this.blockId,
    required this.blockName,
    this.titleHeroTag,
  });

  @override
  State<HostelBlockScreen> createState() => _HostelBlockScreenState();
}

class _HostelBlockScreenState extends State<HostelBlockScreen> {
  bool _isLoading = true;
  Map<String, dynamic>? _block;
  List<dynamic> _rooms = [];
  String _query = '';
  final Set<int> _expandedRooms = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/hostel/blocks/${widget.blockId}');
      if (!mounted) return;
      final map = res is Map<String, dynamic> ? res : <String, dynamic>{};
      setState(() {
        _block = map;
        _rooms = map['rooms'] is List ? map['rooms'] as List : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  int get _bedTotal {
    var total = 0;
    for (final r in _rooms) {
      final beds = (r as Map<String, dynamic>)['beds'];
      if (beds is List) total += beds.length;
    }
    return total;
  }

  int get _bedAvailable => _rooms.fold<int>(0, (count, room) {
        final beds = (room as Map<String, dynamic>)['beds'];
        return count +
            (beds is List
                ? beds
                    .where((bed) =>
                        const ['free', 'available'].contains(bed['status']))
                    .length
                : 0);
      });

  int get _bedTaken {
    var taken = 0;
    for (final r in _rooms) {
      final beds = (r as Map<String, dynamic>)['beds'];
      if (beds is List) {
        taken += beds
            .where((b) => (b as Map<String, dynamic>)['status'] == 'occupied')
            .length;
      }
    }
    return taken;
  }

  Future<void> _editBlock() async {
    final block = _block;
    if (block == null) return;
    final values = await showHostelBlockForm(context, initial: block);
    if (values == null) return;
    try {
      await ApiService().patch('/hostel/blocks/${widget.blockId}', values);
      _toast('Block saved');
      if (mounted) await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _saveRoom({Map<String, dynamic>? existing}) async {
    final values = await showHostelRoomForm(context, initial: existing);
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService()
            .post('/hostel/blocks/${widget.blockId}/rooms', values);
        _toast('Room added with its beds');
      } else {
        await ApiService().patch('/hostel/rooms/${existing['id']}', values);
        _toast('Room saved');
      }
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _allocate(Map<String, dynamic> bed, String bedLabel) async {
    try {
      final res = await ApiService().get('/students');
      if (!mounted) return;
      final students = res is List ? res : [];
      if (students.isEmpty) {
        _toast('There are no students to put in a bed yet.');
        return;
      }
      final values = await showBedAllocationForm(context,
          students: students, bedLabel: bedLabel);
      if (values == null) return;
      await ApiService().post('/hostel/beds/${bed['id']}/allocate', null,
          {'student_id': values['student_id']});
      _toast('Bed allocated');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _vacate(Map<String, dynamic> bed, String bedLabel) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Free this bed?'),
        content: Text(
            'Take ${bed['student_name'] ?? 'the student'} out of $bedLabel? The bed becomes free and the student is no longer in the hostel.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Free the bed'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().post('/hostel/beds/${bed['id']}/vacate', null);
      _toast('Bed freed');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final taken = _bedTaken;
    final total = _bedTotal;
    return Scaffold(
      appBar: AppBar(
        leading: EduFlowBackButton.maybe(context),
        title: EduFlowRecordTitle(
            title: _block?['name']?.toString() ?? widget.blockName,
            tag: widget.titleHeroTag,
            style: Theme.of(context)
                .textTheme
                .titleLarge!
                .copyWith(fontWeight: FontWeight.w700)),
        actions: [
          if (canManage)
            IconButton(
              onPressed: () => _saveRoom(),
              icon: const EduFlowIcon(Icons.add_home_work_outlined),
              tooltip: 'Add room',
            ),
          if (canManage)
            IconButton(
              icon: const EduFlowIcon(Icons.edit_outlined),
              tooltip: 'Edit block',
              onPressed: _isLoading || _block == null ? null : _editBlock,
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: EduFlowResponsive.recordMaxWidth),
          child: EduFlowPullRefresh(
            onRefresh: _load,
            enabled: !_isLoading,
            child: _isLoading
                ? const Center(child: EduFlowLoadingIndicator())
                : EduFlowModuleListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      ServiceDirectorySearch(
                          hint: 'Search rooms…',
                          onChanged: (v) => setState(() => _query = v)),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 20,
                        runSpacing: 12,
                        children: [
                          _stat('Rooms', '${_rooms.length}'),
                          _stat('Total beds', '$total'),
                          _stat('Occupied beds', '$taken'),
                          _stat('Available beds', '$_bedAvailable'),
                          if (_block?['gender'] != null)
                            _stat(
                                'House type',
                                switch (_block!['gender']) {
                                  'girls' => 'Girls',
                                  'boys' => 'Boys',
                                  'mixed' => 'Mixed',
                                  _ => _block!['gender'].toString(),
                                }),
                        ],
                      ),
                      const SizedBox(height: 20),
                      if (_rooms.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40),
                          child: Column(
                            children: [
                              EduFlowIcon(Icons.meeting_room_outlined,
                                  size: 40,
                                  color:
                                      isDark ? Colors.white38 : Colors.black26),
                              const SizedBox(height: 10),
                              Text(
                                canManage
                                    ? 'No rooms yet. Add a room and its beds are created with it.'
                                    : 'No rooms in this block yet.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 13,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black54),
                              ),
                            ],
                          ),
                        )
                      else
                        ...filterServiceDirectory(_rooms, _query, [
                          'room_number',
                          'floor'
                        ]).map((entry) => _roomCard(
                            entry as Map<String, dynamic>, canManage, isDark)),
                      const SizedBox(height: 40),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _roomCard(Map<String, dynamic> room, bool canManage, bool isDark) {
    final beds = room['beds'] is List ? room['beds'] as List : [];
    final capacity = room['capacity'] ?? beds.length;
    final floor = room['floor']?.toString().trim() ?? '';
    final floorLabel = floor.isEmpty
        ? 'Floor not specified'
        : floor.toLowerCase().contains('floor')
            ? floor
            : floor.toLowerCase() == 'ground'
                ? 'Ground floor'
                : 'Floor $floor';
    final available = beds
        .where((bed) => const ['free', 'available'].contains(bed['status']))
        .length;
    final occupiedCount =
        beds.where((bed) => bed['status'] == 'occupied').length;
    return EduFlowModuleCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ServiceRecordTile(
              dense: true,
              leading: const EduFlowIcon(Icons.meeting_room_rounded),
              title: Text('Room ${room['room_number'] ?? ''}'),
              subtitle: Text(
                  '$floorLabel · $capacity ${capacity == 1 ? 'bed' : 'beds'}'
                  '${room['beds'] is List ? '\n$available available · $occupiedCount occupied' : ''}'),
              onTap: () => setState(() {
                final id = room['id'] as int;
                if (!_expandedRooms.add(id)) _expandedRooms.remove(id);
              }),
              trailing: canManage
                  ? PopupMenuButton<String>(
                      icon: const EduFlowIcon(Icons.more_vert_rounded),
                      tooltip: 'Room actions',
                      onSelected: (_) => _saveRoom(existing: room),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                            value: 'edit',
                            child: EduFlowActionLabel(
                                icon: Icons.edit_outlined, label: 'Edit room')),
                      ],
                    )
                  : const EduFlowIcon(Icons.expand_more_rounded),
            ),
            if (_expandedRooms.contains(room['id'])) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: beds.map((entry) {
                  final bed = entry as Map<String, dynamic>;
                  final occupied = bed['status'] == 'occupied';
                  final label = 'Bed ${bed['bed_number'] ?? ''}'.trim();
                  final availableBed =
                      const ['free', 'available'].contains(bed['status']);
                  return InkWell(
                    onTap: !canManage || (!occupied && !availableBed)
                        ? null
                        : () => occupied
                            ? _vacate(bed, label)
                            : _allocate(bed, label),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: occupied || availableBed
                            ? Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.10)
                            : (isDark ? Colors.white10 : Colors.black12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: occupied || availableBed
                              ? Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.35)
                              : Colors.transparent,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          EduFlowIcon(
                            occupied
                                ? Icons.person_rounded
                                : Icons.bed_outlined,
                            size: 15,
                            color: occupied || availableBed
                                ? Theme.of(context).colorScheme.primary
                                : (isDark ? Colors.white54 : Colors.black45),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                              child: Text(
                            occupied
                                ? '$label · ${bed['student_name']?.toString() ?? 'Occupied'}'
                                : '$label · ${availableBed ? 'Available' : 'Status not specified'}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: occupied
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                              color: occupied
                                  ? (isDark ? Colors.white : Colors.black87)
                                  : (isDark ? Colors.white54 : Colors.black45),
                            ),
                          )),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              if (beds.isEmpty)
                Text('No beds in this room.',
                    style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white54 : Colors.black45)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 11,
                letterSpacing: 0.4,
                color: isDark ? Colors.white54 : Colors.black45)),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      ],
    );
  }
}
