import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'student_form_controls.dart';
import 'eduflow_edit_guard.dart';

/// Lists campuses. Returns true when the user taps "Add campus".
Future<bool> showCampusesDialog(BuildContext context,
    {required List<dynamic> campuses, required bool canManage}) async {
  final add = await showEduFlowDataPage<bool>(
    context: context,
    builder: (ctx) => EduFlowDataPage(
      title: const Text('Campuses'),
      body: SizedBox(
        width: double.infinity,
        child: campuses.isEmpty
            ? const Text('No campuses yet.')
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final c in campuses)
                    ListTile(
                      dense: true,
                      leading: const EduFlowIcon(Icons.apartment_outlined),
                      title: Text('${c['name']}'),
                      subtitle: Text([
                        if (c['is_main'] == true) 'Main campus',
                        if ((c['code'] ?? '').toString().isNotEmpty)
                          'Code ${c['code']}',
                        if ((c['address'] ?? '').toString().isNotEmpty)
                          '${c['address']}',
                      ].join(' - ')),
                    ),
                ]),
              ),
      ),
      actions: [
        if (canManage)
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add campus')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Close')),
      ],
    ),
  );
  return add == true;
}

/// Add a campus. Returns the request body, or null if cancelled.
Future<Map<String, dynamic>?> showCampusForm(BuildContext context) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (_) => const _CampusForm(),
  );
}

class _CampusForm extends StatefulWidget {
  const _CampusForm();
  @override
  State<_CampusForm> createState() => _CampusFormState();
}

class _CampusFormState extends State<_CampusForm> {
  final name = TextEditingController();
  final code = TextEditingController();
  final address = TextEditingController();
  final phone = TextEditingController();
  final formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    for (final c in [name, code, address, phone]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext ctx) => EduFlowDirtyGuard(
      dirty: [name, code, address, phone].any((c) => c.text.isNotEmpty),
      child: EduFlowFormSheet(
        onClose: () => Navigator.of(ctx).maybePop(),
        title: 'Add campus',
        subtitle: 'Register new campus location and branch code',
        icon: Icons.apartment_outlined,
        body: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              controller: name,
              onChanged: (_) => setState(() {}),
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                label: StudentFormLabel('Campus name', required: true),
                hintText: 'e.g. North Campus',
                prefixIcon: EduFlowIcon(Icons.business_outlined, size: 20),
              ),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter a name' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: code,
              onChanged: (_) => setState(() {}),
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Code (optional)',
                hintText: 'e.g. NC-01',
                prefixIcon: EduFlowIcon(Icons.tag_rounded, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: address,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Address (optional)',
                hintText: 'Campus street address',
                prefixIcon: EduFlowIcon(Icons.location_on_outlined, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: phone,
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone (optional)',
                hintText: '+1 234 567 8900',
                prefixIcon: EduFlowIcon(Icons.phone_outlined, size: 20),
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).maybePop(),
              child: const Text('Cancel')),
          const SizedBox(width: 8),
          FilledButton.icon(
            icon: const EduFlowIcon(Icons.save_outlined),
            onPressed: name.text.trim().isEmpty
                ? null
                : () {
                    if (!formKey.currentState!.validate()) return;
                    String? opt(TextEditingController c) =>
                        c.text.trim().isEmpty ? null : c.text.trim();
                    Navigator.pop(ctx, {
                      'name': name.text.trim(),
                      if (opt(code) != null) 'code': opt(code),
                      if (opt(address) != null) 'address': opt(address),
                      if (opt(phone) != null) 'phone': opt(phone),
                      'is_main': false,
                    });
                  },
            label: const Text('Save'),
          ),
        ],
      ));
}
