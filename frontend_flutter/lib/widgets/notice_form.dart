import 'student_form_controls.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';

/// Publish or edit a notice. Pass [initial] to edit. Returns the values to send,
/// or null if cancelled.
Future<Map<String, dynamic>?> showNoticeForm(BuildContext context,
    {Map<String, dynamic>? initial}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _NoticeForm(initial: initial),
  );
}

class _NoticeForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  const _NoticeForm({this.initial});

  @override
  State<_NoticeForm> createState() => _NoticeFormState();
}

class _NoticeFormState extends State<_NoticeForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _title =
      TextEditingController(text: widget.initial?['title']?.toString() ?? '');
  late final TextEditingController _content =
      TextEditingController(text: widget.initial?['content']?.toString() ?? '');
  late String _priority = _pick(widget.initial?['priority'],
      const ['normal', 'high', 'urgent'], 'normal');
  late String _audience = _pick(widget.initial?['target_audience'],
      const ['all', 'students', 'teachers', 'parents'], 'all');

  static String _pick(dynamic v, List<String> allowed, String fallback) =>
      allowed.contains(v) ? v as String : fallback;

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  bool get _dirty =>
      _title.text != (widget.initial?['title']?.toString() ?? '') ||
      _content.text != (widget.initial?['content']?.toString() ?? '') ||
      _priority !=
          _pick(widget.initial?['priority'], const ['normal', 'high', 'urgent'],
              'normal') ||
      _audience !=
          _pick(widget.initial?['target_audience'],
              const ['all', 'students', 'teachers', 'parents'], 'all');
  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          title: editing ? 'Edit notice' : 'Broadcast Campus Circular',
          subtitle: 'Announce notices and broadcast updates across campus',
          icon: Icons.campaign_rounded,
          body: Form(
            key: _key,
            autovalidateMode: AutovalidateMode.onUnfocus,
            onChanged: () => setState(() {}),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _title,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Circular Title', required: true),
                    hintText: 'e.g. Sports Day Schedule Announced',
                    prefixIcon: EduFlowIcon(Icons.title_rounded, size: 20),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter a title' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _content,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Circular Details / Message',
                        required: true),
                    hintText: 'Type notice description here...',
                    prefixIcon:
                        EduFlowIcon(Icons.description_outlined, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter the message'
                      : null,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: _priority,
                  decoration: const InputDecoration(
                    labelText: 'Priority Level',
                    prefixIcon: EduFlowIcon(Icons.flag_outlined, size: 20),
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'normal', child: Text('Normal Priority')),
                    DropdownMenuItem(
                        value: 'high', child: Text('High Priority')),
                    DropdownMenuItem(
                        value: 'urgent', child: Text('Urgent Notice')),
                  ],
                  onChanged: (v) => setState(() => _priority = v ?? 'normal'),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: _audience,
                  decoration: const InputDecoration(
                    labelText: 'Target Audience',
                    prefixIcon: EduFlowIcon(Icons.groups_outlined, size: 20),
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'all', child: Text('Entire Campus (All)')),
                    DropdownMenuItem(
                        value: 'students', child: Text('Students Only')),
                    DropdownMenuItem(
                        value: 'teachers', child: Text('Faculty Only')),
                    DropdownMenuItem(
                        value: 'parents', child: Text('Parents Only')),
                  ],
                  onChanged: (v) => setState(() => _audience = v ?? 'all'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              icon: EduFlowIcon(
                  editing ? Icons.save_outlined : Icons.campaign_outlined),
              onPressed:
                  _title.text.trim().isEmpty || _content.text.trim().isEmpty
                      ? null
                      : () {
                          if (!_key.currentState!.validate()) return;
                          Navigator.pop(context, {
                            'title': _title.text.trim(),
                            'content': _content.text.trim(),
                            'priority': _priority,
                            'target_audience': _audience,
                          });
                        },
              label: Text(editing ? 'Save' : 'Publish Circular'),
            ),
          ],
        ));
  }
}
