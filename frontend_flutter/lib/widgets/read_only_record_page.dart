import 'package:eduflow_app/core/responsive_layout.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'eduflow_field_glyph.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'eduflow_ui_components.dart';
import 'eduflow_record_title.dart';
import 'eduflow_toast.dart';
import '../core/friendly_error.dart';
import '../core/tier_theme.dart';
import 'module_directory_row.dart';

enum RecordPageAction { edit, delete }

/// Displays only fields already returned by the current list API. No extra
/// fetch, implicit write, or permission expansion is performed here.
Future<RecordPageAction?> showReadOnlyRecord(
  BuildContext context, {
  required String heading,
  required String title,
  required IconData icon,
  required Map<String, Object?> fields,
  String? metricLabel,
  Object? titleHeroTag,
  WidgetBuilder? detailBuilder,
  WidgetBuilder? supplementalBuilder,
  bool canEdit = false,
  bool canDelete = false,
  Future<bool> Function()? onEdit,
  Future<bool> Function()? onDelete,
  List<ModuleDirectoryAction> actions = const [],
}) async {
  final selection = await Navigator.of(context).push<Object>(
    PageRouteBuilder<Object>(
        transitionDuration: MediaQuery.disableAnimationsOf(context) ||
                MediaQuery.accessibleNavigationOf(context)
            ? Duration.zero
            : eduFlowIdentityForward,
        reverseTransitionDuration: MediaQuery.disableAnimationsOf(context) ||
                MediaQuery.accessibleNavigationOf(context)
            ? Duration.zero
            : eduFlowIdentityReverse,
        // Keep the detail background opaque while the shared identity flies;
        // fading the entire page exposes the underlying text as ghosting.
        transitionsBuilder: (_, animation, __, child) => child,
        pageBuilder: (_, __, ___) => _ReadOnlyRecordPage(
              heading: heading,
              title: title,
              icon: icon,
              fields: fields,
              metricLabel: metricLabel,
              titleHeroTag: titleHeroTag,
              detailBuilder: detailBuilder,
              supplementalBuilder: supplementalBuilder,
              canEdit: canEdit,
              canDelete: canDelete,
              actions: actions,
              onEdit: onEdit,
              onDelete: onDelete,
            )),
  );
  if (selection is ModuleDirectoryAction &&
      selection.enabled &&
      context.mounted) {
    selection.run();
    return null;
  }
  return selection is RecordPageAction ? selection : null;
}

class _ReadOnlyRecordPage extends StatelessWidget {
  final String heading, title;
  final IconData icon;
  final Map<String, Object?> fields;
  final String? metricLabel;
  final Object? titleHeroTag;
  final WidgetBuilder? detailBuilder, supplementalBuilder;
  final bool canEdit, canDelete;
  final Future<bool> Function()? onEdit, onDelete;
  final List<ModuleDirectoryAction> actions;
  const _ReadOnlyRecordPage(
      {required this.heading,
      required this.title,
      required this.icon,
      required this.fields,
      required this.metricLabel,
      required this.titleHeroTag,
      required this.detailBuilder,
      required this.supplementalBuilder,
      required this.canEdit,
      required this.canDelete,
      required this.onEdit,
      required this.onDelete,
      required this.actions});

  static const _fieldGlyph = <String, String>{
    'Month': 'Calendar03',
    'Gross salary': 'Wallet01',
    'Net salary': 'Rupee',
    'Email': 'Mail02',
    'Invoice number': 'Invoice01',
    'Academic year': 'Calendar02',
    'Date of birth': 'Calendar01',
    'Start date': 'Calendar01',
    'End date': 'CalendarCheck01',
    'Grade': 'Star',
    'Exam': 'File01',
    'Grade points': 'Star',
    'Exam type': 'Tag01',
    'Grade scale': 'ChartAnalysis',
    'Pass mark': 'CheckmarkCircle01',
    'Percentage': 'ChartAnalysis',
    'Highest scorer': 'Star',
    'Faculty': 'User',
    'Approval step': 'ListChecks',
    'Approved by': 'UserCircle',
    'Registration': 'StudentCard',
    'Admission number': 'StudentCard',
    'Certificate number': 'Hashtag',
    'Role': 'UserLock01',
    'Building': 'School',
    'Balance due': 'Wallet01',
    'Billing status': 'Receipt',
    'Paid': 'CheckmarkCircle01',
    'Concession': 'Rupee',
    'Applied amount': 'Rupee',
    'Available seats': 'UserGroup',
    'Seat capacity': 'UserGroup',
    'Quantity': 'Package01',
    'Low stock': 'Package01',
    'Notification': 'Notification01',
    'Class': 'Teaching',
    'Subject': 'BookOpen01',
    'Period': 'Hashtag',
    'Code': 'Hashtag',
    'Teacher': 'User',
    'Credits': 'Award01',
    'Syllabus': 'File01',
    'Capacity': 'UserGroup',
    'Sequence': 'Hashtag',
    'Pickup': 'Clock01',
    'Drop': 'Clock01',
    'Monthly fee': 'Rupee',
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
    'Driver': 'User',
    'Route': 'Location01',
    'Stop': 'Location01',
    'Phone': 'Contact01',
    'Invoice total': 'Rupee',
    'Total marks': 'File01',
  };

  // Preserve meaningful category-specific icons for optional or uncommon
  // fields returned by different modules; never substitute a repeated Info
  // glyph. Every label retains identical column geometry.
  static String _glyphFor(String label) {
    final exact = EduFlowFieldGlyph.nameFor(label) ?? _fieldGlyph[label];
    if (exact != null) return exact;
    final value = label.toLowerCase();
    if (RegExp(
            r'date|month|year|issued on|returned on|recorded on|starts on|sent at|last used|last seen|check-in|check-out')
        .hasMatch(value)) return 'Calendar01';
    if (RegExp(r'time|hours|duration|weeks|days').hasMatch(value))
      return 'Clock01';
    if (RegExp(r'amount|salary|fee|invoice|bill|paid|balance|concession')
        .hasMatch(value)) return 'Rupee';
    if (RegExp(
            r'student|teacher|faculty|coach|attendant|host|approver|recipient|participant|owner|role|people')
        .hasMatch(value)) return 'User';
    if (RegExp(r'location|venue|route|stop|address').hasMatch(value))
      return 'Location01';
    if (RegExp(r'subject|syllabus|course|semester|degree|cohort|board|class')
        .hasMatch(value)) return 'BookOpen01';
    if (RegExp(r'marks|score|percentage|points|rating|grade|result')
        .hasMatch(value)) return 'ChartAnalysis';
    if (RegExp(r'token|key|masked|verification|confidential|security|revoked')
        .hasMatch(value)) return 'Lock';
    if (RegExp(r'message|email|channel|communication|announcement')
        .hasMatch(value)) return 'Mail01';
    if (RegExp(r'notification|alert|severity|priority').hasMatch(value))
      return 'Notification01';
    if (RegExp(r'code|number|sequence|prefix|count|quantity|capacity')
        .hasMatch(value)) return 'Hashtag';
    if (RegExp(
            r'status|approved|pass|default|active|published|closed|allowed|selected|shared|enabled')
        .hasMatch(value)) return 'Shield02';
    if (RegExp(r'stock|storage|available|copies|rack').hasMatch(value))
      return 'Package01';
    if (RegExp(r'type|category|level|direction|color|badge').hasMatch(value))
      return 'Tag01';
    return 'File01';
  }

  static String _displayValue(Object? value) {
    if (value == null) return 'Not available';
    if (value is Map) {
      if (value.isEmpty) return 'Not available';
      // Associated entities should read as names, never a Dart/JSON object
      // dump or foreign-key list. IDs in explicitly labeled top-level fields
      // remain available when they are meaningful to the user.
      for (final key in ['full_name', 'name', 'title']) {
        final candidate = value[key]?.toString().trim();
        if (candidate != null && candidate.isNotEmpty) return candidate;
      }
      final entries = value.entries.where((entry) {
        final key = entry.key.toString();
        return key != 'id' && !key.endsWith('_id');
      });
      return entries.isEmpty
          ? 'Not available'
          : entries.map((entry) {
              final label = entry.key.toString().replaceAll('_', ' ');
              return '$label: ${_displayValue(entry.value)}';
            }).join('\n');
    }
    if (value is Iterable) {
      if (value.isEmpty) return 'Not available';
      return value.map(_displayValue).join('\n');
    }
    final text = value.toString().trim();
    return text.isEmpty ? 'Not available' : text;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final toolbarHeight = MediaQuery.textScalerOf(context).scale(16) > 20
        ? 84.0
        : EduFlowResponsive.headerHeight(MediaQuery.sizeOf(context).width);
    return Scaffold(
      appBar: AppBar(
        leading: EduFlowBackButton.maybe(context),
        toolbarHeight: toolbarHeight,
        title: EduFlowRecordTitle(
            title: title,
            maxLines: 2,
            tag: titleHeroTag,
            style: text.titleLarge!.copyWith(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 36),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: EduFlowResponsive.recordMaxWidth),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: MediaQuery.disableAnimationsOf(context) ||
                          MediaQuery.accessibleNavigationOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) => Opacity(
                    opacity: value,
                    child: Transform.translate(
                        offset: Offset(0, 8 * (1 - value)), child: child),
                  ),
                  child: LayoutBuilder(builder: (context, bounds) {
                    final actionCount = (canEdit ? 1 : 0) +
                        (canDelete ? 1 : 0) +
                        actions.length;
                    final inlineActions = EduFlowResponsive.fitsInline(
                            bounds.maxWidth,
                            MediaQuery.textScalerOf(context).scale(14),
                            minimumWidth: 600) &&
                        actionCount > 0 &&
                        actionCount <= 2;
                    final recordActions = _RecordActions(
                      canEdit: canEdit,
                      canDelete: canDelete,
                      onEdit: onEdit,
                      onDelete: onDelete,
                      actions: actions,
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: cs.primaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: EduFlowIcon(icon,
                                    color: cs.onPrimaryContainer),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                  child: Text(
                                      heading == title ? 'Overview' : heading,
                                      style: text.titleMedium!.copyWith(
                                          color: cs.onSurfaceVariant,
                                          fontWeight: FontWeight.w700))),
                              if (inlineActions) ...[
                                const SizedBox(width: 12),
                                Flexible(flex: 2, child: recordActions),
                              ],
                            ],
                          ),
                        ),
                        if (metricLabel != null &&
                            fields.containsKey(metricLabel)) ...[
                          Container(
                            key: const ValueKey('record-key-metric'),
                            decoration: BoxDecoration(
                              color: cs.primaryContainer.withValues(alpha: .48),
                              border: Border.all(
                                  color: cs.primary.withValues(alpha: .20)),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(metricLabel!,
                                    style: text.labelLarge
                                        ?.copyWith(color: cs.onSurfaceVariant)),
                                const SizedBox(height: 8),
                                SelectableText(
                                    _displayValue(fields[metricLabel]),
                                    style: text.displaySmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: cs.primary)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (!inlineActions && actionCount > 0) ...[
                          recordActions,
                          const SizedBox(height: 20),
                        ],
                        if (detailBuilder != null)
                          detailBuilder!(context)
                        else ...[
                          Text('Record details',
                              style: text.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurface)),
                          const SizedBox(height: 10),
                          EduFlowCard(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (EduFlowResponsive.fitsInline(
                                    bounds.maxWidth,
                                    MediaQuery.textScalerOf(context).scale(14),
                                    minimumWidth: 600)) ...[
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 12),
                                    child: Row(children: [
                                      const SizedBox(width: 32),
                                      Expanded(
                                          flex: 2,
                                          child: Text('Field',
                                              style: text.labelSmall?.copyWith(
                                                  color: cs.onSurfaceVariant,
                                                  fontWeight:
                                                      FontWeight.w700))),
                                      const SizedBox(width: 16),
                                      Expanded(
                                          flex: 3,
                                          child: Text('Value',
                                              style: text.labelSmall?.copyWith(
                                                  color: cs.onSurfaceVariant,
                                                  fontWeight:
                                                      FontWeight.w700))),
                                    ]),
                                  ),
                                  Divider(height: 1, color: cs.outlineVariant),
                                ],
                                for (final entry in fields.entries
                                    .where((e) => e.key != metricLabel)) ...[
                                  if (entry.key !=
                                      fields.keys.firstWhere(
                                          (key) => key != metricLabel))
                                    Divider(
                                        height: 1, color: cs.outlineVariant),
                                  _RecordReveal(
                                      index: fields.keys
                                          .toList()
                                          .indexOf(entry.key),
                                      child: _RecordField(
                                        label: entry.key,
                                        value: _displayValue(entry.value),
                                        glyph: _glyphFor(entry.key),
                                        canCopy: entry.key == 'Phone' &&
                                            entry.value != null &&
                                            entry.value
                                                .toString()
                                                .trim()
                                                .isNotEmpty,
                                      )),
                                ],
                              ],
                            ),
                          ),
                        ],
                        if (supplementalBuilder != null) ...[
                          const SizedBox(height: 16),
                          supplementalBuilder!(context),
                        ],
                      ],
                    );
                  }),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordReveal extends StatelessWidget {
  const _RecordReveal({required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)) return child;
    final start = (index.clamp(0, 5) * .10).toDouble();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 620),
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
      builder: (_, value, content) => Opacity(
          opacity: value,
          child: Transform.translate(
              offset: Offset(0, 6 * (1 - value)), child: content)),
      child: child,
    );
  }
}

/// A label/value row with a meaningful icon only where one exists.
/// Narrow screens stack the label; wider screens keep columns easy to scan.
class _RecordField extends StatelessWidget {
  const _RecordField(
      {required this.label,
      required this.value,
      this.glyph,
      this.canCopy = false});
  final String label, value;
  final String? glyph;
  final bool canCopy;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final labelWidget = Text(label,
        style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant));
    final statusField = label.toLowerCase() == 'status' ||
        label.toLowerCase().endsWith(' status');
    final normalized = statusField && value != 'Not available'
        ? value.replaceAll('_', ' ')
        : value;
    final shown = statusField && normalized.isNotEmpty
        ? normalized[0].toUpperCase() + normalized.substring(1)
        : normalized;
    final subjectColor = label == 'Color'
        ? EduFlowColorHelper.subjectColorChoices[value.toLowerCase()]
        : null;
    final valueWidget = subjectColor != null
        ? Row(children: [
            Container(
                width: 14,
                height: 14,
                decoration:
                    BoxDecoration(shape: BoxShape.circle, color: subjectColor)),
            const SizedBox(width: 8),
            Expanded(
                child: Text(value[0].toUpperCase() + value.substring(1),
                    style:
                        text.bodyLarge?.copyWith(fontWeight: FontWeight.w500))),
          ])
        : statusField && shown != 'Not available'
            ? Align(
                alignment: AlignmentDirectional.centerStart,
                child: EduFlowStatusBadge(label: shown, showArrow: false))
            : SelectableText(shown,
                style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500));
    final displayValue = canCopy
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: valueWidget),
              IconButton(
                tooltip: 'Copy phone',
                icon: const EduFlowIcon(Icons.copy_rounded),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: value));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Phone copied')));
                },
              ),
            ],
          )
        : valueWidget;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 20,
              child: glyph == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: EduFlowGlyph(
                          name: glyph!, size: 20, color: cs.primary))),
          const SizedBox(width: 12),
          Expanded(
            child: LayoutBuilder(builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              if (constraints.maxWidth >= 470 * scale) {
                return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: labelWidget),
                      const SizedBox(width: 16),
                      Expanded(flex: 3, child: displayValue),
                    ]);
              }
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    labelWidget,
                    const SizedBox(height: 6),
                    displayValue
                  ]);
            }),
          ),
        ],
      ),
    );
  }
}

/// End-aligned, wrapping action hierarchy: filled primary action, filled
/// destructive action in the error palette, tonal supporting actions.
class _RecordActions extends StatefulWidget {
  const _RecordActions(
      {required this.canEdit,
      required this.canDelete,
      required this.actions,
      this.onEdit,
      this.onDelete});
  final bool canEdit, canDelete;
  final List<ModuleDirectoryAction> actions;
  final Future<bool> Function()? onEdit, onDelete;
  @override
  State<_RecordActions> createState() => _RecordActionsState();
}

class _RecordActionsState extends State<_RecordActions> {
  bool _busy = false;
  Future<void> _choose(Object legacy, Future<bool> Function()? perform) async {
    if (_busy) return;
    if (perform == null) {
      Navigator.pop(context, legacy);
      return;
    }
    setState(() => _busy = true);
    try {
      final changed = await perform();
      if (mounted && changed && (ModalRoute.isCurrentOf(context) ?? false)) {
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted) EduFlowToast.showError(context, friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = widget.canEdit, canDelete = widget.canDelete;
    final actions = widget.actions;
    final cs = Theme.of(context).colorScheme;
    final destructiveStyle = FilledButton.styleFrom(
        backgroundColor: cs.error,
        foregroundColor: cs.onError,
        minimumSize: const Size(48, 48));
    final primaryIndex =
        canEdit ? -1 : actions.indexWhere((a) => a.enabled && !a.destructive);
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.end,
        runAlignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          if (canEdit)
            Tooltip(
                message: 'Edit record',
                child: FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _choose(RecordPageAction.edit, widget.onEdit),
                    icon: const EduFlowIcon(Icons.edit_outlined),
                    label: const Text('Edit'))),
          for (var i = 0; i < actions.length; i++)
            if (!actions[i].destructive)
              (i == primaryIndex
                  ? FilledButton.icon(
                      onPressed: actions[i].enabled && !_busy
                          ? () => _choose(actions[i], actions[i].runFromDetail)
                          : null,
                      icon: EduFlowIcon(actions[i].icon),
                      label: Text(actions[i].label))
                  : FilledButton.tonalIcon(
                      onPressed: actions[i].enabled && !_busy
                          ? () => _choose(actions[i], actions[i].runFromDetail)
                          : null,
                      icon: EduFlowIcon(actions[i].icon),
                      label: Text(actions[i].label))),
          for (final action in actions.where((a) => a.destructive))
            FilledButton.icon(
                style: destructiveStyle,
                onPressed: action.enabled && !_busy
                    ? () => _choose(action, action.runFromDetail)
                    : null,
                icon: EduFlowIcon(action.icon),
                label: Text(action.label)),
          if (canDelete)
            Tooltip(
                message: 'Delete record',
                child: FilledButton.icon(
                    style: destructiveStyle,
                    onPressed: _busy
                        ? null
                        : () =>
                            _choose(RecordPageAction.delete, widget.onDelete),
                    icon: const EduFlowIcon(Icons.delete_outline_rounded),
                    label: const Text('Delete'))),
        ],
      ),
    );
  }
}
