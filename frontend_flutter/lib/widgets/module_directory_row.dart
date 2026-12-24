// Shared directory presentation for the newer modules. A row deliberately
// shows the record identity and one short caption; full data is opened on tap.
import 'package:flutter/material.dart';

import 'eduflow_icon.dart';
import 'eduflow_record_title.dart';
import 'eduflow_module_scaffold.dart';
import 'eduflow_ui_components.dart';
import 'service_directory_controls.dart';

class ModuleDirectoryAction {
  const ModuleDirectoryAction(this.icon, this.label, this.run,
      {this.enabled = true, this.destructive = false, this.runFromDetail});
  final IconData icon;
  final String label;
  final VoidCallback run;

  /// Return true only after a successful persisted change. A cancelled form
  /// leaves the current detail route visible.
  final Future<bool> Function()? runFromDetail;
  final bool enabled, destructive;
}

class ModuleDirectoryRow extends StatefulWidget {
  const ModuleDirectoryRow({
    super.key,
    required this.title,
    required this.icon,
    this.onOpen,
    this.onOpenWithIdentity,
    required this.menuTooltip,
    this.caption,
    this.captionColor,
    this.actions = const [],
  }) : assert(onOpen != null || onOpenWithIdentity != null);

  final String title, menuTooltip;
  final String? caption;
  final Color? captionColor;
  final IconData icon;
  final VoidCallback? onOpen;
  final ValueChanged<Object>? onOpenWithIdentity;
  final List<ModuleDirectoryAction> actions;

  @override
  State<ModuleDirectoryRow> createState() => _ModuleDirectoryRowState();
}

class _ModuleDirectoryRowState extends State<ModuleDirectoryRow> {
  Object _identity = Object();
  @override
  void didUpdateWidget(covariant ModuleDirectoryRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title != widget.title ||
        oldWidget.caption != widget.caption) {
      _identity = Object();
    }
  }

  void _open() {
    if (widget.onOpenWithIdentity != null) {
      widget.onOpenWithIdentity!(_identity);
    } else {
      widget.onOpen?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final options = <ModuleDirectoryAction>[
      ModuleDirectoryAction(Icons.visibility_outlined, 'View details', _open),
      ...widget.actions,
    ];
    return EduFlowModuleCard(
      child: ServiceRecordTile(
        dense: true,
        onTap: _open,
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(12),
          ),
          child: EduFlowIcon(widget.icon, size: 21, color: scheme.primary),
        ),
        title: EduFlowRecordTitle(
            title: widget.title,
            maxLines: 2,
            tag: widget.onOpenWithIdentity == null ? null : _identity,
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                fontWeight: FontWeight.w600, color: scheme.onSurface)),
        subtitle: widget.caption == null || widget.caption!.trim().isEmpty
            ? null
            : Text(widget.caption!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: widget.captionColor == null
                    ? null
                    : TextStyle(color: widget.captionColor)),
        trailing: PopupMenuButton<int>(
          tooltip: widget.menuTooltip,
          child: const SizedBox.square(
            dimension: 48,
            child:
                Center(child: EduFlowIcon(Icons.more_vert_rounded, size: 22)),
          ),
          popUpAnimationStyle: eduFlowFilterPopupAnimation(context),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: EdgeInsets.zero,
          onSelected: (index) {
            if (options[index].enabled) options[index].run();
          },
          itemBuilder: (_) => [
            for (var index = 0; index < options.length; index++)
              PopupMenuItem<int>(
                value: index,
                enabled: options[index].enabled,
                child: EduFlowActionLabel(
                    icon: options[index].icon,
                    label: options[index].label,
                    color: options[index].destructive && options[index].enabled
                        ? scheme.error
                        : null),
              ),
          ],
        ),
      ),
    );
  }
}
