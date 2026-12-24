import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';

/// Inline search control shared by navigation and directory surfaces. Existing
/// filtering stays with the caller; this widget owns only interaction and
/// reversible presentation.
class RoundedExpandableSearch extends StatefulWidget {
  final ValueChanged<String> onChanged;
  final String hintText, tooltip;
  final TextEditingController? controller;
  final Key? fieldKey;
  final bool initiallyExpanded, expandToFill, animateExpansion;

  /// Navigation can opt into a smaller pointer-oriented target without
  /// shrinking any of the default phone/directory search controls.
  final double controlExtent;
  final bool compactHeaderStyle;
  final VoidCallback? onClosed;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<bool>? onExpansionChanged, onFocusChanged;

  const RoundedExpandableSearch({
    super.key,
    required this.onChanged,
    this.hintText = 'Search',
    this.tooltip = 'Search',
    this.controller,
    this.fieldKey,
    this.initiallyExpanded = false,
    this.expandToFill = true,
    this.animateExpansion = true,
    this.controlExtent = 48,
    this.compactHeaderStyle = false,
    this.onClosed,
    this.onSubmitted,
    this.onExpansionChanged,
    this.onFocusChanged,
  });

  @override
  State<RoundedExpandableSearch> createState() =>
      RoundedExpandableSearchState();
}

class RoundedExpandableSearchState extends State<RoundedExpandableSearch> {
  late TextEditingController _controller;
  late bool _expanded;
  bool _ownsController = false;
  final FocusNode _focus = FocusNode(debugLabel: 'Expandable search');

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
    _bindController();
    _focus.addListener(_onFocus);
  }

  void _bindController() {
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TextEditingController();
    _controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant RoundedExpandableSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _controller.removeListener(_onTextChanged);
      if (_ownsController) _controller.dispose();
      _bindController();
    }
  }

  void _onFocus() => widget.onFocusChanged?.call(_focus.hasFocus);
  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  void _clear() {
    if (_controller.text.isEmpty) return;
    _controller.clear();
    widget.onChanged('');
    _focus.requestFocus();
  }

  void expand() {
    if (!_expanded) {
      setState(() => _expanded = true);
      widget.onExpansionChanged?.call(true);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _expanded) _focus.requestFocus();
    });
  }

  void collapse({bool keepExpanded = false}) {
    _focus.unfocus();
    if (_controller.text.isNotEmpty) {
      _controller.clear();
      widget.onChanged('');
    }
    if (_expanded && !keepExpanded) {
      setState(() => _expanded = false);
      widget.onExpansionChanged?.call(false);
    }
    widget.onClosed?.call();
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    _controller.removeListener(_onTextChanged);
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final duration = reduced || !widget.animateExpansion
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return LayoutBuilder(builder: (context, constraints) {
      final available =
          constraints.hasBoundedWidth ? constraints.maxWidth : 320.0;
      final fullWidth = widget.expandToFill
          ? available
          : available.clamp(0.0, 320.0).toDouble();
      final compactWidth =
          available.clamp(0.0, widget.controlExtent).toDouble();
      final expanded = _expanded && fullWidth >= 100;
      return Align(
        alignment: AlignmentDirectional.centerEnd,
        widthFactor: 1,
        heightFactor: 1,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeInOutCubic,
          width: expanded ? fullWidth : compactWidth,
          height: widget.controlExtent,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: widget.compactHeaderStyle
                ? scheme.surfaceContainerLow
                : scheme.surface.withValues(alpha: .74),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
                color: scheme.outlineVariant
                    .withValues(alpha: widget.compactHeaderStyle ? .9 : .62)),
          ),
          child: expanded
              ? OverflowBox(
                  alignment: AlignmentDirectional.centerEnd,
                  minWidth: fullWidth,
                  maxWidth: fullWidth,
                  child: Row(children: [
                    if (widget.initiallyExpanded) ...[
                      const SizedBox(width: 12),
                      EduFlowIcon(Icons.search_rounded,
                          color: scheme.onSurfaceVariant, size: 21),
                      const SizedBox(width: 8),
                    ] else if (!widget.compactHeaderStyle)
                      IconButton(
                          tooltip: 'Collapse search',
                          onPressed: collapse,
                          icon: EduFlowIcon(Icons.search_rounded,
                              color: scheme.onSurfaceVariant, size: 21))
                    else
                      const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: widget.fieldKey,
                        controller: _controller,
                        focusNode: _focus,
                        onChanged: widget.onChanged,
                        onSubmitted: widget.onSubmitted,
                        textInputAction: TextInputAction.search,
                        maxLines: 1,
                        decoration: InputDecoration(
                          hintText: widget.hintText,
                          filled: false,
                          isDense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 8),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      ),
                    ),
                    if (_controller.text.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear search',
                        icon: EduFlowIcon(Icons.close_rounded,
                            size: 19, color: scheme.onSurfaceVariant),
                        onPressed: _clear,
                      )
                    else if (!widget.compactHeaderStyle)
                      const SizedBox(width: 12),
                    if (widget.compactHeaderStyle)
                      SizedBox.square(
                        dimension: widget.controlExtent,
                        child: IconButton(
                          tooltip: 'Collapse search',
                          onPressed: collapse,
                          padding: EdgeInsets.zero,
                          style: IconButton.styleFrom(
                              shape: const CircleBorder(),
                              minimumSize: Size.square(widget.controlExtent),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                          icon: EduFlowIcon(Icons.search_rounded,
                              color: scheme.onSurface, size: 20),
                        ),
                      ),
                  ]),
                )
              : Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: SizedBox.square(
                    dimension: compactWidth,
                    child: IconButton(
                      tooltip: widget.tooltip,
                      onPressed: expand,
                      padding: EdgeInsets.zero,
                      style: widget.compactHeaderStyle
                          ? IconButton.styleFrom(
                              shape: const CircleBorder(),
                              minimumSize: Size.square(widget.controlExtent),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              hoverColor: scheme.primary.withValues(alpha: .09),
                            )
                          : null,
                      icon: EduFlowIcon(Icons.search_rounded,
                          color: scheme.onSurface,
                          size: widget.compactHeaderStyle ? 20 : 22),
                    ),
                  ),
                ),
        ),
      );
    });
  }
}
