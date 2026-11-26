import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';

/// Lists the rooms. Returns true when the user taps "Add room".
Future<bool> showRoomsDialog(BuildContext context,
    {required List<dynamic> rooms, required bool canManage}) async {
  final add = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Rooms'),
      content: SizedBox(
        width: 420,
        child: rooms.isEmpty
            ? const Text('No rooms yet.')
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final r in rooms)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.meeting_room_outlined),
                      title: Text('${r['room_number']}'),
                      subtitle: Text(
                          '${r['building'] ?? ''} - ${r['room_type'] ?? 'classroom'} - seats ${r['capacity'] ?? ''}'),
                    ),
                ]),
              ),
      ),
      actions: [
        if (canManage)
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add room')),
        FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Close')),
      ],
    ),
  );
  return add == true;
}

/// Add a room. Returns the request body, or null if cancelled.
Future<Map<String, dynamic>?> showRoomForm(BuildContext context) {
  final number = TextEditingController();
  final building = TextEditingController();
  final capacity = TextEditingController(text: '40');
  final key = GlobalKey<FormState>();
  String type = 'classroom';
  return showEduFlowModal<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => EduFlowFormSheet(
        title: 'Add room',
        subtitle: 'Define classroom, lab, or hall specifications',
        icon: Icons.meeting_room_outlined,
        body: Form(
          key: key,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: number,
              decoration: const InputDecoration(
                labelText: 'Room number or name *',
                hintText: 'e.g. 101 or Physics Lab',
                prefixIcon: Icon(Icons.meeting_room_outlined, size: 20),
              ),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a room number' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: building,
              decoration: const InputDecoration(
                labelText: 'Building (optional)',
                hintText: 'e.g. Science Block',
                prefixIcon: Icon(Icons.domain_outlined, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: capacity,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Seats *',
                hintText: 'e.g. 40',
                prefixIcon: Icon(Icons.chair_outlined, size: 20),
              ),
              validator: (v) {
                final n = int.tryParse((v ?? '').trim());
                return (n == null || n < 1 || n > 5000) ? 'Enter 1 to 5000' : null;
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: type,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Type',
                prefixIcon: Icon(Icons.category_outlined, size: 20),
              ),
              items: const [
                DropdownMenuItem(value: 'classroom', child: Text('Classroom')),
                DropdownMenuItem(value: 'lab', child: Text('Lab')),
                DropdownMenuItem(value: 'hall', child: Text('Hall')),
              ],
              onChanged: (v) => set(() => type = v ?? 'classroom'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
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
      ),
    ),
  );
}
