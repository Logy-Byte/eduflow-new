import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';

/// Protect a changed draft on back/close; successful saves return explicitly.
/// Owners must recompute [dirty] for both text and non-text fields and use
/// Navigator.maybePop for dismissal (Navigator.pop is reserved for success).
class EduFlowDirtyGuard extends StatefulWidget {
  const EduFlowDirtyGuard(
      {super.key,
      required this.dirty,
      this.saving = false,
      required this.child});
  final bool dirty;
  final bool saving;
  final Widget child;

  @override
  State<EduFlowDirtyGuard> createState() => _EduFlowDirtyGuardState();
}

class _EduFlowDirtyGuardState extends State<EduFlowDirtyGuard> {
  bool _asking = false;
  Future<void> _onBack(bool didPop, Object? result) async {
    if (didPop || !widget.dirty || widget.saving || _asking) return;
    _asking = true;
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final discard = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Unsaved changes',
      barrierColor: Colors.black54,
      transitionDuration:
          reduced ? Duration.zero : const Duration(milliseconds: 220),
      pageBuilder: (ctx, _animation, _secondaryAnimation) {
        final theme = Theme.of(ctx);
        final desktop =
            MediaQuery.sizeOf(ctx).width >= eduFlowDesktopDialogBreakpoint;
        return AlertDialog(
          shape: desktop
              ? RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(eduFlowDesktopDialogRadius),
                )
              : null,
          scrollable: true,
          title: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            EduFlowIcon(Icons.edit_note_rounded,
                color: theme.colorScheme.primary),
            const SizedBox(width: 10),
            const Expanded(child: Text('Unsaved changes')),
            IconButton(
              key: const ValueKey('eduflow-guard-close'),
              tooltip: 'Close unsaved changes',
              icon: const EduFlowIcon(Icons.close_rounded, size: 20),
              style: IconButton.styleFrom(
                foregroundColor: theme.colorScheme.onSurfaceVariant,
                backgroundColor:
                    theme.colorScheme.onSurface.withValues(alpha: 0.06),
                shape: const CircleBorder(),
                minimumSize: const Size(48, 48),
              ),
              onPressed: () => Navigator.pop(ctx, false),
            ),
          ]),
          content: const Text(
              'Do you want to keep editing or discard your changes?'),
          actionsAlignment: MainAxisAlignment.end,
          actions: [
            TextButton.icon(
              style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error),
              onPressed: () => Navigator.pop(ctx, true),
              icon: const EduFlowIcon(Icons.delete_outline_rounded, size: 18),
              label: const Text('Discard changes'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, false),
              icon: const EduFlowIcon(Icons.edit_outlined, size: 18),
              label: const Text('Keep editing'),
            ),
          ],
        );
      },
      transitionBuilder: (ctx, anim, _, child) => FadeTransition(
        opacity: anim.drive(CurveTween(curve: Curves.easeOut)),
        child: ScaleTransition(
            scale: anim.drive(Tween(begin: .96, end: 1.0)
                .chain(CurveTween(curve: Curves.easeOutCubic))),
            child: child),
      ),
    );
    _asking = false;
    if (discard == true && mounted && !widget.saving)
      Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
        canPop: !widget.dirty && !widget.saving,
        onPopInvokedWithResult: _onBack,
        child: widget.child,
      );
}
