import 'package:flutter/material.dart';

const double eduFlowScrollbarGutter = 8;

/// Desktop automatic scrollbars reserve the same gutter as explicit ones.
/// Horizontal scrollers retain platform behavior.
class EduFlowGutterScrollBehavior extends MaterialScrollBehavior {
  const EduFlowGutterScrollBehavior();
  @override
  Widget buildScrollbar(
      BuildContext context, Widget child, ScrollableDetails details) {
    final result = super.buildScrollbar(context, child, details);
    if (result is! Scrollbar ||
        axisDirectionToAxis(details.direction) != Axis.vertical) return result;
    return Scrollbar(
      controller: details.controller,
      child: Padding(
          padding:
              const EdgeInsetsDirectional.only(end: eduFlowScrollbarGutter),
          child: child),
    );
  }
}

/// A single 2dp scrollbar for a scrollable surface with a shared controller.
/// The builder receives the controller so the scrollbar tracks the actual list.
class EduFlowThinScrollbar extends StatefulWidget {
  final Widget Function(BuildContext, ScrollController) builder;
  final ScrollController? controller;
  const EduFlowThinScrollbar(
      {super.key, required this.builder, this.controller});
  @override
  State<EduFlowThinScrollbar> createState() => _EduFlowThinScrollbarState();
}

class _EduFlowThinScrollbarState extends State<EduFlowThinScrollbar> {
  late ScrollController _controller;
  late bool _owns;
  @override
  void initState() {
    super.initState();
    _bind();
  }

  void _bind() {
    _owns = widget.controller == null;
    _controller = widget.controller ?? ScrollController();
  }

  @override
  void didUpdateWidget(covariant EduFlowThinScrollbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (_owns) _controller.dispose();
      _bind();
    }
  }

  @override
  void dispose() {
    if (_owns) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawScrollbar(
        controller: _controller,
        thickness: 2,
        radius: const Radius.circular(8),
        thumbColor: Theme.of(context)
            .colorScheme
            .onSurfaceVariant
            .withValues(alpha: .55),
        interactive: false,
        crossAxisMargin: 1,
        child: ScrollConfiguration(
            behavior:
                ScrollConfiguration.of(context).copyWith(scrollbars: false),
            child: Padding(
                key: const ValueKey('eduflow-scrollbar-content-gutter'),
                padding: const EdgeInsetsDirectional.only(
                    end: eduFlowScrollbarGutter),
                child: widget.builder(context, _controller))));
  }
}
