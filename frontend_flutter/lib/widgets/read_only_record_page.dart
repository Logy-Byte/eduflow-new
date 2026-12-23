import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_ui_components.dart';

enum RecordPageAction { edit, delete }

/// Displays only fields already returned by the current list API. No extra
/// fetch, implicit write, or permission expansion is performed here.
Future<RecordPageAction?> showReadOnlyRecord(
  BuildContext context, {
  required String heading,
  required String title,
  required IconData icon,
  required Map<String, Object?> fields,
  bool canEdit = false,
  bool canDelete = false,
}) {
  return Navigator.of(context).push<RecordPageAction>(
    MaterialPageRoute(
        builder: (_) => _ReadOnlyRecordPage(
              heading: heading,
              title: title,
              icon: icon,
              fields: fields,
              canEdit: canEdit,
              canDelete: canDelete,
            )),
  );
}

class _ReadOnlyRecordPage extends StatelessWidget {
  final String heading, title;
  final IconData icon;
  final Map<String, Object?> fields;
  final bool canEdit, canDelete;
  const _ReadOnlyRecordPage(
      {required this.heading,
      required this.title,
      required this.icon,
      required this.fields,
      required this.canEdit,
      required this.canDelete});

  static const _fieldGlyph = <String, String>{
    'Author': 'User',
    'ISBN': 'Hashtag',
    'Rack': 'Layers01',
    'Available copies': 'BookOpen01',
    'Total copies': 'Library',
    'Type': 'Tag01',
    'Dates': 'Calendar03',
    'Date': 'Calendar01',
    'Time': 'Clock01',
    'Location': 'Location01',
    'Description': 'File01',
    'Audience': 'UserGroup',
    'Announcement': 'Megaphone01',
    'Priority': 'AlertDiamond',
    'Recipient': 'Contact01',
    'Status': 'Shield02',
    'Message preview': 'Comment01',
    'Host school': 'School',
    'Participants': 'Students',
    'Roll number': 'StudentCard',
    'Missing documents': 'FolderOpen',
    'Student': 'Student',
    'Amount': 'Rupee',
    'Due date': 'CalendarCheck01',
  };
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
          leading: EduFlowBackButton.maybe(context),
          title: Text(heading),
          actions: [
            if (canEdit)
              IconButton(
                  tooltip: 'Edit record',
                  icon: const EduFlowIcon(Icons.edit_outlined),
                  onPressed: () =>
                      Navigator.pop(context, RecordPageAction.edit)),
            if (canDelete)
              IconButton(
                  tooltip: 'Delete record',
                  icon: const EduFlowIcon(Icons.delete_outline_rounded),
                  onPressed: () =>
                      Navigator.pop(context, RecordPageAction.delete)),
          ]),
      body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(16), children: [
        Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: EduFlowCard(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                              color: cs.primaryContainer,
                              borderRadius: BorderRadius.circular(14)),
                          child:
                              EduFlowIcon(icon, color: cs.onPrimaryContainer)),
                      const SizedBox(height: 12),
                      Text(title,
                          style: text.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 5),
                      Text('Record details',
                          style: text.bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant)),
                      const SizedBox(height: 8),
                      for (final entry in fields.entries) ...[
                        Divider(color: cs.outlineVariant),
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                EduFlowGlyph(
                                    name: _fieldGlyph[entry.key] ?? 'Info',
                                    size: 20,
                                    color: cs.onSurfaceVariant),
                                const SizedBox(width: 10),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      Text(entry.key,
                                          style: text.labelMedium?.copyWith(
                                              color: cs.onSurfaceVariant)),
                                      const SizedBox(height: 5),
                                      SelectableText(
                                          entry.value == null ||
                                                  entry.value
                                                      .toString()
                                                      .trim()
                                                      .isEmpty
                                              ? 'Not available'
                                              : entry.value.toString(),
                                          style: text.bodyLarge),
                                    ])),
                              ],
                            )),
                      ],
                    ])))),
      ])),
    );
  }
}
