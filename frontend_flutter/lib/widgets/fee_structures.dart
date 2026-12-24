import 'student_form_controls.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';

/// What the person chose in the fee structures dialog.
enum FeeStructureAction { addCategory, addStructure }

Future<FeeStructureAction?> showFeeStructuresDialog(
  BuildContext context, {
  required List<dynamic> structures,
  required bool canManage,
}) {
  return showEduFlowDataPage<FeeStructureAction>(
    context: context,
    builder: (ctx) => EduFlowDataPage(
      title: const Text('Fee structures'),
      body: SizedBox(
        width: double.infinity,
        child: structures.isEmpty
            ? const Text('No fees are set for any class yet.')
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final s in structures)
                    ListTile(
                      dense: true,
                      title: Text(
                          '${s['class_name'] ?? 'Class'}: ${s['category_name'] ?? 'Fee'}'),
                      subtitle: Text('₹${s['amount']} per ${s['frequency']}'),
                    ),
                ],
              ),
      ),
      actions: [
        if (canManage) ...[
          TextButton(
              onPressed: () =>
                  Navigator.pop(ctx, FeeStructureAction.addCategory),
              child: const Text('New category')),
          TextButton(
              onPressed: () =>
                  Navigator.pop(ctx, FeeStructureAction.addStructure),
              child: const Text('Set class fee')),
        ],
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
      ],
    ),
  );
}

Future<Map<String, dynamic>?> showFeeCategoryForm(BuildContext context) =>
    showEduFlowForm<Map<String, dynamic>>(
        context: context, builder: (_) => const _FeeCategoryForm());

class _FeeCategoryForm extends StatefulWidget {
  const _FeeCategoryForm();
  @override
  State<_FeeCategoryForm> createState() => _FeeCategoryFormState();
}

class _FeeCategoryFormState extends State<_FeeCategoryForm> {
  final name = TextEditingController(), desc = TextEditingController();
  final key = GlobalKey<FormState>();
  @override
  void dispose() {
    name.dispose();
    desc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EduFlowDirtyGuard(
      dirty: name.text.isNotEmpty || desc.text.isNotEmpty,
      child: EduFlowFormSheet(
        title: 'New fee category',
        subtitle:
            'Create a fee classification (e.g. Tuition, Laboratory, Sports)',
        icon: Icons.category_outlined,
        body: Form(
          key: key,
          onChanged: () => setState(() {}),
          autovalidateMode: AutovalidateMode.onUnfocus,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                label: StudentFormLabel('Category name', required: true),
                hintText: 'e.g. Tuition Fee or Library',
                prefixIcon: EduFlowIcon(Icons.label_outline_rounded, size: 20),
              ),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter a name' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: desc,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                hintText: 'Brief description about this category',
                prefixIcon: EduFlowIcon(Icons.description_outlined, size: 20),
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel')),
          const SizedBox(width: 8),
          FilledButton.icon(
            icon: const EduFlowIcon(Icons.save_outlined),
            onPressed: name.text.trim().isEmpty
                ? null
                : () {
                    if (!key.currentState!.validate()) return;
                    final d = desc.text.trim();
                    Navigator.pop(context, {
                      'name': name.text.trim(),
                      if (d.isNotEmpty) 'description': d
                    });
                  },
            label: const Text('Save'),
          ),
        ],
      ));
}

/// Class fee: class, category, amount and how often it is charged.
Future<Map<String, dynamic>?> showFeeStructureForm(
  BuildContext context, {
  required List<dynamic> classes,
  required List<dynamic> categories,
}) =>
    showEduFlowForm<Map<String, dynamic>>(
        context: context,
        builder: (_) =>
            _FeeStructureForm(classes: classes, categories: categories));

class _FeeStructureForm extends StatefulWidget {
  final List<dynamic> classes, categories;
  const _FeeStructureForm({required this.classes, required this.categories});
  @override
  State<_FeeStructureForm> createState() => _FeeStructureFormState();
}

class _FeeStructureFormState extends State<_FeeStructureForm> {
  final amount = TextEditingController();
  final key = GlobalKey<FormState>();
  int? classId, catId;
  String? frequency;
  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EduFlowDirtyGuard(
      dirty: classId != null ||
          catId != null ||
          frequency != null ||
          amount.text.isNotEmpty,
      child: EduFlowFormSheet(
        title: 'Set class fee',
        subtitle:
            'Configure fee structure for a specific class and billing cycle',
        icon: Icons.price_change_outlined,
        body: Form(
          key: key,
          onChanged: () => setState(() {}),
          autovalidateMode: AutovalidateMode.onUnfocus,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            EduFlowSearchSelect<int>(
              value: classId,
              isExpanded: true,
              decoration: const InputDecoration(
                label: StudentFormLabel('Class', required: true),
                prefixIcon: EduFlowIcon(Icons.school_outlined, size: 20),
              ),
              items: [
                for (final c in widget.classes)
                  DropdownMenuItem<int>(
                      value: c['id'] as int,
                      child: Text('${c['name']} - ${c['section']}')),
              ],
              onChanged: (v) => setState(() => classId = v),
              validator: (v) => v == null ? 'Choose a class' : null,
            ),
            const SizedBox(height: 14),
            EduFlowSearchSelect<int>(
              value: catId,
              isExpanded: true,
              decoration: InputDecoration(
                label: StudentFormLabel('Fee category', required: true),
                helperMaxLines: 2,
                helperText: widget.categories.isEmpty
                    ? 'No categories yet. Close this and tap New category first.'
                    : null,
                prefixIcon:
                    const EduFlowIcon(Icons.category_outlined, size: 20),
              ),
              items: [
                for (final c in widget.categories)
                  DropdownMenuItem<int>(
                      value: c['id'] as int, child: Text('${c['name']}')),
              ],
              onChanged: (v) => setState(() => catId = v),
              validator: (v) => v == null ? 'Choose a category' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              controller: amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                label: StudentFormLabel('Amount (INR)', required: true),
                hintText: 'e.g. 5000',
                prefixIcon: EduFlowIcon(Icons.currency_rupee_rounded, size: 20),
              ),
              validator: (v) {
                final n = double.tryParse((v ?? '').trim());
                return (n == null || !n.isFinite || n <= 0)
                    ? 'Enter an amount greater than zero'
                    : null;
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: frequency,
              isExpanded: true,
              decoration: const InputDecoration(
                label: StudentFormLabel('Charged', required: true),
                prefixIcon: EduFlowIcon(Icons.event_repeat_outlined, size: 20),
              ),
              items: const [
                DropdownMenuItem(value: 'monthly', child: Text('Every month')),
                DropdownMenuItem(value: 'term', child: Text('Every term')),
                DropdownMenuItem(value: 'annual', child: Text('Every year')),
              ],
              onChanged: (v) => setState(() => frequency = v),
              validator: (v) => v == null ? 'Choose how often' : null,
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel')),
          const SizedBox(width: 8),
          FilledButton.icon(
            icon: const EduFlowIcon(Icons.save_outlined),
            onPressed: classId == null ||
                    catId == null ||
                    frequency == null ||
                    double.tryParse(amount.text.trim())?.isFinite != true ||
                    (double.tryParse(amount.text.trim()) ?? 0) <= 0
                ? null
                : () {
                    if (!key.currentState!.validate()) return;
                    Navigator.pop(context, {
                      'class_id': classId,
                      'fee_category_id': catId,
                      'amount': double.parse(amount.text.trim()),
                      'frequency': frequency,
                    });
                  },
            label: const Text('Save'),
          ),
        ],
      ));
}
