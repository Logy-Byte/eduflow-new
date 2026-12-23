import 'package:flutter/material.dart';

import 'app_shell.dart';
import 'eduflow_scroll_fab.dart';
import 'eduflow_ui_components.dart';

/// Shared frame for shell destinations. A pushed detail page keeps its own
/// back navigation; destinations use the shell title on phones.
class EduFlowModuleScaffold extends StatelessWidget {
  const EduFlowModuleScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.body,
    this.onReload,
    this.floatingActionButton,
  });

  final String title, subtitle;
  final IconData icon;
  final Widget body;
  final VoidCallback? onReload;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inset = AppShell.floatingBarInset(context);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return EduFlowScrollFabScope(
      identity: title,
      child: Scaffold(
        floatingActionButton: floatingActionButton,
        body: Padding(
          padding: EdgeInsets.only(
              bottom: inset + (floatingActionButton == null ? 0 : 76)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                    narrow ? 12 : 20, 12, narrow ? 12 : 20, 0),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color:
                              theme.colorScheme.primary.withValues(alpha: .09),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, color: theme.colorScheme.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (inset == 0)
                              Text(title,
                                  style: theme.textTheme.titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w700)),
                            Text(subtitle,
                                style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant)),
                          ],
                        ),
                      ),
                      if (onReload != null)
                        IconButton(
                            tooltip: 'Reload',
                            onPressed: onReload,
                            icon: const Icon(Icons.refresh_rounded)),
                    ],
                  ),
                ),
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

/// Material preserves ripple and nested ListTile interactions.
class EduFlowModuleCard extends StatelessWidget {
  const EduFlowModuleCard({super.key, required this.child, this.margin});
  final Widget child;
  final EdgeInsetsGeometry? margin;
  @override
  Widget build(BuildContext context) => Padding(
        padding: margin ?? const EdgeInsets.symmetric(vertical: 4),
        child: EduFlowCard(
          padding: EdgeInsets.zero,
          child: Material(
            type: MaterialType.transparency,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ),
      );
}
