import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';

String roleKeyFromName(String name) => name
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
    .replaceAll(RegExp(r'^_+|_+$'), '');

/// Dialog to create or edit a role. Returns the payload map, or null if cancelled.
/// [groups] is the `groups` list from GET /users/permissions/catalog.
/// For edit, pass [role] (id, name, key, description, permissions); the key cannot change.
Future<Map<String, dynamic>?> showRoleDialog(BuildContext context,
    {required List<dynamic> groups, Map<String, dynamic>? role}) {
  final editing = role != null;
  final name = TextEditingController(text: role?['name']?.toString() ?? '');
  final desc =
      TextEditingController(text: role?['description']?.toString() ?? '');
  final selected = <String>{
    ...((role?['permissions'] as List<dynamic>?) ?? const [])
        .map((e) => e.toString())
  };
  final initialPermissions = Set<String>.of(selected);
  String? error;

  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => EduFlowDirtyGuard(
          dirty: name.text != (role?['name']?.toString() ?? '') ||
              desc.text != (role?['description']?.toString() ?? '') ||
              selected.length != initialPermissions.length ||
              !selected.containsAll(initialPermissions),
          child: EduFlowFormSheet(
            onClose: () => Navigator.of(ctx).maybePop(),
            title: editing ? 'Edit role' : 'New role',
            subtitle: 'Define role permissions and access scopes',
            icon: Icons.admin_panel_settings_outlined,
            error: error,
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: name,
                  onChanged: (_) => setS(() {}),
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Role name',
                    hintText: 'e.g. Front Desk Staff',
                    prefixIcon: EduFlowIcon(Icons.badge_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: desc,
                  onChanged: (_) => setS(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    hintText: 'Summary of this role’s duties',
                    prefixIcon:
                        EduFlowIcon(Icons.description_outlined, size: 20),
                  ),
                ),
                if (editing)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Key: ${role['key']}',
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey.shade600)),
                  ),
                const SizedBox(height: 14),
                const Text('Permissions',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                for (final g in groups)
                  Builder(builder: (_) {
                    final m = Map<String, dynamic>.from(g as Map);
                    final perms =
                        ((m['permissions'] as List<dynamic>?) ?? const [])
                            .map((e) => Map<String, dynamic>.from(e as Map))
                            .toList();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text('${m['label'] ?? m['module']}',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey.shade700)),
                        ),
                        for (final p in perms)
                          CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: selected.contains(p['key']),
                            title: Text('${p['label'] ?? p['key']}',
                                style: const TextStyle(fontSize: 13)),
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
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.of(ctx).maybePop(),
                  child: const Text('Cancel')),
              const SizedBox(width: 8),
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
                      setS(() =>
                          error = 'Use letters or numbers in the role name.');
                      return;
                    }
                    payload['key'] = k;
                  }
                  Navigator.pop(ctx, payload);
                },
                child: Text(editing ? 'Save' : 'Create role'),
              ),
            ],
          )),
    ),
  );
}
