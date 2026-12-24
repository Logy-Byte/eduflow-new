import 'package:eduflow_app/core/responsive_layout.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'student_form_controls.dart';

/// Searchable, keyboard-accessible entity selector. Accepts the same typed
/// menu entries as DropdownButtonFormField so API identifiers, validators,
/// optional null entries and availability restrictions remain intact.
///
/// Options are indexed once when the chooser opens; only visible results are
/// built. Search is local to the already-authorized options, never another API
/// request. Tiny fixed enumerations may continue using normal selects.
class EduFlowSearchSelect<T> extends FormField<T> {
  EduFlowSearchSelect({
    super.key,
    required this.items,
    required this.onChanged,
    this.decoration = const InputDecoration(),
    T? value,
    T? initialValue,
    bool isExpanded = true,
    this.hint,
    this.searchLabelBuilder,
    this.searchTitle,
    FormFieldValidator<T>? validator,
    super.onSaved,
    AutovalidateMode? autovalidateMode,
  }) : super(
          validator: validator,
          autovalidateMode: autovalidateMode ??
              (validator == null
                  ? AutovalidateMode.disabled
                  : AutovalidateMode.onUserInteraction),
          initialValue: initialValue ?? value,
          enabled: onChanged != null && items.isNotEmpty,
          builder: (state) => (state as _SearchSelectState<T>)._control(),
        );

  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final InputDecoration decoration;
  final Widget? hint;
  final String? searchTitle;

  /// For custom option widgets with no Text children, or alternate aliases.
  /// Otherwise textual content is extracted from the existing item.
  final String Function(DropdownMenuItem<T>)? searchLabelBuilder;

  @override
  FormFieldState<T> createState() => _SearchSelectState<T>();
}

String _visibleText(Widget child) {
  // Required labels must still supply a human-readable chooser title.
  if (child is StudentFormLabel) return child.text;
  if (child is Text) return child.data ?? child.textSpan?.toPlainText() ?? '';
  if (child is RichText) return child.text.toPlainText();
  if (child is SingleChildRenderObjectWidget) {
    final inner = child.child;
    return inner == null ? '' : _visibleText(inner);
  }
  if (child is MultiChildRenderObjectWidget) {
    return child.children
        .map(_visibleText)
        .where((e) => e.isNotEmpty)
        .join(' ');
  }
  if (child is Expanded) return _visibleText(child.child);
  if (child is Flexible) return _visibleText(child.child);
  return '';
}

String _textFor<T>(DropdownMenuItem<T> item) {
  final text = _visibleText(item.child).trim();
  return text.isEmpty ? item.value?.toString() ?? 'None' : text;
}

class _SearchSelectState<T> extends FormFieldState<T> {
  EduFlowSearchSelect<T> get select => widget as EduFlowSearchSelect<T>;
  bool _open = false;
  bool _focus = false;
  final FocusNode _controlFocus = FocusNode();

  @override
  void didUpdateWidget(covariant EduFlowSearchSelect<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A dependent selection can be reset by its owning form (class changes
    // invalidate subject, for example). Never retain its outdated identifier.
    if (oldWidget.initialValue != widget.initialValue) {
      setValue(widget.initialValue);
    }
  }

  @override
  void didChange(T? value) {
    super.didChange(value);
    select.onChanged?.call(value);
  }

  @override
  void reset() {
    super.reset();
    select.onChanged?.call(value);
  }

  @override
  void dispose() {
    _controlFocus.dispose();
    super.dispose();
  }

  DropdownMenuItem<T>? get _selected {
    for (final item in select.items) {
      if (item.value == value) return item;
    }
    return null;
  }

  String get _label {
    final label = select.searchTitle ??
        select.decoration.labelText ??
        (select.decoration.label == null
            ? ''
            : _visibleText(select.decoration.label!));
    return label.trim().isEmpty ? 'Choose option' : label;
  }

  Future<void> _choose() async {
    if (_open || !select.enabled) return;
    // Clear the previous editor from this focus scope before presenting a
    // chooser. It must not reclaim focus and reopen the keyboard on pop.
    FocusManager.instance.primaryFocus
        ?.unfocus(disposition: UnfocusDisposition.scope);
    setState(() => _open = true);
    final items = select.items;
    final indexed = <_IndexedOption<T>>[
      for (final item in items)
        _IndexedOption(
            item,
            (select.searchLabelBuilder?.call(item) ?? _textFor(item))
                .toLowerCase()),
    ];
    final mobile =
        !EduFlowResponsive.usesCenteredModal(MediaQuery.sizeOf(context).width);
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final chooser = _SearchOptions<T>(
      title: _label,
      indexed: indexed,
      selected: value,
      mobile: mobile,
    );
    final _Selection<T>? selection;
    if (mobile) {
      selection = await showModalBottomSheet<_Selection<T>>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        sheetAnimationStyle: reduced
            ? AnimationStyle.noAnimation
            : const AnimationStyle(
                duration: Duration(milliseconds: 180),
                reverseDuration: Duration(milliseconds: 140)),
        builder: (_) => chooser,
      );
    } else {
      selection = await showDialog<_Selection<T>>(
        context: context,
        animationStyle: reduced
            ? AnimationStyle.noAnimation
            : const AnimationStyle(
                duration: Duration(milliseconds: 160),
                reverseDuration: Duration(milliseconds: 120)),
        builder: (_) => Dialog(
          insetPadding: const EdgeInsets.all(24),
          backgroundColor: Colors.transparent,
          child: chooser,
        ),
      );
    }
    if (!mounted) return;
    setState(() => _open = false);
    // Validate against current choices, not just the original snapshot. The
    // list may have been refreshed or the user lost access while it was open.
    if (selection != null && select.enabled) {
      final chosenValue = selection.value;
      if (select.items
          .any((item) => item.enabled && item.value == chosenValue)) {
        didChange(chosenValue);
      }
    }
    if (!mobile && _controlFocus.canRequestFocus) {
      _controlFocus.requestFocus();
    } else {
      FocusManager.instance.primaryFocus
          ?.unfocus(disposition: UnfocusDisposition.scope);
    }
  }

  Widget _control() {
    final chosen = _selected;
    final theme = Theme.of(context);
    final enabled = select.enabled;
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final duration =
        reduced ? Duration.zero : const Duration(milliseconds: 180);
    return Semantics(
      button: true,
      enabled: enabled,
      expanded: _open,
      child: InkWell(
        focusNode: _controlFocus,
        canRequestFocus: enabled,
        borderRadius: BorderRadius.circular(12),
        onFocusChange: (v) {
          if (mounted) setState(() => _focus = v);
        },
        onTap: enabled ? _choose : null,
        child: InputDecorator(
          isFocused: _focus || _open,
          // A visible custom hint occupies the value line. Marking this
          // empty also places the decoration label on that same line, causing
          // overlapping words in actual desktop/mobile browser rendering.
          isEmpty: chosen == null && select.hint == null,
          decoration: select.decoration.copyWith(
            enabled: enabled,
            errorText: errorText,
          ),
          child: Row(
            children: [
              Expanded(
                child: chosen == null
                    ? select.hint ?? const SizedBox.shrink()
                    : DefaultTextStyle.merge(
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: enabled
                              ? theme.colorScheme.onSurface
                              : theme.disabledColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        child: chosen.child,
                      ),
              ),
              const SizedBox(width: 8),
              AnimatedRotation(
                duration: duration,
                turns: _open ? .5 : 0,
                curve: Curves.easeOutCubic,
                child: TweenAnimationBuilder<Color?>(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  tween: ColorTween(
                      end: !enabled
                          ? theme.disabledColor
                          : _focus || _open
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant),
                  builder: (context, color, _) => EduFlowIcon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// A successful null-valued choice is intentionally distinct from Cancel.
class _Selection<T> {
  const _Selection(this.value);
  final T? value;
}

class _IndexedOption<T> {
  const _IndexedOption(this.item, this.searchText);
  final DropdownMenuItem<T> item;
  final String searchText;
}

class _SearchOptions<T> extends StatefulWidget {
  const _SearchOptions({
    required this.title,
    required this.indexed,
    required this.selected,
    required this.mobile,
  });
  final String title;
  final List<_IndexedOption<T>> indexed;
  final T? selected;
  final bool mobile;
  @override
  State<_SearchOptions<T>> createState() => _SearchOptionsState<T>();
}

class _SearchOptionsState<T> extends State<_SearchOptions<T>> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final _searchFocus = FocusNode();
  late List<_IndexedOption<T>> _filtered = widget.indexed;

  @override
  void dispose() {
    _searchFocus.dispose();
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _filter(String value) {
    final words = value
        .toLowerCase()
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList(growable: false);
    setState(() => _filtered = words.isEmpty
        ? widget.indexed
        : widget.indexed
            .where((entry) => words.every(entry.searchText.contains))
            .toList(growable: false));
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _pick(DropdownMenuItem<T> item) {
    if (!item.enabled) return;
    _searchFocus.unfocus(disposition: UnfocusDisposition.scope);
    Navigator.pop(context, _Selection<T>(item.value));
  }

  void _submit(String _) {
    // Enter activates a uniquely matching enabled option. For multiple
    // matches, leave the decision to the list (Tab/Enter works on each row).
    final enabled = _filtered.where((entry) => entry.item.enabled).take(2);
    if (enabled.length == 1) _pick(enabled.first.item);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final inset = widget.mobile ? MediaQuery.viewInsetsOf(context).bottom : 0.0;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: SafeArea(
        top: !widget.mobile,
        bottom: widget.mobile,
        child: LayoutBuilder(
          builder: (context, constraints) => Material(
            color: scheme.surface,
            borderRadius: widget.mobile
                ? const BorderRadius.vertical(top: Radius.circular(22))
                : BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: widget.mobile
                  ? constraints.maxWidth
                  : math.min(480.0, constraints.maxWidth),
              height: math.min(
                  widget.mobile ? 520.0 : 480.0, constraints.maxHeight),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 6, 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium),
                        ),
                        IconButton(
                          tooltip: 'Cancel selection',
                          icon: const EduFlowIcon(Icons.close_rounded),
                          onPressed: () {
                            _searchFocus.unfocus(
                                disposition: UnfocusDisposition.scope);
                            Navigator.pop(context);
                          },
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: TextField(
                      key: const ValueKey('eduflow-select-search'),
                      controller: _controller,
                      focusNode: _searchFocus,
                      // Mobile sheets open with choices visible and no
                      // keyboard until the user taps search. Desktop long
                      // lists keep keyboard-first search.
                      autofocus: !widget.mobile && widget.indexed.length > 8,
                      autofillHints: null,
                      textInputAction: TextInputAction.search,
                      onChanged: _filter,
                      onSubmitted: _submit,
                      decoration: InputDecoration(
                        hintText: 'Search options',
                        prefixIcon:
                            const EduFlowIcon(Icons.search_rounded, size: 20),
                        suffixIcon: _controller.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Clear search',
                                icon: const EduFlowIcon(Icons.close_rounded,
                                    size: 20),
                                onPressed: () {
                                  _controller.clear();
                                  _filter('');
                                },
                              )
                            : null,
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: _filtered.isEmpty
                        ? Center(
                            child: Text('No matching options',
                                style: theme.textTheme.bodyMedium
                                    ?.copyWith(color: scheme.onSurfaceVariant)),
                          )
                        : ListView.builder(
                            key: const ValueKey('eduflow-select-results'),
                            controller: _scroll,
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            itemCount: _filtered.length,
                            itemBuilder: (context, index) {
                              final option = _filtered[index].item;
                              final selected = option.value == widget.selected;
                              return Semantics(
                                selected: selected,
                                button: true,
                                enabled: option.enabled,
                                child: InkWell(
                                  onTap: option.enabled
                                      ? () => _pick(option)
                                      : null,
                                  canRequestFocus: option.enabled,
                                  child: Container(
                                    constraints:
                                        const BoxConstraints(minHeight: 48),
                                    color: selected
                                        ? scheme.primaryContainer
                                            .withValues(alpha: 0.5)
                                        : null,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 12),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: DefaultTextStyle.merge(
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                              color: option.enabled
                                                  ? scheme.onSurface
                                                  : theme.disabledColor,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            child: option.child,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        if (selected)
                                          EduFlowIcon(Icons.check_rounded,
                                              color: scheme.primary, size: 20)
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
