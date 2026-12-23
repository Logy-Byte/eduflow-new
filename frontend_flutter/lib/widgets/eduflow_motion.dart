import 'package:flutter/material.dart';

/// Short, intentional motion without resetting forms, scroll or navigation state.
class EduFlowMotion extends StatefulWidget {
  final Object identity;
  final Widget child;
  const EduFlowMotion({super.key, required this.identity, required this.child});

  @override
  State<EduFlowMotion> createState() => _EduFlowMotionState();
}

class _EduFlowMotionState extends State<EduFlowMotion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 190),
    value: 1,
  );
  late final Animation<double> _opacity = Tween<double>(begin: 0.92, end: 1)
      .chain(CurveTween(curve: Curves.easeOutCubic))
      .animate(_controller);

  @override
  void didUpdateWidget(covariant EduFlowMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.identity != oldWidget.identity) {
      // Dashboard is already mounted: fading a full-window campus scene
      // while the floating glass pill animates causes an expensive extra
      // compositing pass. Its own component motion remains independent.
      if (widget.identity == 0 ||
          MediaQuery.disableAnimationsOf(context) ||
          MediaQuery.accessibleNavigationOf(context)) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)) _controller.value = 1;
  }

  @override
  Widget build(BuildContext context) => ClipRect(
        // Keep the full viewport covered at every frame. Sliding an entire
        // Scaffold exposes a narrow empty strip along its edge on navigation.
        child: ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: FadeTransition(opacity: _opacity, child: widget.child),
        ),
      );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

/// One restrained page motion across platforms. The outgoing page remains
/// covered, while incoming content translates a short distance and fades.
class EduFlowPageTransitions extends PageTransitionsBuilder {
  const EduFlowPageTransitions();
  @override
  Duration get transitionDuration => const Duration(milliseconds: 260);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 220);
  @override
  Widget buildTransitions<T>(
      PageRoute<T> route,
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
      Widget child) {
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)) return child;
    final direction =
        Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    final eased = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return ClipRect(
        child: FadeTransition(
      opacity: animation.drive(CurveTween(curve: const Interval(0, .7))),
      child: SlideTransition(
          position: eased.drive(
              Tween(begin: Offset(.06 * direction, 0), end: Offset.zero)),
          child: child),
    ));
  }
}
