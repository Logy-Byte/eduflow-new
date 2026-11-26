import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';

/// Lists campuses. Returns true when the user taps "Add campus".
Future<bool> showCampusesDialog(BuildContext context,
    {required List<dynamic> campuses, required bool canManage}) async {
  final add = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Campuses'),
      content: SizedBox(
        width: 420,
        child: campuses.isEmpty
            ? const Text('No campuses yet.')
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final c in campuses)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.apartment_outlined),
                      title: Text('${c['name']}'),
                      subtitle: Text([
                        if (c['is_main'] == true) 'Main campus',
                        if ((c['code'] ?? '').toString().isNotEmpty) 'Code ${c['code']}',
                        if ((c['address'] ?? '').toString().isNotEmpty) '${c['address']}',
                      ].join(' - ')),
                    ),
                ]),
              ),
      ),
      actions: [
        if (canManage)
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add campus')),
        FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Close')),
      ],
    ),
  );
  return add == true;
}

/// Add a campus. Returns the request body, or null if cancelled.
Future<Map<String, dynamic>?> showCampusForm(BuildContext context) {
  final name = TextEditingController();
  final code = TextEditingController();
  final address = TextEditingController();
  final phone = TextEditingController();
  final key = GlobalKey<FormState>();
  return showEduFlowModal<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => EduFlowFormSheet(
      title: 'Add campus',
      subtitle: 'Register new campus location and branch code',
      icon: Icons.apartment_outlined,
      body: Form(
        key: key,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Campus name *',
              hintText: 'e.g. North Campus',
              prefixIcon: Icon(Icons.business_outlined, size: 20),
            ),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a name' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: code,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Code (optional)',
              hintText: 'e.g. NC-01',
              prefixIcon: Icon(Icons.tag_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: address,
            decoration: const InputDecoration(
              labelText: 'Address (optional)',
              hintText: 'Campus street address',
              prefixIcon: Icon(Icons.location_on_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Phone (optional)',
              hintText: '+1 234 567 8900',
              prefixIcon: Icon(Icons.phone_outlined, size: 20),
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: () {
            if (!key.currentState!.validate()) return;
            String? opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
            Navigator.pop(ctx, {
              'name': name.text.trim(),
              if (opt(code) != null) 'code': opt(code),
              if (opt(address) != null) 'address': opt(address),
              if (opt(phone) != null) 'phone': opt(phone),
              'is_main': false,
            });
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
