import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';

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
      pageBuilder: (ctx, _animation, _secondaryAnimation) => AlertDialog(
        icon: const EduFlowIcon(Icons.edit_note_rounded),
        title: const Text('Unsaved changes'),
        content:
            const Text('Do you want to keep editing or discard your changes?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Discard changes')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep editing')),
        ],
      ),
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
