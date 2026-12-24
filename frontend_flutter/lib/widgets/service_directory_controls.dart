import 'package:flutter/material.dart';
import 'eduflow_icon.dart';
import 'rounded_expandable_search.dart';

/// The same compact search pill used by student and faculty directories.
class ServiceDirectorySearch extends StatelessWidget {
  const ServiceDirectorySearch(
      {super.key,
      required this.hint,
      required this.onChanged,
      this.controller,
      this.onSubmitted});
  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final ValueChanged<String>? onSubmitted;
  @override
  Widget build(BuildContext context) => RoundedExpandableSearch(
        hintText: hint,
        tooltip: hint,
        initiallyExpanded: true,
        onChanged: onChanged,
        controller: controller,
        onSubmitted: onSubmitted,
      );
}

List<dynamic> filterServiceDirectory(
    List<dynamic> records, String query, List<String> keys) {
  final term = query.trim().toLowerCase();
  if (term.isEmpty) return records;
  return records
      .where((record) =>
          record is Map &&
          keys.any((key) =>
              record[key]?.toString().toLowerCase().contains(term) == true))
      .toList();
}

class ServiceDirectoryEmpty extends StatelessWidget {
  const ServiceDirectoryEmpty(
      {super.key, required this.icon, required this.title, this.message});
  final IconData icon;
  final String title;
  final String? message;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
        child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        EduFlowIcon(icon, size: 48, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(height: 12),
        Text(title,
            textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
        if (message != null) ...[
          const SizedBox(height: 6),
          Text(message!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ]),
    ));
  }
}

/// Date selection is a full-width input, rather than a small mixed-style button.
class ServiceDateField extends StatelessWidget {
  const ServiceDateField(
      {super.key,
      required this.label,
      required this.value,
      required this.onTap,
      this.icon = Icons.event_rounded});
  final String label, value;
  final VoidCallback onTap;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: theme.textTheme.labelLarge),
        const SizedBox(height: 6),
        Semantics(
          button: true,
          label: '$label, $value',
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.outlineVariant)),
              child: Row(children: [
                EduFlowIcon(icon,
                    size: 20, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 10),
                Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
                const SizedBox(width: 6),
                EduFlowIcon(Icons.expand_more_rounded,
                    size: 18, color: theme.colorScheme.onSurfaceVariant),
              ]),
            ),
          ),
        ),
      ],
    );
  }
}

/// Student/faculty directory row rhythm: avatar, 10px gap, flexible record
/// details and action target. Long record labels wrap rather than being clipped.
class ServiceRecordTile extends StatelessWidget {
  const ServiceRecordTile(
      {super.key,
      required this.title,
      this.subtitle,
      this.leading,
      this.trailing,
      this.onTap,
      this.dense = false,
      this.isThreeLine = false,
      this.wideActions = false});
  final Widget title;
  final Widget? subtitle, leading, trailing;
  final VoidCallback? onTap;
  final bool dense, isThreeLine, wideActions;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
        onTap: onTap,
        child: Padding(
          padding:
              EdgeInsets.symmetric(horizontal: 14, vertical: dense ? 8 : 12),
          child: LayoutBuilder(builder: (context, constraints) {
            final stackActions = wideActions && constraints.maxWidth < 350;
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    if (leading != null) ...[
                      SizedBox(width: 44, child: Center(child: leading!)),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                        child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DefaultTextStyle.merge(
                            style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurface,
                                fontWeight: FontWeight.w600),
                            child: title),
                        if (subtitle != null) ...[
                          const SizedBox(height: 3),
                          DefaultTextStyle.merge(
                              style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500),
                              child: subtitle!),
                        ],
                      ],
                    )),
                    if (trailing != null && !stackActions) ...[
                      const SizedBox(width: 4),
                      trailing!,
                    ],
                  ]),
                  if (trailing != null && stackActions) ...[
                    const SizedBox(height: 6),
                    Align(alignment: Alignment.centerRight, child: trailing!),
                  ],
                ]);
          }),
        ));
  }
}
