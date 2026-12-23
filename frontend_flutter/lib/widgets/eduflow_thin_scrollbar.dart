import 'package:flutter/material.dart';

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
        child: ScrollConfiguration(
            behavior:
                ScrollConfiguration.of(context).copyWith(scrollbars: false),
            child: widget.builder(context, _controller)));
  }
}
