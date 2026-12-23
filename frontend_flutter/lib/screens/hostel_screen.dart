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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hostel',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Reload',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _saveBlock(),
              icon: const Icon(Icons.add),
              label: const Text('Add block'),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _blocks.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.apartment_rounded,
                            size: 44,
                            color: isDark ? Colors.white38 : Colors.black26),
                        const SizedBox(height: 12),
                        const Text('No hostel blocks yet',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        Text(
                          canManage
                              ? 'Add the first block, then its rooms. A room brings its beds with it, and a bed is where a student sleeps.'
                              : 'Once a block is added it shows here with its rooms and beds.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 13,
                              color:
                                  isDark ? Colors.white60 : Colors.black54),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(24),
                  itemCount: _blocks.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final block = _blocks[i] as Map<String, dynamic>;
                    final total = (block['beds_total'] as num?) ?? 0;
                    final occupied = (block['beds_occupied'] as num?) ?? 0;
                    final free = total - occupied;
                    final warden = block['warden_name']?.toString();
                    return Card(
                      child: ListTile(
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
                          child: Icon(Icons.apartment_rounded,
                              color: Theme.of(context).colorScheme.primary),
                        ),
                        title: Text(block['name']?.toString() ?? 'Block',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          '${block['room_count'] ?? 0} room(s) • $occupied of $total beds taken'
                          '${block['gender'] == null ? '' : ' • ${block['gender']}'}'
                          '${warden == null ? '' : '\nWarden: $warden'}',
                        ),
                        isThreeLine: warden != null,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: free > 0
                                    ? Colors.green.withValues(alpha: 0.12)
                                    : Colors.red.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '$free free',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: free > 0
                                      ? Colors.green.shade800
                                      : Colors.red.shade800,
                                ),
                              ),
                            ),
                            if (canManage)
                              PopupMenuButton<String>(
                                tooltip: 'Block actions',
                                padding: EdgeInsets.zero,
                                onSelected: (v) =>
                                    v == 'edit' ? _saveBlock(existing: block) : null,
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                      value: 'edit', child: Text('Edit')),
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

/// One block: its rooms in order, every bed, and who is in it.
class HostelBlockScreen extends StatefulWidget {
  final int blockId;
  final String blockName;

  const HostelBlockScreen({
    super.key,
    required this.blockId,
    required this.blockName,
  });

  @override
  State<HostelBlockScreen> createState() => _HostelBlockScreenState();
}

class _HostelBlockScreenState extends State<HostelBlockScreen> {
  bool _isLoading = true;
  Map<String, dynamic>? _block;
  List<dynamic> _rooms = [];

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
      await ApiService().post(
          '/hostel/beds/${bed['id']}/allocate', null,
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
        title: Text(_block?['name']?.toString() ?? widget.blockName,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (canManage)
            TextButton.icon(
              onPressed: () => _saveRoom(),
              icon: const Icon(Icons.add_home_work_outlined),
              label: const Text('Add room'),
            ),
          IconButton(
            tooltip: 'Reload',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Wrap(
                    spacing: 28,
                    runSpacing: 12,
                    children: [
                      _stat('Rooms', '${_rooms.length}'),
                      _stat('Beds', '$total'),
                      _stat('Taken', '$taken'),
                      _stat('Free', '${total - taken}'),
                      if (_block?['gender'] != null)
                        _stat('Houses', '${_block!['gender']}'),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (_rooms.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Column(
                        children: [
                          Icon(Icons.meeting_room_outlined,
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
                    ..._rooms.map((entry) => _roomCard(
                        entry as Map<String, dynamic>, canManage, isDark)),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }

  Widget _roomCard(
      Map<String, dynamic> room, bool canManage, bool isDark) {
    final beds = room['beds'] is List ? room['beds'] as List : [];
    final capacity = room['capacity'] ?? beds.length;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.meeting_room_rounded,
                    size: 18, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text('Room ${room['room_number'] ?? ''}',
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.bold)),
                if (room['floor'] != null) ...[
                  const SizedBox(width: 8),
                  Text('· ${room['floor']}',
                      style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white54 : Colors.black45)),
                ],
                const Spacer(),
                Text('$capacity bed(s)',
                    style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white54 : Colors.black45)),
                if (canManage)
                  PopupMenuButton<String>(
                    tooltip: 'Room actions',
                    padding: EdgeInsets.zero,
                    onSelected: (v) =>
                        v == 'edit' ? _saveRoom(existing: room) : null,
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit room')),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: beds.map((entry) {
                final bed = entry as Map<String, dynamic>;
                final occupied = bed['status'] == 'occupied';
                final label =
                    'Bed ${bed['bed_number'] ?? ''}';
                return InkWell(
                  onTap: !canManage
                      ? null
                      : () => occupied
                          ? _vacate(bed, label)
                          : _allocate(bed, label),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: occupied
                          ? Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.10)
                          : (isDark ? Colors.white10 : Colors.black12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: occupied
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
                        Icon(
                          occupied
                              ? Icons.person_rounded
                              : Icons.bed_outlined,
                          size: 15,
                          color: occupied
                              ? Theme.of(context).colorScheme.primary
                              : (isDark ? Colors.white54 : Colors.black45),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          occupied
                              ? (bed['student_name']?.toString() ??
                                  'Occupied')
                              : 'Free',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: occupied
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: occupied
                                ? (isDark ? Colors.white : Colors.black87)
                                : (isDark ? Colors.white54 : Colors.black45),
                          ),
                        ),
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
