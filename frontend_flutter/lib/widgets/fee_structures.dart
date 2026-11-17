import 'package:flutter/material.dart';

/// What the person chose in the fee structures dialog.
enum FeeStructureAction { addCategory, addStructure }

Future<FeeStructureAction?> showFeeStructuresDialog(
  BuildContext context, {
  required List<dynamic> structures,
  required bool canManage,
}) {
  return showDialog<FeeStructureAction>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Fee structures'),
      content: SizedBox(
        width: 480,
        child: structures.isEmpty
            ? const Text('No fees are set for any class yet.')
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final s in structures)
                    ListTile(
                      dense: true,
                      title: Text('${s['class_name'] ?? 'Class'}: ${s['category_name'] ?? 'Fee'}'),
                      subtitle: Text('₹${s['amount']} per ${s['frequency']}'),
                    ),
                ],
              ),
      ),
      actions: [
        if (canManage) ...[
          TextButton(
              onPressed: () => Navigator.pop(ctx, FeeStructureAction.addCategory),
              child: const Text('New category')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, FeeStructureAction.addStructure),
              child: const Text('Set class fee')),
        ],
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
      ],
    ),
  );
}

Future<Map<String, dynamic>?> showFeeCategoryForm(BuildContext context) {
  final name = TextEditingController();
  final desc = TextEditingController();
  final key = GlobalKey<FormState>();
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('New fee category'),
      content: Form(
        key: key,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Category name *'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a name' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: desc,
            decoration: const InputDecoration(labelText: 'Description (optional)'),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!key.currentState!.validate()) return;
            final d = desc.text.trim();
            Navigator.pop(ctx, {'name': name.text.trim(), if (d.isNotEmpty) 'description': d});
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

/// Class fee: class, category, amount and how often it is charged.
Future<Map<String, dynamic>?> showFeeStructureForm(
  BuildContext context, {
  required List<dynamic> classes,
  required List<dynamic> categories,
}) {
  final amount = TextEditingController();
  final key = GlobalKey<FormState>();
  int? classId;
  int? catId;
  String? frequency;
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const Text('Set class fee'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: key,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                DropdownButtonFormField<int>(
                  value: classId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Class *'),
                  items: [
                    for (final c in classes)
                      DropdownMenuItem<int>(
                          value: c['id'] as int, child: Text('${c['name']} - ${c['section']}')),
                  ],
                  onChanged: (v) => set(() => classId = v),
                  validator: (v) => v == null ? 'Choose a class' : null,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<int>(
                  value: catId,
                  isExpanded: true,
                  decoration: InputDecoration(
                      labelText: 'Fee category *',
                      helperMaxLines: 2,
                      helperText: categories.isEmpty ? 'No categories yet. Close this and tap New category first.' : null),
                  items: [
                    for (final c in categories)
                      DropdownMenuItem<int>(value: c['id'] as int, child: Text('${c['name']}')),
                  ],
                  onChanged: (v) => set(() => catId = v),
                  validator: (v) => v == null ? 'Choose a category' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Amount (INR) *'),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    return (n == null || n <= 0) ? 'Enter an amount greater than zero' : null;
                  },
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: frequency,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Charged *'),
                  items: const [
                    DropdownMenuItem(value: 'monthly', child: Text('Every month')),
                    DropdownMenuItem(value: 'term', child: Text('Every term')),
                    DropdownMenuItem(value: 'annual', child: Text('Every year')),
                  ],
                  onChanged: (v) => set(() => frequency = v),
                  validator: (v) => v == null ? 'Choose how often' : null,
                ),
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (!key.currentState!.validate()) return;
              Navigator.pop(ctx, {
                'class_id': classId,
                'fee_category_id': catId,
                'amount': double.parse(amount.text.trim()),
                'frequency': frequency,
              });
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}
