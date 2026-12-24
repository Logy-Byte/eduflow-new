import 'package:flutter/material.dart';
import 'eduflow_record_title.dart';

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
    duration: const Duration(milliseconds: 300),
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
/// covered, while incoming content translates a short distance.
class EduFlowPageTransitions extends PageTransitionsBuilder {
  const EduFlowPageTransitions();
  @override
  Duration get transitionDuration => eduFlowIdentityForward;
  @override
  Duration get reverseTransitionDuration => eduFlowIdentityReverse;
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
    // Do not fade the whole route over live content; doing that exposes two
    // complete screens at once. The bounded slide keeps the overlap opaque;
    // the shared identity hero and staggered sections handle content motion.
    return ClipRect(
      child: SlideTransition(
        position: eased
            .drive(Tween(begin: Offset(.04 * direction, 0), end: Offset.zero)),
        child: child,
      ),
    );
  }
}
