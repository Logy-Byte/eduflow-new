import 'package:flutter/material.dart';

/// Scope for the module body. Only vertical user scrolling affects the FAB;
/// horizontal timetable/graph gestures don't change it.
class EduFlowScrollFabScope extends StatefulWidget {
  const EduFlowScrollFabScope({super.key, required this.child, this.identity});
  final Widget child;
  final Object? identity;
  @override
  State<EduFlowScrollFabScope> createState() => _EduFlowScrollFabScopeState();
}

class _EduFlowScrollFabScopeState extends State<EduFlowScrollFabScope> {
  final _motion = ValueNotifier<bool>(false);
  final _positions = <Object?, bool>{};
  @override
  void didUpdateWidget(covariant EduFlowScrollFabScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.identity != oldWidget.identity) {
      _motion.value = _positions[widget.identity] ?? false;
    }
  }

  bool _notify(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth > 1) return false;
    // Persist compact state while away from top, even after momentum ends.
    // At top (including iOS overscroll), expand once; no idle timers.
    final compact = n.metrics.pixels > n.metrics.minScrollExtent + 2;
    _positions[widget.identity] = compact;
    if (_motion.value != compact) _motion.value = compact;
    return false;
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ScrollFabState(
      notifier: _motion,
      child: NotificationListener<ScrollNotification>(
          onNotification: _notify, child: widget.child));
}

class _ScrollFabState extends InheritedWidget {
  const _ScrollFabState({required this.notifier, required super.child});
  final ValueNotifier<bool> notifier;
  static ValueNotifier<bool>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ScrollFabState>()?.notifier;
  @override
  bool updateShouldNotify(_ScrollFabState oldWidget) =>
      notifier != oldWidget.notifier;
}

class EduFlowAdaptiveFab extends StatelessWidget {
  const EduFlowAdaptiveFab(
      {super.key,
      required this.onPressed,
      required this.icon,
      required this.label,
      this.tooltip});
  final VoidCallback? onPressed;
  final Widget icon, label;
  final String? tooltip;
  @override
  Widget build(BuildContext context) {
    final notifier = _ScrollFabState.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    Widget buildFab(bool compact) {
      final fab = FloatingActionButton.extended(
        onPressed: onPressed,
        icon: icon,
        label: label,
        isExtended: !compact,
        tooltip: tooltip ?? (label is Text ? (label as Text).data : null),
        shape: const StadiumBorder(),
        extendedPadding: EdgeInsets.symmetric(horizontal: compact ? 16 : 20),
      );
      // Zero-duration AnimatedSize can mark its render object dirty during
      // layout. Do not mount an animation wrapper at all for reduced motion.
      return reduce
          ? fab
          : AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: AlignmentDirectional.centerEnd,
              child: fab,
            );
    }

    return LayoutBuilder(builder: (context, constraints) {
      final available = constraints.hasBoundedWidth
          ? constraints.maxWidth
          : MediaQuery.sizeOf(context).width;
      // Parent width minus both 16dp edge gutters, plus room for icon and label.
      final labelWidth = available - 32 - 80;
      var needsCompact = labelWidth <= 0;
      if (label is Text && !needsCompact) {
        final text = label as Text;
        final painter = TextPainter(
          text: TextSpan(
              text: text.data,
              style: Theme.of(context)
                      .floatingActionButtonTheme
                      .extendedTextStyle ??
                  Theme.of(context).textTheme.labelLarge),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        needsCompact = painter.width > labelWidth;
        painter.dispose();
      }
      return notifier == null
          ? buildFab(needsCompact)
          : ValueListenableBuilder<bool>(
              valueListenable: notifier,
              builder: (_, compact, __) => buildFab(compact || needsCompact));
    });
  }
}
