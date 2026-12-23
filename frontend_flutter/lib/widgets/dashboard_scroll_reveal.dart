import 'package:flutter/material.dart';

/// One bounded reveal when a card reaches the viewport. Layout stays stable
/// and scrolling stays native; the content is not blocked or artificially delayed.
class DashboardScrollReveal extends StatefulWidget {
  final Widget child;
  const DashboardScrollReveal({super.key, required this.child});

  @override
  State<DashboardScrollReveal> createState() => _DashboardScrollRevealState();
}

class _DashboardScrollRevealState extends State<DashboardScrollReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 360));
  ScrollableState? _scrollable;
  ScrollPosition? _position;
  bool _queued = false, _revealed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) || !TickerMode.of(context)) {
      _revealed = true;
      _controller.value = 1;
    }
    final scrollable = Scrollable.maybeOf(context);
    final position = scrollable?.position;
    if (_position != position) {
      _position?.removeListener(_schedule);
      _scrollable = scrollable;
      _position = position;
      _position?.addListener(_schedule);
    }
    _schedule();
  }

  void _schedule() {
    if (_queued || _revealed || !mounted) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted || _revealed) return;
      final render = context.findRenderObject();
      final viewport = _scrollable?.context.findRenderObject();
      if (render is RenderBox && render.hasSize) {
        final rect = render.localToGlobal(Offset.zero) & render.size;
        final view = viewport is RenderBox && viewport.hasSize
            ? viewport.localToGlobal(Offset.zero) & viewport.size
            : Offset.zero & MediaQuery.sizeOf(context);
        if (rect.overlaps(view.inflate(24))) {
          _revealed = true;
          if (_position?.isScrollingNotifier.value == true) {
            _controller.value = 1; // no competing animation during momentum
          } else {
            _controller.forward();
          }
          _position?.removeListener(_schedule);
          _position = null;
        }
      }
    });
  }

  @override
  void dispose() {
    _position?.removeListener(_schedule);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: RepaintBoundary(child: widget.child),
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_controller.value);
        return Opacity(
          opacity: .66 + .34 * t,
          alwaysIncludeSemantics: true,
          child: Transform.translate(
              offset: Offset(0, (1 - t) * 10), child: child),
        );
      },
    );
  }
}
