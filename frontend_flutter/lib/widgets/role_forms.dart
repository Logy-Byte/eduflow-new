import 'package:flutter/material.dart';

String roleKeyFromName(String name) =>
    name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');

/// Dialog to create or edit a role. Returns the payload map, or null if cancelled.
/// [groups] is the `groups` list from GET /users/permissions/catalog.
/// For edit, pass [role] (id, name, key, description, permissions); the key cannot change.
Future<Map<String, dynamic>?> showRoleDialog(BuildContext context,
    {required List<dynamic> groups, Map<String, dynamic>? role}) {
  final editing = role != null;
  final name = TextEditingController(text: role?['name']?.toString() ?? '');
  final desc = TextEditingController(text: role?['description']?.toString() ?? '');
  final selected = <String>{...((role?['permissions'] as List<dynamic>?) ?? const []).map((e) => e.toString())};
  String? error;

  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(editing ? 'Edit role' : 'New role'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Role name')),
                const SizedBox(height: 14),
                TextField(controller: desc, decoration: const InputDecoration(labelText: 'Description')),
                if (editing)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Key: ${role['key']}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                  ),
                const SizedBox(height: 12),
                const Text('Permissions', style: TextStyle(fontWeight: FontWeight.bold)),
                for (final g in groups)
                  Builder(builder: (_) {
                    final m = Map<String, dynamic>.from(g as Map);
                    final perms = ((m['permissions'] as List<dynamic>?) ?? const [])
                        .map((e) => Map<String, dynamic>.from(e as Map))
                        .toList();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text('${m['label'] ?? m['module']}',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade700)),
                        ),
                        for (final p in perms)
                          CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: selected.contains(p['key']),
                            title: Text('${p['label'] ?? p['key']}', style: const TextStyle(fontSize: 13)),
                            onChanged: (v) => setS(() {
                              if (v == true) {
                                selected.add(p['key'].toString());
                              } else {
                                selected.remove(p['key'].toString());
                              }
                            }),
                          ),
                      ],
                    );
                  }),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final n = name.text.trim();
              if (n.isEmpty) {
                setS(() => error = 'Enter a role name.');
                return;
              }
              final payload = <String, dynamic>{
                'name': n,
                'description': desc.text.trim(),
                'permissions': selected.toList()..sort(),
              };
              if (!editing) {
                final k = roleKeyFromName(n);
                if (k.isEmpty) {
                  setS(() => error = 'Use letters or numbers in the role name.');
                  return;
                }
                payload['key'] = k;
              }
              Navigator.pop(ctx, payload);
            },
            child: Text(editing ? 'Save' : 'Create role'),
          ),
        ],
      ),
    ),
  );
}
